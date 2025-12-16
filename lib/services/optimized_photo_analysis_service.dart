import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:image/image.dart' as img;

import 'pending_deletions_service.dart';
import 'safe_photos_service.dart';
import 'photo_metadata_cache_service.dart';
import '../models/photo_metadata_cache.dart';
import 'photo_analysis_service.dart' show BadPhotoInfo, ProgressCallback;

/// Optimized photo analysis service with incremental aggregation and memory-efficient processing
class OptimizedPhotoAnalysisService {
  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  final SafePhotosService _safePhotosService = SafePhotosService();
  final PhotoMetadataCacheService _cacheService = PhotoMetadataCacheService();

  // Incremental aggregation state
  final Map<String, List<AssetEntity>> _duplicateGroups = {};
  final Map<int, Map<int, List<_HashEntry>>> _similarBuckets = {}; // bucketKey -> dHash -> entries
  final List<MapEntry<AssetEntity, double>> _blurryPhotos = [];
  final List<BadPhotoInfo> _badPhotos = [];

  /// One-pass scan with incremental aggregation
  Future<OptimizedAnalysisResult> scanAll({
    required AssetPathEntity allAssetsAlbum,
    required Set<String> enabledTypes, // duplicates, similar, blurry, bad
    ProgressCallback? onProgress,
    int? maxAssetsToScan,
  }) async {
    await _cacheService.init();

    // Reset aggregation state
    _duplicateGroups.clear();
    _similarBuckets.clear();
    _blurryPhotos.clear();
    _badPhotos.clear();

    debugPrint('Starting optimized one-pass scan with incremental aggregation...');

    // Load filters
    final trashIds = await _deletionsService.loadPendingDeletions();
    final trashIdsSet = trashIds.toSet();
    final safeIdsSet = _safePhotosService.getAllSafePhotoIds();

    // Get total assets
    final totalAssets = await allAssetsAlbum.assetCountAsync;
    final limit = maxAssetsToScan ?? totalAssets;
    final assetsToScan = limit < totalAssets ? limit : totalAssets;

    debugPrint('Scanning $assetsToScan assets (incremental aggregation)');

    // Process in larger batches for better performance
    const loadBatchSize = 200; // Load 200 assets at a time
    const processBatchSize = 30; // Process 30 images in parallel
    int processed = 0;
    int start = 0;

    while (start < assetsToScan) {
      // Load a batch of assets
      final end = (start + loadBatchSize < assetsToScan) 
          ? start + loadBatchSize 
          : assetsToScan;
      
      final batch = await allAssetsAlbum.getAssetListRange(
        start: start,
        end: end,
      );

      // Filter out trash, safe, and non-images
      final filtered = batch.where((asset) {
        if (asset.type != AssetType.image) return false;
        final assetId = asset.id.toString();
        return !trashIdsSet.contains(assetId) && !safeIdsSet.contains(assetId);
      }).toList();

      // Process this batch in parallel chunks
      for (int i = 0; i < filtered.length; i += processBatchSize) {
        final processBatch = filtered.skip(i).take(processBatchSize).toList();
        
        // Process batch in parallel - batch multiple images per isolate
        final batchResults = await analyzeBatch(processBatch, enabledTypes);

        // Incrementally aggregate results (don't store all results in memory)
        _aggregateBatchIncremental(batchResults, enabledTypes);
        processed += batchResults.length;

        // Save caches in batches (less frequently)
        if (processed % 200 == 0) {
          final cachesToSave = batchResults
              .where((r) => r.cache != null)
              .map((r) => r.cache!)
              .toList();
          if (cachesToSave.isNotEmpty) {
            await _cacheService.saveBatch(cachesToSave);
          }
        }

        // Update progress less frequently to reduce overhead
        if (onProgress != null && processed % 50 == 0) {
          onProgress(
            imagesProcessed: processed,
            duplicatesFound: _duplicateGroups.length,
            blurryFound: _blurryPhotos.length,
            similarFound: _getSimilarGroupsCount(),
            badPhotosFound: _badPhotos.length,
          );
        }
      }

      start += loadBatchSize;
    }

    // Save any remaining caches
    final remainingCaches = <PhotoMetadataCache>[];
    // Collect from last batch if needed
    if (remainingCaches.isNotEmpty) {
      await _cacheService.saveBatch(remainingCaches);
    }

    // Final aggregation of similar photos
    final similarGroups = _finalizeSimilarGroups();

    // Filter duplicate groups to only include groups with 2+ items
    final filteredDuplicates = <String, List<AssetEntity>>{};
    for (final entry in _duplicateGroups.entries) {
      if (entry.value.length >= 2) {
        filteredDuplicates[entry.key] = entry.value;
      }
    }

    debugPrint('Scan complete: $processed images processed');
    debugPrint('Found ${filteredDuplicates.length} duplicate groups, ${similarGroups.length} similar groups');

    return OptimizedAnalysisResult(
      duplicateGroups: filteredDuplicates,
      blurryPhotos: _blurryPhotos,
      similarGroups: similarGroups,
      badPhotos: _badPhotos,
      imagesProcessed: processed,
    );
  }

