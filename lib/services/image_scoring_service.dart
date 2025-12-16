import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../models/review_item.dart';

/// Service for computing quality scores for images in a cluster
/// 
/// Scoring factors (all normalized to 0-100 scale):
/// 1. Blur score (Laplacian variance) - higher = sharper
/// 2. Resolution/quality - based on pixel count
/// 3. Similarity distance - distance from the best photo (lower = better)
/// 4. Timestamp proximity - how close to the cluster center (optional)
/// 
/// The final score is a weighted combination of these factors.
class ImageScoringService {
  /// Weights for different scoring factors
  /// Adjust these to change the importance of each factor
  static const double blurWeight = 0.40; // 40% - most important
  static const double resolutionWeight = 0.25; // 25%
  static const double similarityWeight = 0.20; // 20%
  static const double timestampWeight = 0.15; // 15%

  /// Compute scores for all review items in a cluster
  /// Returns a map of item ID to score
  Future<Map<String, double>> computeScores(
    List<ReviewItem> items,
  ) async {
    if (items.isEmpty) return {};

    debugPrint('Computing scores for ${items.length} images...');

    // Step 1: Compute individual metrics for each image
    final metrics = <String, _ImageMetrics>{};
    
    for (final item in items) {
      try {
        final file = await item.asset.file;
        if (file == null || !file.existsSync()) {
          metrics[item.id] = _ImageMetrics.zero();
          continue;
        }

        final bytes = await file.readAsBytes();
        final image = img.decodeImage(bytes);
        
        if (image == null) {
          metrics[item.id] = _ImageMetrics.zero();
          continue;
        }

        // Compute blur score (Laplacian variance)
        final blurScore = _computeBlurScore(image);
        
        // Compute resolution score
        final resolutionScore = _computeResolutionScore(
          image.width,
          image.height,
        );

        metrics[item.id] = _ImageMetrics(
          blurScore: blurScore,
          resolutionScore: resolutionScore,
          timestamp: item.asset.createDateTime,
        );
      } catch (e) {
        debugPrint('Error computing metrics for ${item.id}: $e');
        metrics[item.id] = _ImageMetrics.zero();
      }
    }

    // Step 2: Normalize blur scores (0-100)
    final blurScores = metrics.values.map((m) => m.blurScore).toList();
    final normalizedBlur = _normalizeScores(blurScores, higherIsBetter: true);

    // Step 3: Normalize resolution scores (0-100)
    final resolutionScores = metrics.values.map((m) => m.resolutionScore).toList();
    final normalizedResolution = _normalizeScores(resolutionScores, higherIsBetter: true);

    // Step 4: Compute similarity distances (if we have multiple images)
    final normalizedSimilarity = <String, double>{};
    if (items.length > 1) {
      // For now, we'll use a simple heuristic: prefer images with better blur/resolution
      // In a full implementation, you could compute perceptual hashes and compare them
      final bestImageId = _findBestImageByMetrics(metrics, normalizedBlur, normalizedResolution);
      
      for (int i = 0; i < items.length; i++) {
        final item = items[i];
        // Distance from best: if this is the best, distance = 0 (score = 100)
        // Otherwise, use combined blur+resolution as similarity proxy
        if (item.id == bestImageId) {
          normalizedSimilarity[item.id] = 100.0;
        } else {
          final combinedScore = (normalizedBlur[i] + normalizedResolution[i]) / 2;
          normalizedSimilarity[item.id] = combinedScore;
        }
      }
    } else {
      // Single image gets max similarity score
      normalizedSimilarity[items.first.id] = 100.0;
    }

    // Step 5: Compute timestamp proximity scores
    final normalizedTimestamp = _computeTimestampScores(items, metrics);

    // Step 6: Combine all factors with weights
    final finalScores = <String, double>{};
    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      final blur = normalizedBlur[i];
      final resolution = normalizedResolution[i];
      final similarity = normalizedSimilarity[item.id] ?? 50.0;
      final timestamp = normalizedTimestamp[item.id] ?? 50.0;

      final score = (blur * blurWeight) +
          (resolution * resolutionWeight) +
          (similarity * similarityWeight) +
          (timestamp * timestampWeight);

      finalScores[item.id] = score.clamp(0.0, 100.0);
    }

