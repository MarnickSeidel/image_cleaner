import 'package:photo_manager/photo_manager.dart';

/// Represents a group of photos taken within a short time window
class TimeProximityGroup {
  final String groupId;
  final List<AssetEntity> photos;
  final DateTime startTimestamp;
  final DateTime endTimestamp;

  TimeProximityGroup({
    required this.groupId,
    required this.photos,
    required this.startTimestamp,
    required this.endTimestamp,
  });

  /// Get the time span of the group in seconds
  Duration get timeSpan => endTimestamp.difference(startTimestamp);

  /// Get the number of photos in the group
  int get count => photos.length;

  /// Check if the group is valid (has at least 2 photos)
  bool get isValid => photos.length >= 2;
}

