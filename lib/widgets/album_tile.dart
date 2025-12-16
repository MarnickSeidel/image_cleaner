import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../services/pending_deletions_service.dart';
import '../services/safe_photos_service.dart';
import '../utils/color_extensions.dart';

class AlbumTile extends StatefulWidget {
  final AssetPathEntity album;
  final Color color;
  final VoidCallback onTap;
  final AssetType?
      countType; // Optional: count only this type (e.g., AssetType.video)

  const AlbumTile({
    super.key,
    required this.album,
    required this.color,
    required this.onTap,
    this.countType,
  });

  @override
  State<AlbumTile> createState() => _AlbumTileState();
}

class _AlbumTileState extends State<AlbumTile> {
  late Future<int> _countFuture;
  Future<_PreviewData?>? _previewFuture;
  
  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  final SafePhotosService _safePhotosService = SafePhotosService();

  @override
  void initState() {
    super.initState();
    _countFuture = _loadCount();
    _reloadPreview();
  }
  
  void _reloadPreview() {
    setState(() {
      _previewFuture = _loadPreview();
    });
  }

  @override
  void didUpdateWidget(AlbumTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reload count if countType changed
    if (oldWidget.countType != widget.countType) {
      _countFuture = _loadCount();
    }
    // Reload preview if album changed (in case safe/trash status changed)
    if (oldWidget.album.id != widget.album.id) {
      _previewFuture = _loadPreview();
    }
  }

  Future<int> _loadCount() async {
    try {
      // Load safe photos and trashed photos IDs
      final safeIdsSet = _safePhotosService.getAllSafePhotoIds();
      final trashIds = await _deletionsService.loadPendingDeletions();
      final trashIdsSet = trashIds.toSet();
      
      final totalCount = await widget.album.assetCountAsync;
      
      // If total count is 0, return 0 immediately
      if (totalCount == 0) return 0;
      
      // Get all assets in batches and count only valid ones
      int count = 0;
      int start = 0;
      const int batchSize = 200;
      
      while (start < totalCount) {
        final end = (start + batchSize).clamp(0, totalCount);
        final assets =
            await widget.album.getAssetListRange(start: start, end: end);
        
        if (assets.isEmpty) break;
        
        // Filter out safe and trashed photos, and match type if specified
        final validAssets = assets.where((asset) {
          // Exclude safe photos
          if (safeIdsSet.contains(asset.id)) return false;
          // Exclude trashed photos
          if (trashIdsSet.contains(asset.id)) return false;
          // Match type if specified
          if (widget.countType != null && asset.type != widget.countType) return false;
          return true;
        });
        
        count += validAssets.length;
        
        // Move to next batch
        start = end;
        
        // Safety check: if we've processed all assets, break
        if (start >= totalCount || assets.length < (end - start)) break;
      }
      
      debugPrint('Counted ${count} valid items in album ${widget.album.name} (total: $totalCount, safe: ${safeIdsSet.length}, trashed: ${trashIdsSet.length})');
      return count;
    } catch (e) {
      debugPrint(
          'Error counting items in ${widget.album.name}: $e');
      // Fallback to total count on error
      try {
        return await widget.album.assetCountAsync;
      } catch (e2) {
        debugPrint('Error getting total count: $e2');
        return 0;
      }
    }
  }

  Future<_PreviewData?> _loadPreview() async {
    try {
      // Ensure services are initialized
      await _safePhotosService.init();
      
      // Force reload cache to ensure we have the latest safe photos
      _safePhotosService.refreshCache();
      
      // Get safe and trashed photo IDs
      final safeIdsSet = _safePhotosService.getAllSafePhotoIds();
      final trashIds = await _deletionsService.loadPendingDeletions();
      final trashIdsSet = trashIds.toSet();
      
      // Get a batch of assets from the album
      const int batchSize = 100;
      final assets = await widget.album.getAssetListRange(start: 0, end: batchSize);
      
      if (assets.isEmpty) return null;
      
      // Filter out safe and trashed photos - simple and direct
      final validAssets = assets.where((asset) {
        return !safeIdsSet.contains(asset.id) && !trashIdsSet.contains(asset.id);
      }).toList();
      
      if (validAssets.isEmpty) {
        debugPrint('No valid preview for ${widget.album.name} - all ${assets.length} assets are safe or trashed');
        return null;
      }
      
      // Use the first valid asset
      final asset = validAssets.first;
      debugPrint('Using preview asset ${asset.id} for ${widget.album.name} (filtered ${assets.length} -> ${validAssets.length})');
      
      Uint8List? thumbnailData;
      if (asset.type == AssetType.video) {
        thumbnailData = await asset.thumbnailDataWithSize(
          const ThumbnailSize(300, 300),
          quality: 100,
        );
      } else {
        thumbnailData = await asset.thumbnailDataWithSize(const ThumbnailSize(300, 300));
      }
      
      return _PreviewData(
          thumbnailData: thumbnailData, isVideo: asset.type == AssetType.video);
    } catch (e, stackTrace) {
      debugPrint('Error loading preview for ${widget.album.name}: $e');
      debugPrint('Stack trace: $stackTrace');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: widget.onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: Colors.white,
          border: Border.all(color: widget.color.withAlphaFraction(0.2)),
          boxShadow: [
            BoxShadow(
              color: widget.color.withAlphaFraction(0.15),
              blurRadius: 18,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Row(
          children: [
            FutureBuilder<_PreviewData?>(
              future: _previewFuture,
              key: ValueKey('preview_${widget.album.id}'), // Force rebuild when album changes
              builder: (context, snapshot) {
                // Show loading or error state
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: widget.color.withAlphaFraction(0.2),
                    ),
                    child: const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }

                if (!snapshot.hasData || snapshot.data?.thumbnailData == null) {
                  return Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: widget.color.withAlphaFraction(0.2),
                    ),
                    child: const Icon(Icons.photo_library_outlined),
                  );
                }

                final previewData = snapshot.data!;
                return Container(
                  width: 70,
                  height: 70,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(
                          previewData.thumbnailData!,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: widget.color.withAlphaFraction(0.2),
                              child: const Icon(Icons.broken_image),
                            );
                          },
                        ),
                        if (previewData.isVideo)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: Container(
                                color: Colors.black.withAlphaFraction(0.3),
                                child: const Center(
                                  child: Icon(
                                    Icons.play_circle_filled,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.album.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FutureBuilder<int>(
                    future: _countFuture,
                    builder: (context, snapshot) {
                      final count = snapshot.data;
                      return Text(
                        count == null ? "Counting..." : "$count items inside",
                        style: TextStyle(color: Colors.grey[600]),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: widget.color.withAlphaFraction(0.15),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      "Tap to clean",
                      style: TextStyle(
                        color: widget.color.darken(),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}

class _PreviewData {
  final Uint8List? thumbnailData;
  final bool isVideo;

  _PreviewData({required this.thumbnailData, required this.isVideo});
}

extension on Color {
  Color darken([double amount = .2]) {
    final hsl = HSLColor.fromColor(this);
    final hslDark = hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0));
    return hslDark.toColor();
  }
}
