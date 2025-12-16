import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:photo_manager/photo_manager.dart';

/// Service for caching thumbnails to avoid repeated loading
class ThumbnailCacheService {
  static const String _boxName = 'thumbnailCache';
  Box<Uint8List>? _box;
  final Map<String, Uint8List> _memoryCache = {};
  static const int _maxMemoryCacheSize = 500; // Max thumbnails in memory

  /// Initialize the cache
  Future<void> init() async {
    if (_box != null) return;

    try {
      _box = await Hive.openBox<Uint8List>(_boxName);
    } catch (e) {
      debugPrint('Error initializing thumbnail cache: $e');
      try {
        await Hive.deleteBoxFromDisk(_boxName);
        _box = await Hive.openBox<Uint8List>(_boxName);
      } catch (e2) {
        debugPrint('Error recreating thumbnail cache box: $e2');
      }
    }
  }

  /// Get cached thumbnail
  Future<Uint8List?> getThumbnail(String assetId, {int size = 200}) async {
    if (_box == null) await init();
    
    final cacheKey = '${assetId}_$size';
    
    // Check memory cache first
    if (_memoryCache.containsKey(cacheKey)) {
      return _memoryCache[cacheKey];
    }

    // Check disk cache
    if (_box != null) {
      final cached = _box!.get(cacheKey);
      if (cached != null) {
        // Add to memory cache (with size limit)
        _addToMemoryCache(cacheKey, cached);
        return cached;
      }
    }

    return null;
  }

  /// Cache a thumbnail
  Future<void> cacheThumbnail(
    String assetId,
    Uint8List thumbnailBytes, {
    int size = 200,
  }) async {
    if (_box == null) await init();
    if (_box == null) return;

    final cacheKey = '${assetId}_$size';
    
    // Save to disk
    try {
      await _box!.put(cacheKey, thumbnailBytes);
      // Add to memory cache
      _addToMemoryCache(cacheKey, thumbnailBytes);
    } catch (e) {
      debugPrint('Error caching thumbnail for $assetId: $e');
    }
  }

  /// Get or load thumbnail (with caching)
  Future<Uint8List?> getOrLoadThumbnail(
    AssetEntity asset, {
    int size = 200,
  }) async {
    final assetId = asset.id.toString();
    
    // Check cache first
    final cached = await getThumbnail(assetId, size: size);
    if (cached != null) {
      return cached;
    }

    // Load and cache
    try {
      final thumbnail = await asset.thumbnailDataWithSize(
        ThumbnailSize(size, size),
        quality: 100,
      );
      
      if (thumbnail != null) {
        await cacheThumbnail(assetId, thumbnail, size: size);
      }
      
      return thumbnail;
    } catch (e) {
      debugPrint('Error loading thumbnail for $assetId: $e');
      return null;
    }
  }

  /// Add to memory cache with size limit
  void _addToMemoryCache(String key, Uint8List value) {
    // If cache is full, remove oldest entries (simple FIFO)
    if (_memoryCache.length >= _maxMemoryCacheSize) {
      final firstKey = _memoryCache.keys.first;
      _memoryCache.remove(firstKey);
    }
    _memoryCache[key] = value;
  }

  /// Clear all cached thumbnails
  Future<void> clearCache() async {
    if (_box == null) await init();
    await _box?.clear();
    _memoryCache.clear();
    debugPrint('Cleared all thumbnail cache');
  }

  /// Clear cache for specific assets
  Future<void> clearCacheForAssets(List<String> assetIds) async {
    if (_box == null) await init();
    if (_box == null) return;

    for (final assetId in assetIds) {
      // Clear all sizes for this asset
      for (final size in [100, 200, 300, 400]) {
        final key = '${assetId}_$size';
        await _box!.delete(key);
        _memoryCache.remove(key);
      }
    }
  }
}

