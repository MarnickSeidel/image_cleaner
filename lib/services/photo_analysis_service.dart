import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:image/image.dart' as img;

import 'pending_deletions_service.dart';
import 'safe_photos_service.dart';

/// Result of photo analysis
class AnalysisResult {
  final Map<String, List<AssetEntity>> duplicateGroups;
  final List<MapEntry<AssetEntity, double>> blurryPhotos;
  final List<List<AssetEntity>> similarPhotoGroups;
  final List<BadPhotoInfo> badPhotos;
  final int imagesProcessed;
  final int duplicatesFoundCount;
  final int blurryPhotosFoundCount;
  final int similarGroupsFoundCount;
  final int badPhotosFoundCount;

  AnalysisResult({
    required this.duplicateGroups,
    required this.blurryPhotos,
    required this.similarPhotoGroups,
    required this.badPhotos,
    required this.imagesProcessed,
    required this.duplicatesFoundCount,
    required this.blurryPhotosFoundCount,
    required this.similarGroupsFoundCount,
    required this.badPhotosFoundCount,
  });
}

/// Callback for progress updates
typedef ProgressCallback = void Function({
  required int imagesProcessed,
  required int duplicatesFound,
  required int blurryFound,
  required int similarFound,
  required int badPhotosFound,
});

/// Information about a bad photo
class BadPhotoInfo {
  final AssetEntity asset;
  final bool isBlurry;
  final double blurScore;
  final double badScore; // 0-100 score for non-blurry bad photos

  BadPhotoInfo({
    required this.asset,
    required this.isBlurry,
    required this.blurScore,
    required this.badScore,
  });

  bool get isBad => isBlurry || badScore <= 30;

  // Helper getters for UI display
  bool get isDark => badScore <= 30 && !isBlurry;
  bool get isPocketShot => badScore <= 30 && !isBlurry;
  bool get isScreenshot =>
      false; // Removed screenshot detection as it was causing false positives
}

/// Get bad photo score from image bytes (public API - top-level for isolate)
/// Returns a score from 0-100 where 0-30 = definitely bad, 30-100 = normal
double getBadScore(Uint8List imageBytes) {
  return _analyzeBadPhotoScoreIsolate(imageBytes);
}

/// Check if a photo is bad based on score (public API)
bool isBadPhoto(double score) {
  return score <= 30;
}

/// Service for analyzing photos to find duplicates, similar photos, and blurry photos
class PhotoAnalysisService {
  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  final SafePhotosService _safePhotosService = SafePhotosService();

  /// Analyze all photos for duplicates, blurry photos, and similar photos
  Future<AnalysisResult> analyzeAll({
    required AssetPathEntity allAssetsAlbum,
    ProgressCallback? onProgress,
    int? maxAssetsToScan,
  }) async {
    // Load trash IDs to filter them out
    final trashIds = await _deletionsService.loadPendingDeletions();
    final trashIdsSet = trashIds.toSet();
    debugPrint('Filtering out ${trashIds.length} photos already in trash');

    // Run all analyses in parallel
    final results = await Future.wait([
      _findDuplicates(
        allAssetsAlbum,
        trashIdsSet,
        _safePhotosService.getAllSafePhotoIds(),
        onProgress,
        maxAssetsToScan,
      ),
      _findBlurryPhotos(
        allAssetsAlbum,
        trashIdsSet,
        _safePhotosService.getAllSafePhotoIds(),
        onProgress,
        maxAssetsToScan,
      ),
      _findSimilarPhotos(
        allAssetsAlbum,
        trashIdsSet,
        _safePhotosService.getAllSafePhotoIds(),
        onProgress,
        maxAssetsToScan,
      ),
    ]);

    final duplicates = results[0] as Map<String, List<AssetEntity>>;
    final blurry = results[1] as List<MapEntry<AssetEntity, double>>;
    final similar = results[2] as List<List<AssetEntity>>;

    return AnalysisResult(
      duplicateGroups: duplicates,
      blurryPhotos: blurry,
      similarPhotoGroups: similar,
      badPhotos: [],
      imagesProcessed: 0, // Will be updated by individual methods
      duplicatesFoundCount: duplicates.length,
      blurryPhotosFoundCount: blurry.length,
      similarGroupsFoundCount: similar.length,
      badPhotosFoundCount: 0,
    );
  }