    debugPrint('Score computation complete. Best image: ${_findBestImage(finalScores)}');
    return finalScores;
  }

  /// Compute blur score using Laplacian variance
  /// Higher values = sharper image
  double _computeBlurScore(img.Image image) {
    try {
      final gray = img.grayscale(image);
      final width = gray.width;
      final height = gray.height;
      final laplacian = <double>[];

      // Sample every 4th pixel for performance
      const step = 4;
      for (int y = step; y < height - step; y += step) {
        for (int x = step; x < width - step; x += step) {
          final centerPixel = gray.getPixel(x, y);
          final topPixel = gray.getPixel(x, y - step);
          final bottomPixel = gray.getPixel(x, y + step);
          final leftPixel = gray.getPixel(x - step, y);
          final rightPixel = gray.getPixel(x + step, y);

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
      debugPrint('Error computing blur score: $e');
      return 0.0;
    }
  }

  /// Compute resolution score based on pixel count
  /// Higher resolution = higher score
  double _computeResolutionScore(int width, int height) {
    final pixelCount = width * height;
    // Normalize: 12MP (4000x3000) = 100, scale down from there
    const maxPixels = 12_000_000; // 12MP
    final score = (pixelCount / maxPixels * 100).clamp(0.0, 100.0);
    return score;
  }

  /// Normalize scores to 0-100 range
  List<double> _normalizeScores(
    List<double> scores, {
    required bool higherIsBetter,
  }) {
    if (scores.isEmpty) return [];
    if (scores.length == 1) return [100.0];

    final min = scores.reduce((a, b) => a < b ? a : b);
    final max = scores.reduce((a, b) => a > b ? a : b);
    final range = max - min;

    if (range == 0) {
      // All scores are the same
      return List.filled(scores.length, 100.0);
    }

    return scores.map((score) {
      final normalized = ((score - min) / range * 100).clamp(0.0, 100.0);
      return higherIsBetter ? normalized : 100.0 - normalized;
    }).toList();
  }

  /// Find the best image based on metrics
  String _findBestImageByMetrics(
    Map<String, _ImageMetrics> metrics,
    List<double> normalizedBlur,
    List<double> normalizedResolution,
  ) {
    double bestScore = -1;
    String bestId = '';

    int index = 0;
    for (final entry in metrics.entries) {
      final combined = normalizedBlur[index] + normalizedResolution[index];
      if (combined > bestScore) {
        bestScore = combined;
        bestId = entry.key;
      }
      index++;
    }

    return bestId;
  }

  /// Find the image with the highest final score
  String _findBestImage(Map<String, double> scores) {
    if (scores.isEmpty) return '';
    return scores.entries.reduce((a, b) => a.value > b.value ? a : b).key;
  }

  /// Compute timestamp proximity scores
  /// Images closer to the cluster center get higher scores
  Map<String, double> _computeTimestampScores(
    List<ReviewItem> items,
    Map<String, _ImageMetrics> metrics,
  ) {
    if (items.length <= 1) {
      return {for (final item in items) item.id: 100.0};
    }

    // Find cluster center (median timestamp)
    final timestamps = items
        .map((item) => metrics[item.id]?.timestamp ?? item.asset.createDateTime)
        .whereType<DateTime>()
        .map((ts) => ts.millisecondsSinceEpoch)
        .toList()
      ..sort();

    if (timestamps.isEmpty) {
      return {for (final item in items) item.id: 50.0};
    }

    final center = timestamps[timestamps.length ~/ 2];
    final maxDistance = timestamps.last - timestamps.first;
    
    if (maxDistance == 0) {
      return {for (final item in items) item.id: 100.0};
    }

    final scores = <String, double>{};
    for (final item in items) {
      final timestamp = metrics[item.id]?.timestamp ?? item.asset.createDateTime;

      final distance = (timestamp.millisecondsSinceEpoch - center).abs();
      final normalized = (1.0 - (distance / maxDistance)).clamp(0.0, 1.0);
      scores[item.id] = normalized * 100.0;
    }

    return scores;
  }
}

/// Internal metrics for an image
class _ImageMetrics {
  final double blurScore;
  final double resolutionScore;
  final DateTime? timestamp;

  _ImageMetrics({
    required this.blurScore,
    required this.resolutionScore,
    this.timestamp,
  });

  factory _ImageMetrics.zero() {
    return _ImageMetrics(
      blurScore: 0.0,
      resolutionScore: 0.0,
      timestamp: null,
    );
  }
}