  /// Incrementally aggregate a batch of results without storing all results
  void _aggregateBatchIncremental(
    List<PhotoAnalysisResult> batchResults,
    Set<String> enabledTypes,
  ) {
    for (final result in batchResults) {
      // Aggregate duplicates
      if (enabledTypes.contains('duplicates') && result.duplicateHash != null) {
        _duplicateGroups
            .putIfAbsent(result.duplicateHash!, () => [])
            .add(result.asset);
      }

      // Aggregate similar photos (using bucketing)
      if (enabledTypes.contains('similar') && result.dHash != null) {
        final bucketKey = _getBucketKey(result.dHash!);
        _similarBuckets.putIfAbsent(bucketKey, () => {});
        final bucket = _similarBuckets[bucketKey]!;
        bucket.putIfAbsent(result.dHash!, () => []).add(
          _HashEntry(result.asset, result.dHash!),
        );
      }

      // Aggregate blurry photos
      if (enabledTypes.contains('blurry') && 
          result.blurScore != null && 
          result.blurScore! < 50.0) {
        _blurryPhotos.add(MapEntry(result.asset, result.blurScore!));
      }

      // Aggregate bad photos
      if (enabledTypes.contains('bad') && 
          result.badScore != null && 
          result.badScore! <= 30.0) {
        _badPhotos.add(BadPhotoInfo(
          asset: result.asset,
          isBlurry: result.blurScore != null && result.blurScore! < 50.0,
          blurScore: result.blurScore ?? 0.0,
          badScore: result.badScore!,
        ));
      }
    }
  }

  /// Finalize similar photo groups by comparing within buckets
  List<List<AssetEntity>> _finalizeSimilarGroups() {
    const similarityThreshold = 10; // Hamming distance threshold
    final groups = <List<AssetEntity>>[];
    final processed = <int>{}; // Track processed dHashes to avoid duplicates

    for (final bucket in _similarBuckets.values) {
      // Process each unique dHash in the bucket
      for (final entry in bucket.entries) {
        final dHash = entry.key;
        if (processed.contains(dHash)) continue;

        final candidates = entry.value;
        if (candidates.length < 2) continue;

        // Find all similar hashes in this bucket
        final similarHashes = <int>{dHash};
        for (final otherEntry in bucket.entries) {
          if (otherEntry.key == dHash) continue;
          final distance = _hammingDistance(dHash, otherEntry.key);
          if (distance <= similarityThreshold) {
            similarHashes.add(otherEntry.key);
          }
        }

        // Collect all assets with similar hashes
        final group = <AssetEntity>[];
        for (final hash in similarHashes) {
          if (bucket.containsKey(hash)) {
            group.addAll(bucket[hash]!.map((e) => e.asset));
            processed.add(hash);
          }
        }

        if (group.length >= 2) {
          groups.add(group);
        }
      }
    }

    return groups;
  }

  int _getSimilarGroupsCount() {
    // Estimate count without full computation
    int count = 0;
    for (final bucket in _similarBuckets.values) {
      for (final entries in bucket.values) {
        if (entries.length >= 2) count++;
      }
    }
    return count;
  }

