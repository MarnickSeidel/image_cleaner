import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/photo_metadata_cache.dart';

/// Service for caching photo metadata to avoid recomputation
class PhotoMetadataCacheService {
  static const String _boxName = 'photoMetadataCache';
  Box? _box;
  final Map<String, PhotoMetadataCache> _memoryCache = {};

  /// Initialize the cache
  Future<void> init() async {
    if (_box != null) return;

    try {
      _box = await Hive.openBox(_boxName);
      _loadMemoryCache();
    } catch (e) {
      debugPrint('Error initializing photo metadata cache: $e');
      try {
        await Hive.deleteBoxFromDisk(_boxName);
        _box = await Hive.openBox(_boxName);
        _loadMemoryCache();
      } catch (e2) {
        debugPrint('Error recreating cache box: $e2');
      }
    }
  }

  void _loadMemoryCache() {
    if (_box == null) return;
    _memoryCache.clear();
    for (final key in _box!.keys) {
      final value = _box!.get(key);
      if (value is Map) {
        try {
          final cache = PhotoMetadataCache.fromMap(
            Map<String, dynamic>.from(value),
          );
          _memoryCache[cache.assetId] = cache;
        } catch (e) {
          debugPrint('Error loading cache for $key: $e');
        }
      }
    }
    debugPrint('Loaded ${_memoryCache.length} cached photo metadata entries');
  }

  /// Get cached metadata for an asset
  PhotoMetadataCache? getCache(String assetId) {
    return _memoryCache[assetId] ?? _memoryCache[assetId.toString()];
  }

  /// Check if asset needs recomputation
  Future<bool> needsComputation(
    AssetEntity asset,
  ) async {
    final cache = _memoryCache[asset.id.toString()];
    if (cache == null) return true;

    // Check if cache is stale
    if (cache.isStale()) return true;

    // Check if file has changed
    try {
      final file = await asset.file;
      if (file == null || !file.existsSync()) return true;

      final stat = file.statSync();
      final currentSize = stat.size;
      final currentModified = stat.modified.millisecondsSinceEpoch;

      return !cache.isValid(currentSize, currentModified);
    } catch (e) {
      debugPrint('Error checking file for ${asset.id}: $e');
      return true;
    }
  }

  /// Save metadata to cache
  Future<void> saveCache(PhotoMetadataCache cache) async {
    if (_box == null) await init();
    if (_box == null) return;

    try {
      // Save as map for compatibility
      await _box!.put(cache.assetId, cache.toMap());
      _memoryCache[cache.assetId] = cache;
    } catch (e) {
      debugPrint('Error saving cache for ${cache.assetId}: $e');
    }
  }

  /// Batch save multiple caches
  Future<void> saveBatch(List<PhotoMetadataCache> caches) async {
    if (_box == null) await init();
    if (_box == null) return;

    try {
      final Map<String, dynamic> map = {};
      for (final cache in caches) {
        map[cache.assetId] = cache.toMap();
        _memoryCache[cache.assetId] = cache;
      }
      await _box!.putAll(map);
    } catch (e) {
      debugPrint('Error batch saving caches: $e');
    }
  }

  /// Get all cached duplicate hashes
  Map<String, List<String>> getDuplicateHashGroups() {
    final groups = <String, List<String>>{};
    for (final cache in _memoryCache.values) {
      if (cache.duplicateHash != null) {
        groups.putIfAbsent(cache.duplicateHash!, () => []).add(cache.assetId);
      }
    }
    return groups;
  }

  /// Get all cached dHashes for similarity comparison
  Map<String, int> getAllDHashes() {
    final hashes = <String, int>{};
    for (final cache in _memoryCache.values) {
      if (cache.dHash != null) {
        hashes[cache.assetId] = cache.dHash!;
      }
    }
    return hashes;
  }

  /// Clear cache for specific assets
  Future<void> clearCache(List<String> assetIds) async {
    if (_box == null) return;

    for (final id in assetIds) {
      await _box!.delete(id);
      _memoryCache.remove(id);
    }
  }

  /// Clear all cache
  Future<void> clearAll() async {
    if (_box == null) return;
    await _box!.clear();
    _memoryCache.clear();
  }

  /// Get cache statistics
  Map<String, dynamic> getStats() {
    final total = _memoryCache.length;
    final withHash = _memoryCache.values.where((c) => c.duplicateHash != null).length;
    final withDHash = _memoryCache.values.where((c) => c.dHash != null).length;
    final withBlur = _memoryCache.values.where((c) => c.blurScore != null).length;
    final withBad = _memoryCache.values.where((c) => c.badScore != null).length;

    return {
      'total': total,
      'withDuplicateHash': withHash,
      'withDHash': withDHash,
      'withBlurScore': withBlur,
      'withBadScore': withBad,
    };
  }
}

