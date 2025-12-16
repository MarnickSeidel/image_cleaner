import 'package:photo_manager/photo_manager.dart';

/// Decision for a review item
enum ReviewDecision {
  keep,
  delete,
}

/// Model representing an image item in comparison mode
class ReviewItem {
  final String id;
  final AssetEntity asset;
  ReviewDecision decision;
  double score; // computed at runtime
  String? thumbnailPath; // cached thumbnail path

  ReviewItem({
    required this.id,
    required this.asset,
    required this.decision,
    required this.score,
    this.thumbnailPath,
  });

  /// Create a copy with updated decision
  ReviewItem copyWith({
    ReviewDecision? decision,
    double? score,
    String? thumbnailPath,
  }) {
    return ReviewItem(
      id: id,
      asset: asset,
      decision: decision ?? this.decision,
      score: score ?? this.score,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
    );
  }
}