  /// Analyze a batch of photos efficiently
  /// Only recomputes hashes for new or changed photos
  /// Made public for progressive scanning
  Future<List<PhotoAnalysisResult>> analyzeBatch(
    List<AssetEntity> assets,
    Set<String> enabledTypes,
  ) async {
    final needsDuplicateHash = enabledTypes.contains('duplicates');
    final needsSimilarHash = enabledTypes.contains('similar');
    
    // Separate assets into: fully cached, needs recomputation, and new
    final fullyCachedResults = <PhotoAnalysisResult>[];
    final assetsNeedingComputation = <AssetEntity>[];
    final assetNeedsMap = <AssetEntity, Set<String>>{}; // Track what each asset needs

    // First pass: check cache and determine what needs recomputation
    for (final asset in assets) {
      final assetId = asset.id.toString();
      final cache = _cacheService.getCache(assetId);
      
      if (cache != null && !cache.isStale()) {
        // Check what's missing from cache
        final needsRecompute = <String>{};
        
        // Check what's missing or needs recomputation
        if (needsDuplicateHash && cache.duplicateHash == null) {
          needsRecompute.add('duplicates');
        }
        if (needsSimilarHash && cache.dHash == null) {
          needsRecompute.add('similar');
        }
        if (enabledTypes.contains('blurry') && cache.blurScore == null) {
          needsRecompute.add('blurry');
        }
        if (enabledTypes.contains('bad') && cache.badScore == null) {
          needsRecompute.add('bad');
        }
        
        // If nothing needs recomputation, use cache
        if (needsRecompute.isEmpty) {
          fullyCachedResults.add(PhotoAnalysisResult.fromCache(asset, cache, enabledTypes));
          continue;
        }
        
        // Some data missing - need to compute
        assetNeedsMap[asset] = needsRecompute;
        assetsNeedingComputation.add(asset);
      } else {
        // No cache or stale - needs full computation
        assetNeedsMap[asset] = enabledTypes.toSet();
        assetsNeedingComputation.add(asset);
      }
    }

    // If nothing needs computation, return cached results
    if (assetsNeedingComputation.isEmpty) {
      return fullyCachedResults;
    }

    // Quick validation: check file size/modification time for cached assets
    // This avoids unnecessary thumbnail loading for unchanged files
    final assetsToProcess = <AssetEntity>[];
    
    // Validate cached assets to see if they really need recomputation
    for (final asset in assetsNeedingComputation) {
      final assetId = asset.id.toString();
      final cache = _cacheService.getCache(assetId);
      final needs = assetNeedsMap[asset]!;
      
      if (cache != null) {
        try {
          final file = await asset.file;
          if (file != null && file.existsSync()) {
            final stat = file.statSync();
            // If file hasn't changed and we have the needed hashes, use cache
            if (cache.isValid(stat.size, stat.modified.millisecondsSinceEpoch)) {
              // Check if we have all needed hashes
              bool hasAllNeeds = true;
              if (needs.contains('duplicates') && cache.duplicateHash == null) hasAllNeeds = false;
              if (needs.contains('similar') && cache.dHash == null) hasAllNeeds = false;
              if (needs.contains('blurry') && cache.blurScore == null) hasAllNeeds = false;
              if (needs.contains('bad') && cache.badScore == null) hasAllNeeds = false;
              
              if (hasAllNeeds) {
                // File unchanged and has all needed data - use cache
                fullyCachedResults.add(PhotoAnalysisResult.fromCache(asset, cache, enabledTypes));
                continue; // Skip processing
              }
            }
          }
        } catch (e) {
          debugPrint('Error validating cache for ${asset.id}: $e');
        }
      }
      
      // Needs computation
      assetsToProcess.add(asset);
    }

    // If nothing needs processing after validation, return
    if (assetsToProcess.isEmpty) {
      return fullyCachedResults;
    }

    // Load thumbnails for assets that need computation
    final thumbnailFutures = assetsToProcess.map((asset) async {
      try {
        // Use consistent size/quality for reliable duplicate detection
        final thumbnail = await asset.thumbnailDataWithSize(
          const ThumbnailSize(200, 200),
          quality: 100,
        );
        return MapEntry(asset, thumbnail);
      } catch (e) {
        debugPrint('Error loading thumbnail for ${asset.id}: $e');
        return MapEntry<AssetEntity, Uint8List?>(asset, null);
      }
    });

    final thumbnailResults = await Future.wait(thumbnailFutures);
    final thumbnailMap = Map<AssetEntity, Uint8List?>.fromEntries(thumbnailResults);

    // Batch process thumbnails in isolate
    final thumbnailData = thumbnailMap.entries
        .where((e) => e.value != null)
        .map((e) => {
          'assetId': e.key.id.toString(),
          'thumbnailBytes': e.value!,
        })
        .toList();

    if (thumbnailData.isEmpty) {
      // No valid thumbnails - return cached results
      return fullyCachedResults;
    }

    final analysisDataList = await compute(_analyzeBatchInIsolate, {
      'thumbnails': thumbnailData,
      'enabledTypes': enabledTypes.toList(),
    });

    // Create lookup map
    final analysisMap = <String, Map<String, dynamic>>{};
    for (final data in analysisDataList) {
      final id = data['assetId'] as String?;
      if (id != null) {
        analysisMap[id] = data;
      }
    }

    // Create results, merging with existing cache
    final processedResults = <PhotoAnalysisResult>[];
    for (final asset in assetsToProcess) {
      final assetId = asset.id.toString();
      final analysisData = analysisMap[assetId];
      final existingCache = _cacheService.getCache(assetId);

      // Get file info
      try {
        final file = await asset.file;
        if (file == null || !file.existsSync()) {
          // Use cache if available
          if (existingCache != null) {
            processedResults.add(PhotoAnalysisResult.fromCache(asset, existingCache, enabledTypes));
          } else {
            processedResults.add(PhotoAnalysisResult.empty(asset));
          }
          continue;
        }

        final stat = file.statSync();

        // Merge new analysis with existing cache
        final newCache = PhotoMetadataCache(
          assetId: assetId,
          fileSize: stat.size,
          width: asset.width,
          height: asset.height,
          modifiedTimestamp: stat.modified.millisecondsSinceEpoch,
          // Use new values if computed, otherwise preserve cached values
          duplicateHash: analysisData?['duplicateHash'] as String? ?? existingCache?.duplicateHash,
          dHash: analysisData?['dHash'] as int? ?? existingCache?.dHash,
          blurScore: analysisData?['blurScore'] as double? ?? existingCache?.blurScore,
          badScore: analysisData?['badScore'] as double? ?? existingCache?.badScore,
          computedTimestamp: DateTime.now().millisecondsSinceEpoch,
        );

        processedResults.add(PhotoAnalysisResult(
          asset: asset,
          cache: newCache,
          duplicateHash: newCache.duplicateHash,
          dHash: newCache.dHash,
          blurScore: newCache.blurScore,
          badScore: newCache.badScore,
          enabledTypes: enabledTypes,
        ));
      } catch (e) {
        debugPrint('Error processing photo ${asset.id}: $e');
        // Fallback to cache if available
        if (existingCache != null) {
          processedResults.add(PhotoAnalysisResult.fromCache(asset, existingCache, enabledTypes));
        } else {
          processedResults.add(PhotoAnalysisResult.empty(asset));
        }
      }
    }

    return [...fullyCachedResults, ...processedResults];
  }

