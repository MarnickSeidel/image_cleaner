import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

import 'pending_deletions_service.dart';
import 'safe_photos_service.dart';
import 'photo_metadata_cache_service.dart';
import 'photo_analysis_service.dart' show BadPhotoInfo;
import 'optimized_photo_analysis_service.dart' show PhotoAnalysisResult, OptimizedPhotoAnalysisService;

/// Progressive result emitted during scanning
class ProgressiveScanResult {
  final Map<String, List<AssetEntity>> duplicateGroups;
  final List<MapEntry<AssetEntity, double>> blurryPhotos;
  final List<List<AssetEntity>> similarGroups;
  final List<BadPhotoInfo> badPhotos;
  final int imagesProcessed;
  final int totalImages;
  final bool isComplete;

  ProgressiveScanResult({
    required this.duplicateGroups,
    required this.blurryPhotos,
    required this.similarGroups,
    required this.badPhotos,
    required this.imagesProcessed,
    required this.totalImages,
    this.isComplete = false,
  });

  ProgressiveScanResult copyWith({
    Map<String, List<AssetEntity>>? duplicateGroups,
    List<MapEntry<AssetEntity, double>>? blurryPhotos,
    List<List<AssetEntity>>? similarGroups,
    List<BadPhotoInfo>? badPhotos,
    int? imagesProcessed,
    int? totalImages,
    bool? isComplete,
  }) {
    return ProgressiveScanResult(
      duplicateGroups: duplicateGroups ?? this.duplicateGroups,
      blurryPhotos: blurryPhotos ?? this.blurryPhotos,
      similarGroups: similarGroups ?? this.similarGroups,
      badPhotos: badPhotos ?? this.badPhotos,
      imagesProcessed: imagesProcessed ?? this.imagesProcessed,
      totalImages: totalImages ?? this.totalImages,
      isComplete: isComplete ?? this.isComplete,
    );
  }
}

/// Service for progressive/lazy loading photo analysis
class ProgressivePhotoAnalysisService {
  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  final SafePhotosService _safePhotosService = SafePhotosService();
  final PhotoMetadataCacheService _cacheService = PhotoMetadataCacheService();

  // Progressive state
  final Map<String, List<AssetEntity>> _duplicateGroups = {};
  final Map<int, Map<int, List<_HashEntry>>> _similarBuckets = {};
  final List<MapEntry<AssetEntity, double>> _blurryPhotos = [];
  final List<BadPhotoInfo> _badPhotos = [];

