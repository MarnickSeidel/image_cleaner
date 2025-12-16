import 'package:photo_manager/photo_manager.dart';

/// Cached metadata for a review item to avoid repeated file system access
class ReviewItemCache {
  final String id;
  final AssetEntity asset;
  final String? filePath;
  final int width;
  final int height;
  final DateTime? timestamp;
  final double score;
  final double blurScore;
  final double resolutionScore;

  ReviewItemCache({
    required this.id,
    required this.asset,
    this.filePath,
    required this.width,
    required this.height,
    this.timestamp,
    required this.score,
    required this.blurScore,
    required this.resolutionScore,
  });

  /// Create cache from asset with basic metadata
  static ReviewItemCache fromAsset(
    AssetEntity asset,
    double score,
    double blurScore,
    double resolutionScore,
  ) {
    return ReviewItemCache(
      id: asset.id,
      asset: asset,
      width: asset.width,
      height: asset.height,
      timestamp: asset.createDateTime,
      score: score,
      blurScore: blurScore,
      resolutionScore: resolutionScore,
    );
  }
}