  /// Find duplicate photos using MD5 hash of thumbnails
  Future<Map<String, List<AssetEntity>>> findDuplicates({
    required AssetPathEntity allAssetsAlbum,
    ProgressCallback? onProgress,
    int? maxAssetsToScan,
  }) async {
    final trashIds = await _deletionsService.loadPendingDeletions();
    final trashIdsSet = trashIds.toSet();
    final safeIdsSet = _safePhotosService.getAllSafePhotoIds();
    return _findDuplicates(
      allAssetsAlbum,
      trashIdsSet,
      safeIdsSet,
      onProgress,
      maxAssetsToScan,
    );
  }

  Future<List<MapEntry<AssetEntity, double>>> findBlurryPhotos({
    required AssetPathEntity allAssetsAlbum,
    ProgressCallback? onProgress,
    int? maxAssetsToScan,
  }) async {
    final trashIds = await _deletionsService.loadPendingDeletions();
    final trashIdsSet = trashIds.toSet();
    final safeIdsSet = _safePhotosService.getAllSafePhotoIds();
    return _findBlurryPhotos(
      allAssetsAlbum,
      trashIdsSet,
      safeIdsSet,
      onProgress,
      maxAssetsToScan,
    );
  }

  Future<List<List<AssetEntity>>> findSimilarPhotos({
    required AssetPathEntity allAssetsAlbum,
    ProgressCallback? onProgress,
    int? maxAssetsToScan,
  }) async {
    final trashIds = await _deletionsService.loadPendingDeletions();
    final trashIdsSet = trashIds.toSet();
    final safeIdsSet = _safePhotosService.getAllSafePhotoIds();
    return _findSimilarPhotos(
      allAssetsAlbum,
      trashIdsSet,
      safeIdsSet,
      onProgress,
      maxAssetsToScan,
    );
  }

  Future<List<BadPhotoInfo>> findBadPhotos({
    required AssetPathEntity allAssetsAlbum,
    ProgressCallback? onProgress,
    int? maxAssetsToScan,
  }) async {
    final trashIds = await _deletionsService.loadPendingDeletions();
    final trashIdsSet = trashIds.toSet();
    final safeIdsSet = _safePhotosService.getAllSafePhotoIds();
    return _findBadPhotos(
      allAssetsAlbum,
      trashIdsSet,
      safeIdsSet,
      onProgress,
      maxAssetsToScan,
    );
  }

  Future<Map<String, List<AssetEntity>>> _findDuplicates(
    AssetPathEntity allAssetsAlbum,
    Set<String> trashIdsSet,
    Set<String> safeIdsSet,
    ProgressCallback? onProgress,
    int? maxAssets,
  ) async {
    final Map<String, List<AssetEntity>> hashMap = {};
    int totalProcessed = 0;

    debugPrint('Starting optimized duplicate detection with thumbnails...');

    int start = 0;
    const int batchSize = 200;
    const int parallelBatchSize = 20;

    bool reachedLimit() => maxAssets != null && totalProcessed >= maxAssets;

    bool shouldContinue = true;

    while (shouldContinue) {
      final assets = await allAssetsAlbum.getAssetListRange(
        start: start,
        end: start + batchSize,
      );

      if (assets.isEmpty) break;

      final images = assets
          .where((a) =>
              a.type == AssetType.image &&
              !trashIdsSet.contains(a.id) &&
              !safeIdsSet.contains(a.id))
          .toList();

      if (images.isEmpty) {
        start += batchSize;
        continue;
      }

      for (int i = 0; i < images.length; i += parallelBatchSize) {
        final batch = images.skip(i).take(parallelBatchSize).toList();
        final List<MapEntry<AssetEntity, String>> hashResults = [];

        await Future.wait(
          batch.map((asset) async {
            try {
              final thumbnailBytes = await asset.thumbnailDataWithSize(
                const ThumbnailSize(100, 100),
                quality: 100,
              );

              if (thumbnailBytes != null) {
                final hash = md5.convert(thumbnailBytes).toString();
                hashResults.add(MapEntry(asset, hash));
              }
            } catch (e) {
              debugPrint('Error processing asset ${asset.id}: $e');
            }
          }),
        );

        for (final entry in hashResults) {
          final asset = entry.key;
          final hash = entry.value;

          if (!hashMap.containsKey(hash)) {
            hashMap[hash] = [];
          }
          hashMap[hash]!.add(asset);
          totalProcessed++;
          if (reachedLimit()) {
            shouldContinue = false;
            break;
          }
        }

        // Update progress
        if (onProgress != null && totalProcessed % 50 == 0) {
          onProgress(
            imagesProcessed: totalProcessed,
            duplicatesFound:
                hashMap.values.where((list) => list.length > 1).length,
            blurryFound: 0,
            similarFound: 0,
            badPhotosFound: 0,
          );
        }
        if (!shouldContinue) break;
      }

      start += batchSize;
      await Future.delayed(Duration.zero);
      if (!shouldContinue) break;
    }

    // Filter to only groups with 2+ photos
    final duplicateGroups = <String, List<AssetEntity>>{};
    for (final entry in hashMap.entries) {
      if (entry.value.length > 1) {
        duplicateGroups[entry.key] = entry.value;
      }
    }

    debugPrint('Found ${duplicateGroups.length} duplicate groups');
    return duplicateGroups;
  }

