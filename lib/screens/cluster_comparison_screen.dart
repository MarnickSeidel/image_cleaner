import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../controllers/preferences_controller.dart';
import '../services/pending_deletions_service.dart';
import '../services/safe_photos_service.dart';
import '../services/photo_metadata_cache_service.dart';
import '../models/photo_metadata_cache.dart';
import '../utils/color_extensions.dart';

/// Enhanced cluster comparison screen with scoring and batch selection
class ClusterComparisonScreen extends StatefulWidget {
  final List<AssetEntity> photos;
  final String groupTitle; // e.g., "Duplicate Group" or "Similar Photos"
  final String category; // 'duplicate', 'similar', 'blurry', 'bad', 'timeProximity'

  const ClusterComparisonScreen({
    super.key,
    required this.photos,
    required this.groupTitle,
    this.category = 'duplicate',
  });

  @override
  State<ClusterComparisonScreen> createState() => _ClusterComparisonScreenState();
}

class _PhotoScore {
  final AssetEntity photo;
  final double keepScore; // Higher = better to keep
  final double deleteScore; // Higher = better to delete
  final PhotoMetadataCache? cache;
  final bool isSafe;
  final String? reason; // Why this photo is suggested for keep/delete

  _PhotoScore({
    required this.photo,
    required this.keepScore,
    required this.deleteScore,
    this.cache,
    this.isSafe = false,
    this.reason,
  });
}

