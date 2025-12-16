import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

/// Service for detecting if a photo was taken with the device camera
/// 
/// Detection methods (in order of reliability):
/// 1. EXIF metadata: Check for Camera Model or DateTimeOriginal
/// 2. File path: Check if in DCIM/Camera directory
/// 3. Exclude known non-camera paths (Screenshots, Downloads, etc.)
class CameraPhotoDetector {
  /// Check if an asset is a camera photo
  /// Returns true if the photo was taken with the device camera
  Future<bool> isCameraPhoto(AssetEntity asset) async {
    try {
      // Quick check: Exclude videos
      if (asset.type != AssetType.image) {
        return false;
      }

      // Method 1: Check file path first (fastest and most reliable)
      final file = await asset.file;
      if (file != null) {
        final path = file.path.toLowerCase();
        
        // Exclude known non-camera paths (highest priority)
        if (_isNonCameraPath(path)) {
          return false;
        }

        // Check if in camera directory (strong indicator)
        if (_isCameraPath(path)) {
          return true;
        }
      }

      // Method 2: Check EXIF metadata (slower, use as fallback)
      // Only check if path didn't give us a definitive answer
      if (file != null && file.existsSync()) {
        final isCamera = await _checkExifMetadata(file);
        if (isCamera != null) {
          return isCamera;
        }
      }

      // Method 3: Fallback - check asset properties
      // If we can't determine from path or EXIF, use heuristics
      return _checkAssetProperties(asset);
    } catch (e) {
      debugPrint('Error detecting camera photo for ${asset.id}: $e');
      // On error, default to false (exclude) to be safe
      return false;
    }
  }

  /// Check if path indicates a non-camera photo
  bool _isNonCameraPath(String path) {
    // Common non-camera paths
    final nonCameraPatterns = [
      'screenshot',
      'screenshots',
      'download',
      'downloads',
      'whatsapp',
      'telegram',
      'messenger',
      'instagram',
      'facebook',
      'pictures/telegram',
      'pictures/whatsapp',
      'pictures/messenger',
      'pictures/instagram',
      'pictures/facebook',
      'pictures/screenshots',
      'pictures/downloads',
      'dcim/screenshots',
      'dcim/.thumbnails',
      'dcim/.thumb',
      'pictures/saved pictures',
      'pictures/saved_pictures',
      'pictures/saved',
      'bluetooth',
      'received',
      'media/whatsapp',
      'media/telegram',
      'media/messenger',
    ];

    for (final pattern in nonCameraPatterns) {
      if (path.contains(pattern)) {
        return true;
      }
    }

    return false;
  }

  /// Check if path indicates a camera photo
  bool _isCameraPath(String path) {
    // Camera photos are typically in DCIM/Camera
    // Also check for numbered media folders used by some camera apps
    final cameraPatterns = [
      'dcim/camera',
      'dcim/camera/',
      '/camera/',
      '/camera',
      // Numbered media folders (100MEDIA, 101MEDIA, etc.)
      'dcim/100media',
      'dcim/101media',
      'dcim/102media',
      'dcim/103media',
      'dcim/104media',
      'dcim/105media',
      // Alternative naming
      'dcim/100media/',
      'dcim/101media/',
      // Some devices use different structures
      'storage/emulated/0/dcim/camera',
      'storage/emulated/0/dcim/camera/',
    ];

    for (final pattern in cameraPatterns) {
      if (path.contains(pattern)) {
        return true;
      }
    }

    return false;
  }

  /// Check EXIF metadata for camera indicators
  /// Returns true if camera photo, false if not, null if uncertain
  /// 
  /// Note: Currently relies on path checking for performance.
  /// EXIF checking can be added here if needed for more accuracy.
  Future<bool?> _checkExifMetadata(File file) async {
    try {
      // For performance, we primarily use path checking
      // EXIF checking is expensive (requires decoding full image)
      // If path checking is inconclusive, we can add EXIF checks here
      
      // Future enhancement: Check for EXIF tags like:
      // - Camera Model (0x0110)
      // - DateTimeOriginal (0x9003)
      // - Make (0x010F)
      
      return null; // Let path checking be the primary method
    } catch (e) {
      debugPrint('Error checking EXIF metadata: $e');
      return null;
    }
  }

  /// Check asset properties as fallback
  /// Camera photos often have certain characteristics
  bool _checkAssetProperties(AssetEntity asset) {
    // Screenshots are often square or have specific dimensions
    // Camera photos are typically wider or taller
    final width = asset.width;
    final height = asset.height;
    
    if (width == 0 || height == 0) {
      return false;
    }

    final aspectRatio = width > height ? width / height : height / width;
    
    // Screenshots are often close to 1:1 (square)
    // Camera photos are rarely exactly square
    if (aspectRatio < 1.1) {
      // Very square - might be a screenshot
      return false;
    }

    // If we can't determine, default to false (exclude) to be safe
    // This prevents false positives
    return false;
  }

  /// Batch check multiple assets (optimized for performance)
  /// Returns a map of asset ID to isCameraPhoto boolean
  Future<Map<String, bool>> batchCheckCameraPhotos(
    List<AssetEntity> assets,
  ) async {
    final results = <String, bool>{};
    
    // Process in parallel batches for performance
    const batchSize = 20;
    for (int i = 0; i < assets.length; i += batchSize) {
      final batch = assets.skip(i).take(batchSize).toList();
      
      final batchResults = await Future.wait(
        batch.map((asset) async {
          final isCamera = await isCameraPhoto(asset);
          return MapEntry(asset.id, isCamera);
        }),
      );

      results.addAll(Map.fromEntries(batchResults));
    }

    return results;
  }
}