  /// Find blurry photos using Laplacian Variance
  Future<List<MapEntry<AssetEntity, double>>> _findBlurryPhotos(
    AssetPathEntity allAssetsAlbum,
    Set<String> trashIdsSet,
    Set<String> safeIdsSet,
    ProgressCallback? onProgress,
    int? maxAssets,
  ) async {
    const blurThreshold = 50.0;
    final List<MapEntry<AssetEntity, double>> blurryResults = [];
    int totalProcessed = 0;

    debugPrint('Starting blurry photo detection...');

    int start = 0;
    const int batchSize = 200;
    const int parallelBatchSize = 20;

    bool reachedLimit() => maxAssets != null && totalProcessed >= maxAssets;
    bool shouldContinue = true;

    while (shouldContinue) {
      final assets = await allAssetsAlbum.getAssetListRange(
        start: start,
        end: start + batchSize,
      );

      if (assets.isEmpty) break;

      final images = assets
          .where((a) =>
              a.type == AssetType.image &&
              !trashIdsSet.contains(a.id) &&
              !safeIdsSet.contains(a.id))
          .toList();

      if (images.isEmpty) {
        start += batchSize;
        continue;
      }

      for (int i = 0; i < images.length; i += parallelBatchSize) {
        final batch = images.skip(i).take(parallelBatchSize).toList();
        final List<MapEntry<AssetEntity, double>> blurScores = [];

        await Future.wait(
          batch.map((asset) async {
            try {
              final thumbnailBytes = await asset.thumbnailDataWithSize(
                const ThumbnailSize(256, 256),
                quality: 100,
              );

              if (thumbnailBytes != null) {
                final blurScore =
                    await compute(_calculateLaplacianVariance, thumbnailBytes);

                if (blurScore < blurThreshold) {
                  blurScores.add(MapEntry(asset, blurScore));
                }
              }
            } catch (e) {
              debugPrint('Error processing asset ${asset.id} for blur: $e');
            }
          }),
        );

        blurryResults.addAll(blurScores);
        totalProcessed += batch.length;
        if (reachedLimit()) {
          shouldContinue = false;
          break;
        }

        // Update progress
        if (onProgress != null && totalProcessed % 50 == 0) {
          onProgress(
            imagesProcessed: totalProcessed,
            duplicatesFound: 0,
            blurryFound: blurryResults.length,
            similarFound: 0,
            badPhotosFound: 0,
          );
        }
        if (!shouldContinue) break;
      }

      start += batchSize;
      await Future.delayed(Duration.zero);
      if (!shouldContinue) break;
    }

    blurryResults.sort((a, b) => a.value.compareTo(b.value));
    debugPrint('Found ${blurryResults.length} blurry photos');
    return blurryResults;
  }