class _ClusterComparisonScreenState extends State<ClusterComparisonScreen> {
  final Set<String> _selectedForDeletion = {};
  Map<String, Uint8List?> _thumbnails = {};
  Map<String, _PhotoScore> _photoScores = {};
  bool _isLoading = true;
  bool _isDeleting = false;
  bool _isScoring = true;
  
  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  final SafePhotosService _safePhotosService = SafePhotosService();
  final PhotoMetadataCacheService _cacheService = PhotoMetadataCacheService();

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    await _safePhotosService.init();
    await _cacheService.init();
    await _loadThumbnails();
    await _computeScores();
  }

  Future<void> _loadThumbnails() async {
    setState(() => _isLoading = true);

    // Load thumbnails in parallel
    final futures = widget.photos.map((photo) async {
      try {
        final thumbnail = await photo.thumbnailDataWithSize(
          const ThumbnailSize(300, 300),
          quality: 100,
        );
        return MapEntry(photo.id, thumbnail);
      } catch (e) {
        debugPrint('Error loading thumbnail for ${photo.id}: $e');
        return MapEntry<String, Uint8List?>(photo.id, null);
      }
    });

    final results = await Future.wait(futures);
    final thumbnailsMap = Map<String, Uint8List?>.fromEntries(results);

    if (mounted) {
      setState(() {
        _thumbnails = thumbnailsMap;
        _isLoading = false;
      });
    }
  }

  /// Compute scores for each photo to suggest keep/delete
  Future<void> _computeScores() async {
    setState(() => _isScoring = true);

    final safeIds = _safePhotosService.getAllSafePhotoIds();
    final scores = <String, _PhotoScore>{};

    // Load cache for all photos
    final caches = <String, PhotoMetadataCache?>{};
    for (final photo in widget.photos) {
      final assetId = photo.id.toString();
      caches[assetId] = await _cacheService.getCache(assetId);
    }

    for (final photo in widget.photos) {
      final assetId = photo.id.toString();
      final isSafe = safeIds.contains(assetId);
      final cache = caches[assetId];

      // If photo is marked safe, always suggest keep
      if (isSafe) {
        scores[assetId] = _PhotoScore(
          photo: photo,
          keepScore: 100.0,
          deleteScore: 0.0,
          cache: cache,
          isSafe: true,
          reason: 'Marked as safe',
        );
        continue;
      }

      // Compute scores based on available data
      double keepScore = 50.0; // Neutral starting point
      double deleteScore = 0.0;
      String? reason;

      // Factors that increase keep score:
      // 1. Higher resolution (more pixels = better quality)
      if (cache?.width != null && cache?.height != null) {
        final pixels = cache!.width! * cache.height!;
        keepScore += (pixels / 1000000).clamp(0, 20); // Up to +20 for high res
      }

      // 2. Lower blur score (less blurry = better)
      if (cache?.blurScore != null) {
        final blur = cache!.blurScore!;
        if (blur >= 50) {
          keepScore += 15; // Sharp photos get bonus
        } else if (blur < 30) {
          deleteScore += 20; // Very blurry = delete
          reason = 'Blurry (${blur.toStringAsFixed(0)})';
        } else {
          deleteScore += 10; // Somewhat blurry
        }
      }

      // 3. Lower bad score (better quality)
      if (cache?.badScore != null) {
        final bad = cache!.badScore!;
        if (bad <= 30) {
          deleteScore += 25; // Bad photos = delete
          reason = 'Low quality (${bad.toStringAsFixed(0)})';
        } else if (bad > 50) {
          keepScore += 10; // Good quality
        }
      }

      // 4. Larger file size (might indicate better quality, but also storage)
      // For duplicates, prefer smaller files
      if (cache?.fileSize != null && widget.category == 'duplicate') {
        // In duplicates, prefer keeping the largest (usually best quality)
        // But this is a minor factor
        final sizeMB = cache!.fileSize! / (1024 * 1024);
        keepScore += (sizeMB * 2).clamp(0, 10);
      }

      // 5. More recent photos (prefer keeping newer)
      final now = DateTime.now();
      final age = now.difference(photo.createDateTime).inDays;
      if (age < 30) {
        keepScore += 5; // Recent photos get small bonus
      }

      // Normalize scores
      keepScore = keepScore.clamp(0, 100);
      deleteScore = deleteScore.clamp(0, 100);

      scores[assetId] = _PhotoScore(
        photo: photo,
        keepScore: keepScore,
        deleteScore: deleteScore,
        cache: cache,
        isSafe: false,
        reason: reason,
      );
    }

    if (mounted) {
      setState(() {
        _photoScores = scores;
        _isScoring = false;
        // Auto-select suggested deletions
        _selectSuggestedDeletions();
      });
    }
  }

  /// Auto-select photos suggested for deletion (but not safe ones)
  void _selectSuggestedDeletions() {
    final suggested = <String>[];
    
    for (final entry in _photoScores.entries) {
      final score = entry.value;
      // Suggest delete if deleteScore > keepScore and not safe
      if (!score.isSafe && score.deleteScore > score.keepScore) {
        suggested.add(entry.key);
      }
    }

    setState(() {
      _selectedForDeletion.clear();
      _selectedForDeletion.addAll(suggested);
    });
  }

  void _toggleSelection(String photoId) {
    setState(() {
      if (_selectedForDeletion.contains(photoId)) {
        _selectedForDeletion.remove(photoId);
      } else {
        _selectedForDeletion.add(photoId);
      }
    });
  }

  void _selectAllSuggested() {
    setState(() {
      _selectedForDeletion.clear();
      for (final entry in _photoScores.entries) {
        if (!entry.value.isSafe && entry.value.deleteScore > entry.value.keepScore) {
          _selectedForDeletion.add(entry.key);
        }
      }
    });
  }

  void _keepAllSuggested() {
    setState(() {
      _selectedForDeletion.clear();
    });
  }

  void _selectAll() {
    setState(() {
      _selectedForDeletion.clear();
      for (final photo in widget.photos) {
        final score = _photoScores[photo.id];
        // Don't select safe photos
        if (score == null || !score.isSafe) {
          _selectedForDeletion.add(photo.id);
        }
      }
    });
  }

  void _deselectAll() {
    setState(() {
      _selectedForDeletion.clear();
    });
  }

  Future<void> _confirmAndDelete() async {
    if (_selectedForDeletion.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("No photos selected for deletion"),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Confirm Deletion"),
        content: Text(
          "Are you sure you want to delete ${_selectedForDeletion.length} photo${_selectedForDeletion.length > 1 ? 's' : ''}?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Colors.red,
            ),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isDeleting = true);

    try {
      // Get selected photos
      final photosToDelete = widget.photos
          .where((photo) => _selectedForDeletion.contains(photo.id))
          .toList();

      // Calculate total saved bytes
      double totalSavedBytes = 0;
      final controller = context.read<PreferencesController>();

      for (final photo in photosToDelete) {
        try {
          final file = await photo.file;
          if (file != null) {
            totalSavedBytes += file.lengthSync().toDouble();
          }
        } catch (e) {
          debugPrint('Error getting file size for ${photo.id}: $e');
        }
      }

      // Save to persistent storage (deferred deletion)
      for (final photo in photosToDelete) {
        await _deletionsService.addPendingDeletion(photo.id.toString());
      }

      // Update statistics
      await controller.addSavedBytes(totalSavedBytes);
      for (int i = 0; i < photosToDelete.length; i++) {
        await controller.incrementCleanedItems();
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "${photosToDelete.length} photo${photosToDelete.length > 1 ? 's' : ''} added to trash",
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );

        // Navigate back
        Navigator.pop(context, true);
      }
    } catch (e, stackTrace) {
      debugPrint('Error deleting photos: $e');
      debugPrint('Stack trace: $stackTrace');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error deleting photos: $e"),
            duration: const Duration(seconds: 3),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isDeleting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.groupTitle),
        actions: [
          if (_selectedForDeletion.isEmpty) ...[
            IconButton(
              icon: const Icon(Icons.select_all),
              tooltip: "Select all",
              onPressed: _selectAll,
            ),
          ] else
            IconButton(
              icon: const Icon(Icons.deselect),
              tooltip: "Deselect all",
              onPressed: _deselectAll,
            ),
        ],
      ),
      body: _isLoading || _isScoring
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Sticky header with cluster info and batch actions
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlphaFraction(0.05),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.blue.shade700),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              "${widget.photos.length} photos in cluster • ${_selectedForDeletion.length} selected",
                              style: TextStyle(
                                color: Colors.blue.shade900,
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _selectAllSuggested,
                              icon: const Icon(Icons.delete_outline, size: 18),
                              label: const Text("Select Suggested"),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red,
                                side: const BorderSide(color: Colors.red),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _keepAllSuggested,
                              icon: const Icon(Icons.star_outline, size: 18),
                              label: const Text("Keep All"),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.green,
                                side: const BorderSide(color: Colors.green),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Photo grid
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.75,
                    ),
                    itemCount: widget.photos.length,
                    itemBuilder: (context, index) {
                      final photo = widget.photos[index];
                      final thumbnail = _thumbnails[photo.id];
                      final isSelected = _selectedForDeletion.contains(photo.id);
                      final score = _photoScores[photo.id];

                      return _buildPhotoCard(photo, thumbnail, isSelected, score);
                    },
                  ),
                ),
                // Delete button
                if (_selectedForDeletion.isNotEmpty)
                  SafeArea(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlphaFraction(0.1),
                            blurRadius: 10,
                            offset: const Offset(0, -2),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _isDeleting ? null : _confirmAndDelete,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _isDeleting
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor:
                                        AlwaysStoppedAnimation<Color>(Colors.white),
                                  ),
                                )
                              : Text(
                                  "Delete ${_selectedForDeletion.length} Photo${_selectedForDeletion.length > 1 ? 's' : ''}",
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildPhotoCard(
    AssetEntity photo,
    Uint8List? thumbnail,
    bool isSelected,
    _PhotoScore? score,
  ) {
    final isSuggestedDelete = score != null && 
        !score.isSafe && 
        score.deleteScore > score.keepScore;
    final isSuggestedKeep = score != null && 
        (score.isSafe || score.keepScore > score.deleteScore);

    return GestureDetector(
      onTap: () => _toggleSelection(photo.id),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Photo thumbnail
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: thumbnail != null
                ? Image.memory(
                    thumbnail,
                    fit: BoxFit.cover,
                  )
                : Container(
                    color: Colors.grey[300],
                    child: const Center(
                      child: Icon(Icons.image, size: 40),
                    ),
                  ),
          ),
          // Suggested overlay (green for keep, red for delete)
          if (isSuggestedKeep && !isSelected)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Colors.green.withAlphaFraction(0.2),
                border: Border.all(
                  color: Colors.green,
                  width: 2,
                ),
              ),
            ),
          if (isSuggestedDelete && !isSelected)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Colors.red.withAlphaFraction(0.2),
                border: Border.all(
                  color: Colors.red,
                  width: 2,
                ),
              ),
            ),
          // Selection overlay
          if (isSelected)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Colors.red.withAlphaFraction(0.4),
                border: Border.all(
                  color: Colors.red,
                  width: 3,
                ),
              ),
            ),
          // Top badges
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Suggested badge
                if (isSuggestedKeep)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star, color: Colors.white, size: 12),
                        SizedBox(width: 2),
                        Text(
                          "KEEP",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (isSuggestedDelete)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.delete_outline, color: Colors.white, size: 12),
                        SizedBox(width: 2),
                        Text(
                          "DELETE",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  const SizedBox.shrink(),
                // Checkbox
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? Colors.red : Colors.white.withAlphaFraction(0.9),
                    border: Border.all(
                      color: isSelected ? Colors.red : Colors.grey,
                      width: 2,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(
                          Icons.check,
                          color: Colors.white,
                          size: 18,
                        )
                      : null,
                ),
              ],
            ),
          ),
          // Bottom info overlay
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(12),
                  bottomRight: Radius.circular(12),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withAlphaFraction(0.7),
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (score?.reason != null)
                    Text(
                      score!.reason!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  Text(
                    "${photo.width}×${photo.height}",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    _formatDate(photo.createDateTime),
                    style: TextStyle(
                      color: Colors.white.withAlphaFraction(0.8),
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return "${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}/${date.year}";
  }
}

