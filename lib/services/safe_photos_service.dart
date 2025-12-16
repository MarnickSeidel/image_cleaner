import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/safe_photo.dart';

/// Service for managing safe photos using Hive
/// Provides fast, persistent storage for photos marked as safe
class SafePhotosService {
  SafePhotosService._internal();
  static final SafePhotosService _instance = SafePhotosService._internal();
  factory SafePhotosService() => _instance;

  static const String _boxName = 'safePhotos';
  Box? _box;
  Set<String>? _cachedSafeIds;

  /// Initialize the Hive box for safe photos
  Future<void> init() async {
    if (_box != null) {
      // Already initialized, just ensure cache is loaded
      if (_cachedSafeIds == null) {
        _loadCache();
      }
      return;
    }

    try {
      _box = await Hive.openBox(_boxName);
      _loadCache();
    } catch (e) {
      debugPrint('Error initializing SafePhotosService: $e');
      // Try to delete corrupted box and recreate
      try {
        await Hive.deleteBoxFromDisk(_boxName);
        _box = await Hive.openBox(_boxName);
        _loadCache();
      } catch (e2) {
        debugPrint('Error recreating SafePhotosService box: $e2');
        // Don't rethrow - allow app to continue with empty cache
        // Initialize empty cache so app doesn't crash
        _cachedSafeIds = <String>{};
      }
    }
  }

  /// Force reload cache from Hive box (public method for refreshing)
  void refreshCache() {
    _loadCache();
  }
  
  /// Load safe photo IDs into memory cache for fast lookups
  void _loadCache() {
    if (_box == null) return;
    _cachedSafeIds = <String>{};
    for (final key in _box!.keys) {
      final value = _box!.get(key);
      if (value is Map) {
        final photo = SafePhoto.fromMap(Map<String, dynamic>.from(value));
        _cachedSafeIds!.add(photo.photoId);
      } else if (value is String) {
        // Legacy format: just photo ID stored as string
        _cachedSafeIds!.add(value);
      }
    }
    debugPrint('Loaded ${_cachedSafeIds!.length} safe photos into cache');
  }

  /// Check if a photo is marked as safe (fast lookup using cache)
  /// Automatically initializes if not already initialized
  bool isPhotoSafe(String photoId) {
    if (_cachedSafeIds == null && _box == null) {
      // Service not initialized yet, return false for now
      // The caller should ensure init() is called first
      return false;
    }
    if (_cachedSafeIds == null && _box != null) {
      _loadCache();
    }
    return _cachedSafeIds?.contains(photoId) ?? false;
  }

  /// Check if multiple photos are safe (batch operation for performance)
  Set<String> getSafePhotoIds(Set<String> photoIds) {
    if (_cachedSafeIds == null && _box != null) {
      _loadCache();
    }
    if (_cachedSafeIds == null) return {};
    return photoIds.intersection(_cachedSafeIds!);
  }

  /// Mark a photo as safe
  Future<void> markPhotoAsSafe({
    required String photoId,
    String? groupId,
    String? photoPath,
  }) async {
    if (_box == null) {
      await init();
    }

    // Check if already marked as safe
    if (isPhotoSafe(photoId)) {
      return;
    }

    final safePhoto = SafePhoto(
      photoId: photoId,
      dateMarkedSafe: DateTime.now(),
      groupId: groupId,
      photoPath: photoPath,
    );

    await _box!.put(photoId, safePhoto.toMap());
    // Ensure cache is initialized before adding
    if (_cachedSafeIds == null) {
      _loadCache();
    }
    _cachedSafeIds?.add(photoId);

    debugPrint('Marked photo $photoId as safe (cache now has ${_cachedSafeIds?.length ?? 0} photos)');
  }

  /// Mark multiple photos as safe (batch operation for performance)
  Future<void> markPhotosAsSafe({
    required List<String> photoIds,
    String? groupId,
  }) async {
    if (_box == null) {
      await init();
    }

    final now = DateTime.now();
    final photosToAdd = <String, Map<String, dynamic>>{};

    for (final photoId in photoIds) {
      if (!isPhotoSafe(photoId)) {
        final safePhoto = SafePhoto(
          photoId: photoId,
          dateMarkedSafe: now,
          groupId: groupId,
        );
        photosToAdd[photoId] = safePhoto.toMap();
        _cachedSafeIds?.add(photoId);
      }
    }

    if (photosToAdd.isNotEmpty) {
      await _box!.putAll(photosToAdd);
      // Ensure cache is initialized before adding
      if (_cachedSafeIds == null) {
        _loadCache();
      }
      debugPrint('Marked ${photosToAdd.length} photos as safe (cache now has ${_cachedSafeIds?.length ?? 0} photos)');
    }
  }

  /// Remove a photo from the safe list
  Future<void> removePhotoFromSafe(String photoId) async {
    if (_box == null) {
      await init();
    }

    if (!isPhotoSafe(photoId)) {
      return;
    }

    await _box!.delete(photoId);
    _cachedSafeIds?.remove(photoId);

    debugPrint('Removed photo $photoId from safe list');
  }

  /// Remove multiple photos from safe list (batch operation)
  Future<void> removePhotosFromSafe(List<String> photoIds) async {
    if (_box == null) {
      await init();
    }

    final idsToRemove = photoIds.where((id) => isPhotoSafe(id)).toList();

    if (idsToRemove.isEmpty) return;

    for (final id in idsToRemove) {
      await _box!.delete(id);
      _cachedSafeIds?.remove(id);
    }

    debugPrint('Removed ${idsToRemove.length} photos from safe list');
  }

  /// Get all safe photo IDs
  /// Automatically loads cache if box is initialized but cache is not
  Set<String> getAllSafePhotoIds() {
    if (_cachedSafeIds == null && _box != null) {
      _loadCache();
    }
    return _cachedSafeIds ?? {};
  }

  /// Get count of safe photos
  int getSafePhotoCount() {
    return _cachedSafeIds?.length ?? 0;
  }

  /// Clear all safe photos (use with caution)
  Future<void> clearAllSafePhotos() async {
    if (_box == null) {
      await init();
    }

    await _box!.clear();
    _cachedSafeIds?.clear();

    debugPrint('Cleared all safe photos');
  }

  /// Get all safe photos (for UI display)
  List<SafePhoto> getAllSafePhotos() {
    if (_box == null) return [];
    final photos = <SafePhoto>[];
    for (final value in _box!.values) {
      if (value is Map) {
        photos.add(SafePhoto.fromMap(Map<String, dynamic>.from(value)));
      }
    }
    return photos;
  }

  /// Filter out safe photos from a list of photo IDs
  List<String> filterSafePhotos(List<String> photoIds) {
    if (_cachedSafeIds == null || _cachedSafeIds!.isEmpty) {
      return photoIds;
    }
    return photoIds.where((id) => !_cachedSafeIds!.contains(id)).toList();
  }

  /// Filter out safe photos from a list of AssetEntity objects
  /// This is a helper that works with photo_manager AssetEntity
  List<T> filterSafePhotosFromEntities<T extends dynamic>(List<T> entities, String Function(T) getId) {
    if (_cachedSafeIds == null || _cachedSafeIds!.isEmpty) {
      return entities;
    }
    return entities.where((entity) => !isPhotoSafe(getId(entity))).toList();
  }
}