  /// Find similar photos using dHash
  Future<List<List<AssetEntity>>> _findSimilarPhotos(
    AssetPathEntity allAssetsAlbum,
    Set<String> trashIdsSet,
    Set<String> safeIdsSet,
    ProgressCallback? onProgress,
    int? maxAssets,
  ) async {
    const similarityThreshold = 10;
    final Map<int, List<MapEntry<AssetEntity, int>>> buckets = {};
    int totalProcessed = 0;

    debugPrint('Starting dHash-based similar photo detection...');

    int start = 0;
    const int batchSize = 200;
    const int parallelBatchSize = 20;

    bool reachedLimit() => maxAssets != null && totalProcessed >= maxAssets;
    bool shouldContinue = true;

    while (shouldContinue) {
      final assets = await allAssetsAlbum.getAssetListRange(
        start: start,
        end: start + batchSize,
      );

      if (assets.isEmpty) break;

      final images = assets
          .where((a) =>
              a.type == AssetType.image &&
              !trashIdsSet.contains(a.id) &&
              !safeIdsSet.contains(a.id))
          .toList();

      if (images.isEmpty) {
        start += batchSize;
        continue;
      }

      for (int i = 0; i < images.length; i += parallelBatchSize) {
        final batch = images.skip(i).take(parallelBatchSize).toList();
        final List<MapEntry<AssetEntity, int>> hashResults = [];

        await Future.wait(
          batch.map((asset) async {
            try {
              final thumbnailBytes = await asset.thumbnailDataWithSize(
                const ThumbnailSize(64, 64),
                quality: 100,
              );

              if (thumbnailBytes != null) {
                final dHash = await compute(_calculateDHash, thumbnailBytes);
                hashResults.add(MapEntry(asset, dHash));
              }
            } catch (e) {
              debugPrint('Error processing asset ${asset.id} for dHash: $e');
            }
          }),
        );

        for (final entry in hashResults) {
          final hash = entry.value;
          final bucketKey = _getBucketKey(hash);

          if (!buckets.containsKey(bucketKey)) {
            buckets[bucketKey] = [];
          }
          buckets[bucketKey]!.add(entry);
        }

        totalProcessed += batch.length;
        if (reachedLimit()) {
          shouldContinue = false;
          break;
        }

        // Update progress
        if (onProgress != null && totalProcessed % 50 == 0) {
          final similarGroups =
              _groupSimilarPhotos(buckets, similarityThreshold);
          onProgress(
            imagesProcessed: totalProcessed,
            duplicatesFound: 0,
            blurryFound: 0,
            similarFound: similarGroups.length,
            badPhotosFound: 0,
          );
        }
        if (!shouldContinue) break;
      }

      start += batchSize;
      await Future.delayed(Duration.zero);
      if (!shouldContinue) break;
    }

    final similarGroups = _groupSimilarPhotos(buckets, similarityThreshold);
    debugPrint('Found ${similarGroups.length} similar photo groups');
    return similarGroups;
  }