  int _getBucketKey(int dHash) {
    // Use more bits (20 bits) for better distribution and smaller buckets
    // This reduces O(n²) comparisons within buckets
    return dHash & 0xFFFFF; // 20 bits = ~1M buckets
  }

  int _hammingDistance(int hash1, int hash2) {
    int distance = 0;
    int diff = hash1 ^ hash2;
    while (diff != 0) {
      distance++;
      diff &= diff - 1; // Clear least significant bit
    }
    return distance;
  }
}

/// Hash entry for similar photo grouping
class _HashEntry {
  final AssetEntity asset;
  final int dHash;

  _HashEntry(this.asset, this.dHash);
}

/// Top-level function for isolate to analyze a batch of photos
List<Map<String, dynamic>> _analyzeBatchInIsolate(Map<String, dynamic> data) {
  final thumbnails = (data['thumbnails'] as List).cast<Map<String, dynamic>>();
  final enabledTypes = (data['enabledTypes'] as List).cast<String>().toSet();

  return thumbnails.map((item) {
    final thumbnailBytes = item['thumbnailBytes'] as Uint8List?;
    final assetId = item['assetId'] as String;

    if (thumbnailBytes == null) {
      return {'assetId': assetId};
    }

    try {
      final image = img.decodeImage(thumbnailBytes);
      if (image == null) {
        return {'assetId': assetId};
      }

      String? duplicateHash;
      int? dHash;
      double? blurScore;
      double? badScore;

      // Compute duplicate hash (MD5 of thumbnail with quality 100 for consistency)
      // Note: For exact duplicates, we should ideally use full file hash,
      // but thumbnail hash is faster and works for most cases
      if (enabledTypes.contains('duplicates')) {
        // Use a consistent thumbnail size and quality for reliable hashing
        duplicateHash = md5.convert(thumbnailBytes).toString();
      }

      // Compute dHash for similarity
      if (enabledTypes.contains('similar')) {
        dHash = _calculateDHash(image);
      }

      // Compute blur score
      if (enabledTypes.contains('blurry') || enabledTypes.contains('bad')) {
        blurScore = _computeBlurScore(image);
      }

      // Compute bad photo score
      if (enabledTypes.contains('bad')) {
        badScore = _analyzeBadPhotoScore(image, blurScore ?? 0.0);
      }

      return {
        'assetId': assetId,
        'duplicateHash': duplicateHash,
        'dHash': dHash,
        'blurScore': blurScore,
        'badScore': badScore,
      };
    } catch (e) {
      return {'assetId': assetId};
    }
  }).toList();
}