  /// Scan photos progressively, emitting results as they're found
  Stream<ProgressiveScanResult> scanProgressive({
    required AssetPathEntity allAssetsAlbum,
    required Set<String> enabledTypes,
    int? maxAssetsToScan,
    int progressUpdateInterval = 10, // Emit progress every N images (smaller = more frequent updates)
  }) async* {
    await _cacheService.init();

    // Reset state
    _duplicateGroups.clear();
    _similarBuckets.clear();
    _blurryPhotos.clear();
    _badPhotos.clear();

    // Load filters
    final trashIds = await _deletionsService.loadPendingDeletions();
    final trashIdsSet = trashIds.toSet();
    final safeIdsSet = _safePhotosService.getAllSafePhotoIds();

    // Get total assets
    final totalAssets = await allAssetsAlbum.assetCountAsync;
    final limit = maxAssetsToScan ?? totalAssets;
    final assetsToScan = limit < totalAssets ? limit : totalAssets;

    debugPrint('Progressive scan: $assetsToScan assets');

    // Process in batches
    const loadBatchSize = 200;
    const processBatchSize = 30;
    int processed = 0;
    int start = 0;

    while (start < assetsToScan) {
      final end = (start + loadBatchSize < assetsToScan) 
          ? start + loadBatchSize 
          : assetsToScan;
      
      final batch = await allAssetsAlbum.getAssetListRange(
        start: start,
        end: end,
      );

      // Filter assets
      final filtered = batch.where((asset) {
        if (asset.type != AssetType.image) return false;
        final assetId = asset.id.toString();
        return !trashIdsSet.contains(assetId) && !safeIdsSet.contains(assetId);
      }).toList();

      // Process in chunks
      for (int i = 0; i < filtered.length; i += processBatchSize) {
        final processBatch = filtered.skip(i).take(processBatchSize).toList();
        
        // Use the optimized batch analysis
        final optimizedService = OptimizedPhotoAnalysisService();
        final batchResults = await optimizedService.analyzeBatch(
          processBatch,
          enabledTypes,
        );

        // Incrementally aggregate
        _aggregateBatchIncremental(batchResults, enabledTypes);
        processed += batchResults.length;

        // Save caches periodically
        if (processed % 200 == 0) {
          final cachesToSave = batchResults
              .where((r) => r.cache != null)
              .map((r) => r.cache!)
              .toList();
          if (cachesToSave.isNotEmpty) {
            await _cacheService.saveBatch(cachesToSave);
          }
        }

        // Emit progress after each process batch to keep UI responsive
        // This ensures UI updates smoothly during scanning
        final shouldEmit = processed % progressUpdateInterval == 0;
        
        if (shouldEmit) {
          final similarGroups = _finalizeSimilarGroups();
          
          // Filter duplicate groups to only include groups with 2+ photos
          final filteredDuplicates = <String, List<AssetEntity>>{};
          for (final entry in _duplicateGroups.entries) {
            if (entry.value.length >= 2) {
              filteredDuplicates[entry.key] = entry.value;
            }
          }
          
          // Filter similar groups to only include groups with 2+ photos
          final filteredSimilar = similarGroups.where((group) => group.length >= 2).toList();
          
          yield ProgressiveScanResult(
            duplicateGroups: filteredDuplicates,
            blurryPhotos: List.from(_blurryPhotos),
            similarGroups: filteredSimilar,
            badPhotos: List.from(_badPhotos),
            imagesProcessed: processed,
            totalImages: assetsToScan,
            isComplete: false,
          );
        }
      }

      start += loadBatchSize;
    }

    // Final result - filter all groups
    final similarGroups = _finalizeSimilarGroups();
    
    // Filter duplicate groups to only include groups with 2+ photos
    final filteredDuplicates = <String, List<AssetEntity>>{};
    for (final entry in _duplicateGroups.entries) {
      if (entry.value.length >= 2) {
        filteredDuplicates[entry.key] = entry.value;
      }
    }
    
    // Filter similar groups to only include groups with 2+ photos
    final filteredSimilar = similarGroups.where((group) => group.length >= 2).toList();

    yield ProgressiveScanResult(
      duplicateGroups: filteredDuplicates,
      blurryPhotos: _blurryPhotos,
      similarGroups: filteredSimilar,
      badPhotos: _badPhotos,
      imagesProcessed: processed,
      totalImages: assetsToScan,
      isComplete: true,
    );
  }

  void _aggregateBatchIncremental(
    List<PhotoAnalysisResult> batchResults,
    Set<String> enabledTypes,
  ) {
    for (final result in batchResults) {
      if (enabledTypes.contains('duplicates') && result.duplicateHash != null) {
        _duplicateGroups
            .putIfAbsent(result.duplicateHash!, () => [])
            .add(result.asset);
      }

      if (enabledTypes.contains('similar') && result.dHash != null) {
        final bucketKey = _getBucketKey(result.dHash!);
        _similarBuckets.putIfAbsent(bucketKey, () => {});
        final bucket = _similarBuckets[bucketKey]!;
        bucket.putIfAbsent(result.dHash!, () => []).add(
          _HashEntry(result.asset, result.dHash!),
        );
      }

      if (enabledTypes.contains('blurry') && 
          result.blurScore != null && 
          result.blurScore! < 50.0) {
        _blurryPhotos.add(MapEntry(result.asset, result.blurScore!));
      }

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

  List<List<AssetEntity>> _finalizeSimilarGroups() {
    const similarityThreshold = 10;
    final groups = <List<AssetEntity>>[];
    final processed = <int>{};

    for (final bucket in _similarBuckets.values) {
      for (final entry in bucket.entries) {
        final dHash = entry.key;
        if (processed.contains(dHash)) continue;

        final candidates = entry.value;
        if (candidates.length < 2) continue;

        final similarHashes = <int>{dHash};
        for (final otherEntry in bucket.entries) {
          if (otherEntry.key == dHash) continue;
          final distance = _hammingDistance(dHash, otherEntry.key);
          if (distance <= similarityThreshold) {
            similarHashes.add(otherEntry.key);
          }
        }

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

  int _getBucketKey(int dHash) => dHash & 0xFFFFF;
  int _hammingDistance(int hash1, int hash2) {
    int distance = 0;
    int diff = hash1 ^ hash2;
    while (diff != 0) {
      distance++;
      diff &= diff - 1;
    }
    return distance;
  }
}


class _HashEntry {
  final AssetEntity asset;
  final int dHash;
  _HashEntry(this.asset, this.dHash);
}

