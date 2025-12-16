import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

import 'pending_deletions_service.dart';
import 'safe_photos_service.dart';
import 'camera_photo_detector.dart';
import '../models/time_proximity_group.dart';

/// Service for finding photos taken close together in time
class TimeProximityService {
  static const int timeWindowSeconds = 30; // Default: 30 seconds

  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  final SafePhotosService _safePhotosService = SafePhotosService();
  final CameraPhotoDetector _cameraDetector = CameraPhotoDetector();

  /// Find groups of photos taken within the time window
  Future<List<TimeProximityGroup>> findTimeProximityGroups({
    required AssetPathEntity allAssetsAlbum,
    int? maxAssetsToScan,
    void Function({
      required int imagesProcessed,
      required int groupsFound,
    })? onProgress,
  }) async {
    debugPrint('Starting time proximity scan with ${timeWindowSeconds}s window');

    // Load trash and safe photo IDs to filter them out
    final trashIds = await _deletionsService.loadPendingDeletions();
    final trashIdsSet = trashIds.toSet();
    final safeIdsSet = _safePhotosService.getAllSafePhotoIds();

    debugPrint(
        'Filtering out ${trashIds.length} photos in trash and ${safeIdsSet.length} safe photos');

    // Get all assets
    final totalAssets = await allAssetsAlbum.assetCountAsync;
    final limit = maxAssetsToScan ?? totalAssets;
    final assetsToScan = math.min(limit, totalAssets);

    debugPrint('Scanning $assetsToScan assets for time proximity groups');

    // Load assets in batches
    final allAssets = <AssetEntity>[];
    int start = 0;
    const batchSize = 200;

    while (start < assetsToScan) {
      final batch = await allAssetsAlbum.getAssetListRange(
        start: start,
        end: math.min(start + batchSize, assetsToScan),
      );

      // Filter out trash, safe photos, and non-images
      final filtered = batch.where((asset) {
        // Only process images
        if (asset.type != AssetType.image) {
          return false;
        }
        final assetId = asset.id.toString();
        return !trashIdsSet.contains(assetId) && !safeIdsSet.contains(assetId);
      }).toList();

      allAssets.addAll(filtered);
      start += batchSize;

      if (onProgress != null) {
        onProgress(
          imagesProcessed: allAssets.length,
          groupsFound: 0,
        );
      }
    }

    debugPrint('Loaded ${allAssets.length} eligible assets (after initial filtering)');

    // Filter to only camera photos
    debugPrint('Filtering to camera photos only...');
    final cameraPhotoResults = await _cameraDetector.batchCheckCameraPhotos(allAssets);
    final cameraPhotos = allAssets
        .where((asset) => cameraPhotoResults[asset.id] == true)
        .toList();

    debugPrint(
        'Found ${cameraPhotos.length} camera photos out of ${allAssets.length} total images');

    // Get timestamps for camera photos only
    final assetsWithTimestamps = <_AssetWithTimestamp>[];
    int processed = 0;

    for (final asset in cameraPhotos) {
      try {
        final timestamp = await _getPhotoTimestamp(asset);
        if (timestamp != null) {
          assetsWithTimestamps.add(_AssetWithTimestamp(
            asset: asset,
            timestamp: timestamp,
          ));
        }
        processed++;

        if (processed % 50 == 0 && onProgress != null) {
          onProgress(
            imagesProcessed: processed,
            groupsFound: 0,
          );
        }
      } catch (e) {
        debugPrint('Error getting timestamp for asset ${asset.id}: $e');
      }
    }

    debugPrint('Got timestamps for ${assetsWithTimestamps.length} assets');

    // Sort by timestamp
    assetsWithTimestamps.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    // Group photos within time window
    final groups = <TimeProximityGroup>[];
    int groupIdCounter = 0;

    if (assetsWithTimestamps.isEmpty) {
      return groups;
    }

    List<_AssetWithTimestamp> currentGroup = [assetsWithTimestamps.first];
    DateTime groupStart = assetsWithTimestamps.first.timestamp;

    for (int i = 1; i < assetsWithTimestamps.length; i++) {
      final current = assetsWithTimestamps[i];
      final previous = assetsWithTimestamps[i - 1];

      final timeDiff = current.timestamp.difference(previous.timestamp);

      if (timeDiff.inSeconds <= timeWindowSeconds) {
        // Add to current group
        currentGroup.add(current);
      } else {
        // Start a new group
        if (currentGroup.length >= 2) {
          // Save previous group
          groups.add(TimeProximityGroup(
            groupId: 'time_proximity_${groupIdCounter++}',
            photos: currentGroup.map((a) => a.asset).toList(),
            startTimestamp: groupStart,
            endTimestamp: currentGroup.last.timestamp,
          ));
        }
        // Start new group
        currentGroup = [current];
        groupStart = current.timestamp;
      }
    }

    // Don't forget the last group
    if (currentGroup.length >= 2) {
      groups.add(TimeProximityGroup(
        groupId: 'time_proximity_${groupIdCounter++}',
        photos: currentGroup.map((a) => a.asset).toList(),
        startTimestamp: groupStart,
        endTimestamp: currentGroup.last.timestamp,
      ));
    }

    debugPrint('Found ${groups.length} time proximity groups');

    if (onProgress != null) {
      onProgress(
        imagesProcessed: assetsWithTimestamps.length,
        groupsFound: groups.length,
      );
    }

    return groups;
  }

  /// Get photo timestamp from AssetEntity.createDateTime
  /// Note: For performance with large libraries (5,000-10,000 photos),
  /// we use createDateTime which is fast and typically accurate.
  /// This is the timestamp from the photo's metadata in the system.
  Future<DateTime?> _getPhotoTimestamp(AssetEntity asset) async {
    try {
      // Use AssetEntity.createDateTime (fast and usually accurate)
      // This is the timestamp from the photo's metadata in the system
      return asset.createDateTime;
    } catch (e) {
      debugPrint('Error getting timestamp for asset ${asset.id}: $e');
      return null;
    }
  }
}

/// Internal helper class to associate assets with their timestamps
class _AssetWithTimestamp {
  final AssetEntity asset;
  final DateTime timestamp;

  _AssetWithTimestamp({
    required this.asset,
    required this.timestamp,
  });
}