/// Calculate dHash from image
int _calculateDHash(img.Image image) {
  try {
    // Resize to 9x8 for dHash
    final resized = img.copyResize(image, width: 9, height: 8);
    final gray = img.grayscale(resized);

    int hash = 0;
    for (int y = 0; y < 8; y++) {
      for (int x = 0; x < 8; x++) {
        final leftPixel = gray.getPixel(x, y);
        final rightPixel = gray.getPixel(x + 1, y);

        final leftGray = leftPixel.r.toDouble();
        final rightGray = rightPixel.r.toDouble();

        hash = (hash << 1) | (leftGray > rightGray ? 1 : 0);
      }
    }

    return hash;
  } catch (e) {
    return 0;
  }
}

/// Compute blur score using Laplacian variance
double _computeBlurScore(img.Image image) {
  try {
    final gray = img.grayscale(image);
    final width = gray.width;
    final height = gray.height;
    final laplacian = <double>[];

    // Sample every 2nd pixel for performance (thumbnail is already small)
    const step = 2;
    for (int y = step; y < height - step; y += step) {
      for (int x = step; x < width - step; x += step) {
        final center = gray.getPixel(x, y).r.toDouble();
        final top = gray.getPixel(x, y - step).r.toDouble();
        final bottom = gray.getPixel(x, y + step).r.toDouble();
        final left = gray.getPixel(x - step, y).r.toDouble();
        final right = gray.getPixel(x + step, y).r.toDouble();

        final lapValue = (4 * center - (top + bottom + left + right)).abs();
        laplacian.add(lapValue);
      }
    }

    if (laplacian.isEmpty) return 0.0;

    final mean = laplacian.reduce((a, b) => a + b) / laplacian.length;
    final variance = laplacian
            .map((v) => (v - mean) * (v - mean))
            .reduce((a, b) => a + b) /
        laplacian.length;

    return variance;
  } catch (e) {
    return 0.0;
  }
}

/// Analyze bad photo score
double _analyzeBadPhotoScore(img.Image image, double blurScore) {
  // Returns 0-100 where 0-30 = bad, 30-100 = normal
  if (blurScore < 30.0) {
    return blurScore; // Very blurry = bad
  }

  // Check brightness/overexposure
  final brightness = _computeBrightness(image);
  if (brightness < 10 || brightness > 240) {
    return 20.0; // Too dark or overexposed
  }

  return 50.0; // Normal
}

double _computeBrightness(img.Image image) {
  int total = 0;
  int count = 0;
  const step = 5; // Sample every 5th pixel

  for (int y = 0; y < image.height; y += step) {
    for (int x = 0; x < image.width; x += step) {
      final pixel = image.getPixel(x, y);
      total += (pixel.r + pixel.g + pixel.b) ~/ 3;
      count++;
    }
  }

  return count > 0 ? total / count : 128.0;
}

/// Result of analyzing a single photo
class PhotoAnalysisResult {
  final AssetEntity asset;
  final PhotoMetadataCache? cache;
  final String? duplicateHash;
  final int? dHash;
  final double? blurScore;
  final double? badScore;
  final Set<String> enabledTypes;

  PhotoAnalysisResult({
    required this.asset,
    this.cache,
    this.duplicateHash,
    this.dHash,
    this.blurScore,
    this.badScore,
    required this.enabledTypes,
  });

  factory PhotoAnalysisResult.fromCache(
    AssetEntity asset,
    PhotoMetadataCache cache,
    Set<String> enabledTypes,
  ) {
    return PhotoAnalysisResult(
      asset: asset,
      cache: cache,
      duplicateHash: enabledTypes.contains('duplicates') ? cache.duplicateHash : null,
      dHash: enabledTypes.contains('similar') ? cache.dHash : null,
      blurScore: enabledTypes.contains('blurry') ? cache.blurScore : null,
      badScore: enabledTypes.contains('bad') ? cache.badScore : null,
      enabledTypes: enabledTypes,
    );
  }

  factory PhotoAnalysisResult.empty(AssetEntity asset) {
    return PhotoAnalysisResult(
      asset: asset,
      enabledTypes: {},
    );
  }
}

/// Aggregated analysis result
class OptimizedAnalysisResult {
  final Map<String, List<AssetEntity>> duplicateGroups;
  final List<MapEntry<AssetEntity, double>> blurryPhotos;
  final List<List<AssetEntity>> similarGroups;
  final List<BadPhotoInfo> badPhotos;
  final int imagesProcessed;

  OptimizedAnalysisResult({
    required this.duplicateGroups,
    required this.blurryPhotos,
    required this.similarGroups,
    required this.badPhotos,
    required this.imagesProcessed,
  });
}