  /// Calculate Laplacian Variance (sharpness score) for blur detection
  static double _calculateLaplacianVariance(Uint8List imageBytes) {
    try {
      final image = img.decodeImage(imageBytes);
      if (image == null) return 0.0;

      final gray = img.grayscale(image);
      final width = gray.width;
      final height = gray.height;
      final laplacian = <double>[];

      for (int y = 1; y < height - 1; y++) {
        for (int x = 1; x < width - 1; x++) {
          final centerPixel = gray.getPixel(x, y);
          final topPixel = gray.getPixel(x, y - 1);
          final bottomPixel = gray.getPixel(x, y + 1);
          final leftPixel = gray.getPixel(x - 1, y);
          final rightPixel = gray.getPixel(x + 1, y);

          final center = centerPixel.r.toDouble();
          final top = topPixel.r.toDouble();
          final bottom = bottomPixel.r.toDouble();
          final left = leftPixel.r.toDouble();
          final right = rightPixel.r.toDouble();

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
      debugPrint('Error calculating Laplacian variance: $e');
      return 0.0;
    }
  }

  /// Calculate dHash (Difference Hash) for perceptual similarity
  static int _calculateDHash(Uint8List imageBytes) {
    try {
      final image = img.decodeImage(imageBytes);
      if (image == null) return 0;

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
      debugPrint('Error calculating dHash: $e');
      return 0;
    }
  }

  /// Calculate Hamming distance between two dHash values
  static int _hammingDistance(int hash1, int hash2) {
    int distance = 0;
    int xor = hash1 ^ hash2;
    while (xor != 0) {
      distance++;
      xor &= xor - 1;
    }
    return distance;
  }

  /// Get bucket key from hash (first 12 bits for efficient bucketing)
  static int _getBucketKey(int hash) {
    return (hash & 0xFFFFFFFFFFFFF000) >> 52;
  }

  /// Group similar photos using buckets and Hamming distance
  List<List<AssetEntity>> _groupSimilarPhotos(
      Map<int, List<MapEntry<AssetEntity, int>>> buckets, int threshold) {
    final List<List<AssetEntity>> groups = [];
    final Set<AssetEntity> processed = {};

    for (final bucketEntries in buckets.values) {
      if (bucketEntries.length < 2) continue;

      for (int i = 0; i < bucketEntries.length; i++) {
        final entry1 = bucketEntries[i];
        final asset1 = entry1.key;
        if (processed.contains(asset1)) continue;

        final similar = <AssetEntity>[asset1];
        processed.add(asset1);

        for (int j = i + 1; j < bucketEntries.length; j++) {
          final entry2 = bucketEntries[j];
          final asset2 = entry2.key;
          if (processed.contains(asset2)) continue;

          final distance = _hammingDistance(entry1.value, entry2.value);

          if (distance <= threshold) {
            similar.add(asset2);
            processed.add(asset2);
          }
        }

        if (similar.length > 1) {
          groups.add(similar);
        }
      }
    }

    return groups;
  }

  /// Find bad photos (dark, pocket shots, screenshots)
  Future<List<BadPhotoInfo>> _findBadPhotos(
    AssetPathEntity allAssetsAlbum,
    Set<String> trashIdsSet,
    Set<String> safeIdsSet,
    ProgressCallback? onProgress,
    int? maxAssets,
  ) async {
    final List<BadPhotoInfo> badPhotos = [];
    int totalProcessed = 0;

    debugPrint('Starting bad photo detection...');

    int start = 0;
    const int batchSize = 200;
    const int parallelBatchSize = 20;

    bool reachedLimit() => maxAssets != null && totalProcessed >= maxAssets;
    bool shouldContinue = true;

    while (shouldContinue) {
      final assets = await allAssetsAlbum.getAssetListRange(
        start: start,
        end: start + batchSize,
      );

      if (assets.isEmpty) break;

      final images = assets
          .where((a) =>
              a.type == AssetType.image &&
              !trashIdsSet.contains(a.id) &&
              !safeIdsSet.contains(a.id))
          .toList();

      if (images.isEmpty) {
        start += batchSize;
        continue;
      }

      for (int i = 0; i < images.length; i += parallelBatchSize) {
        final batch = images.skip(i).take(parallelBatchSize).toList();
        final List<BadPhotoInfo> batchResults = [];

        await Future.wait(
          batch.map((asset) async {
            try {
              final thumbnailBytes = await asset.thumbnailDataWithSize(
                const ThumbnailSize(128, 128),
                quality: 100,
              );

              if (thumbnailBytes != null) {
                final analysisResult = await compute(
                  _analyzeBadPhotoIsolate,
                  thumbnailBytes,
                );

                if (analysisResult.isBad) {
                  batchResults.add(BadPhotoInfo(
                    asset: asset,
                    isBlurry: analysisResult.isBlurry,
                    blurScore: analysisResult.blurScore,
                    badScore: analysisResult.badScore,
                  ));
                }
              }
            } catch (e) {
              debugPrint(
                  'Error processing asset ${asset.id} for bad photo: $e');
            }
          }),
        );

        badPhotos.addAll(batchResults);
        totalProcessed += batch.length;
        if (reachedLimit()) {
          shouldContinue = false;
          break;
        }

        // Update progress
        if (onProgress != null && totalProcessed % 50 == 0) {
          onProgress(
            imagesProcessed: totalProcessed,
            duplicatesFound: 0,
            blurryFound: 0,
            similarFound: 0,
            badPhotosFound: badPhotos.length,
          );
        }
        if (!shouldContinue) break;
      }

      start += batchSize;
      await Future.delayed(Duration.zero);
      if (!shouldContinue) break;
    }

    debugPrint('Found ${badPhotos.length} bad photos');
    return badPhotos;
  }
}

/// Result of bad photo analysis (serializable for isolate)
class _BadPhotoAnalysisResult {
  final bool isBlurry;
  final double blurScore;
  final double badScore; // 0-100 score for non-blurry bad photos

  _BadPhotoAnalysisResult({
    required this.isBlurry,
    required this.blurScore,
    required this.badScore,
  });

  bool get isBad => isBlurry || badScore <= 30;
}

/// Analyze a photo for bad photo characteristics (runs in isolate)
// Top-level function for isolate
_BadPhotoAnalysisResult _analyzeBadPhotoIsolate(Uint8List imageBytes) {
  try {
    final image = img.decodeImage(imageBytes);
    if (image == null) {
      return _BadPhotoAnalysisResult(
        isBlurry: false,
        blurScore: 0.0,
        badScore: 100.0, // Assume good if can't decode
      );
    }

    final gray = img.grayscale(image);

    // Calculate blur score (keep existing blur detection)
    final blurScore = _computeBlurScore(gray);
    const blurThreshold = 50.0;
    final isBlurry = blurScore < blurThreshold;

    // Calculate bad photo score (only for non-blurry photos)
    final badScore = _analyzeBadPhotoScoreIsolate(imageBytes);

    return _BadPhotoAnalysisResult(
      isBlurry: isBlurry,
      blurScore: blurScore,
      badScore: badScore,
    );
  } catch (e) {
    debugPrint('Error in _analyzeBadPhotoIsolate: $e');
    return _BadPhotoAnalysisResult(
      isBlurry: false,
      blurScore: 0.0,
      badScore: 100.0,
    );
  }
}

/// Analyze bad photo score using multi-signal scoring system (0-100)
/// 0-30 = definitely bad, 30-100 = normal
double _analyzeBadPhotoScoreIsolate(Uint8List imageBytes) {
  try {
    final image = img.decodeImage(imageBytes);
    if (image == null) return 100.0; // Assume good if can't decode

    final gray = img.grayscale(image);

    // Compute all signals
    final luminance = _computeLuminance(gray);
    final entropy = _computeEntropy(gray);
    final edgeDensity = _computeEdgeDensity(gray);
    final colorVariance = _computeColorVariance(image);
    final highlightClipping = _computeHighlightClipping(image);

    // Start with perfect score (100)
    double score = 100.0;

    // Signal 1: Low luminance (too dark)
    // Penalize if average brightness is very low
    if (luminance < 25) {
      score -= 40; // Strong penalty for very dark
    } else if (luminance < 40) {
      score -= 25; // Moderate penalty for dark
    } else if (luminance < 60) {
      score -= 10; // Light penalty for somewhat dark
    }

    // Signal 2: High luminance (overexposed) - check histogram skew
    if (luminance > 200) {
      score -= 35; // Very bright
    } else if (luminance > 180) {
      score -= 20; // Bright
    }

    // Signal 3: Low entropy (no detail)
    // Low entropy means most pixels are similar (pocket shots, blank screens)
    if (entropy < 0.05) {
      score -= 30; // Very low detail
    } else if (entropy < 0.15) {
      score -= 15; // Low detail
    } else if (entropy < 0.25) {
      score -= 5; // Somewhat low detail
    }

    // Signal 4: Low edge density (no structure)
    if (edgeDensity < 0.01) {
      score -= 25; // Almost no edges
    } else if (edgeDensity < 0.03) {
      score -= 10; // Very few edges
    }

    // Signal 5: Very low color variance (pocket/black shots)
    if (colorVariance < 100) {
      score -= 20; // Almost uniform color
    } else if (colorVariance < 300) {
      score -= 10; // Low color variation
    }

    // Signal 6: Highlight clipping (washed out white areas)
    if (highlightClipping > 0.3) {
      score -= 25; // Many pixels clipped to white
    } else if (highlightClipping > 0.15) {
      score -= 12; // Some clipping
    }

    // Overexposed detection: multiple signals together
    // High brightness + low edges + low variance = overexposed
    if (luminance > 170 && edgeDensity < 0.05 && colorVariance < 500) {
      score -= 15; // Additional penalty for overexposed combo
    }

    // Clamp score to 0-100 range
    return score.clamp(0.0, 100.0);
  } catch (e) {
    debugPrint('Error in _analyzeBadPhotoScoreIsolate: $e');
    return 100.0; // Assume good on error
  }
}

/// Compute average luminance (0-255)
double _computeLuminance(img.Image gray) {
  final width = gray.width;
  final height = gray.height;
  double totalLuminance = 0.0;
  int pixelCount = 0;

  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final pixel = gray.getPixel(x, y);
      totalLuminance += pixel.r.toDouble();
      pixelCount++;
    }
  }

  return pixelCount > 0 ? totalLuminance / pixelCount : 0.0;
}

/// Compute entropy (normalized 0-1, higher = more detail)
double _computeEntropy(img.Image gray) {
  final width = gray.width;
  final height = gray.height;
  final histogram = <int, int>{};
  int totalPixels = 0;

  // Build histogram
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final pixel = gray.getPixel(x, y);
      final brightness = pixel.r.toInt();
      histogram[brightness] = (histogram[brightness] ?? 0) + 1;
      totalPixels++;
    }
  }

  if (totalPixels == 0 || histogram.isEmpty) return 0.0;

  // Calculate simplified entropy: number of unique brightness levels normalized
  // More unique levels = higher entropy = more detail
  final uniqueLevels = histogram.length;
  // Normalize: 0-1 range (max would be 256 unique levels)
  return (uniqueLevels / 256.0).clamp(0.0, 1.0);
}

/// Compute edge density (0-1, higher = more edges/structure)
double _computeEdgeDensity(img.Image gray) {
  final width = gray.width;
  final height = gray.height;
  int edgeCount = 0;
  int totalComparisons = 0;
  const edgeThreshold = 30;

  for (int y = 1; y < height - 1; y++) {
    for (int x = 1; x < width - 1; x++) {
      final center = gray.getPixel(x, y).r;
      final right = gray.getPixel(x + 1, y).r;
      final bottom = gray.getPixel(x, y + 1).r;

      if ((center - right).abs() > edgeThreshold ||
          (center - bottom).abs() > edgeThreshold) {
        edgeCount++;
      }
      totalComparisons += 2;
    }
  }

  return totalComparisons > 0 ? edgeCount / totalComparisons : 0.0;
}

/// Compute color variance (higher = more color variation)
double _computeColorVariance(img.Image image) {
  final width = image.width;
  final height = image.height;
  final colorValues = <double>[];

  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final pixel = image.getPixel(x, y);
      final r = pixel.r.toDouble();
      final g = pixel.g.toDouble();
      final b = pixel.b.toDouble();
      final intensity = (r + g + b) / 3;
      colorValues.add(intensity);
    }
  }

  if (colorValues.isEmpty) return 0.0;

  final mean = colorValues.reduce((a, b) => a + b) / colorValues.length;
  final variance =
      colorValues.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) /
          colorValues.length;

  return variance;
}

/// Compute highlight clipping percentage (0-1, higher = more washed out)
double _computeHighlightClipping(img.Image image) {
  final width = image.width;
  final height = image.height;
  int clippedPixels = 0;
  int totalPixels = 0;
  const clipThreshold = 250; // Very bright pixels

  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final pixel = image.getPixel(x, y);
      final r = pixel.r.toDouble();
      final g = pixel.g.toDouble();
      final b = pixel.b.toDouble();
      final maxChannel = r > g ? (r > b ? r : b) : (g > b ? g : b);

      if (maxChannel >= clipThreshold) {
        clippedPixels++;
      }
      totalPixels++;
    }
  }

  return totalPixels > 0 ? clippedPixels / totalPixels : 0.0;
}

/// Compute blur score using Laplacian variance (existing method)
double _computeBlurScore(img.Image gray) {
  final width = gray.width;
  final height = gray.height;
  final laplacian = <double>[];

  for (int y = 1; y < height - 1; y++) {
    for (int x = 1; x < width - 1; x++) {
      final center = gray.getPixel(x, y).r.toDouble();
      final top = gray.getPixel(x, y - 1).r.toDouble();
      final bottom = gray.getPixel(x, y + 1).r.toDouble();
      final left = gray.getPixel(x - 1, y).r.toDouble();
      final right = gray.getPixel(x + 1, y).r.toDouble();
      final lapValue = (4 * center - (top + bottom + left + right)).abs();
      laplacian.add(lapValue);
    }
  }

  if (laplacian.isEmpty) return 0.0;

  final mean = laplacian.reduce((a, b) => a + b) / laplacian.length;
  final variance =
      laplacian.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) /
          laplacian.length;

  return variance;
}
