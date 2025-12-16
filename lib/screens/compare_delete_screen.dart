import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../controllers/preferences_controller.dart';
import '../services/pending_deletions_service.dart';
import '../utils/color_extensions.dart';

class CompareDeleteScreen extends StatefulWidget {
  final List<AssetEntity> photos;
  final String groupTitle; // e.g., "Duplicate Group" or "Similar Photos"

  const CompareDeleteScreen({
    super.key,
    required this.photos,
    this.groupTitle = "Photo Group",
  });

  @override
  State<CompareDeleteScreen> createState() => _CompareDeleteScreenState();
}

class _CompareDeleteScreenState extends State<CompareDeleteScreen> {
  final Set<String> _selectedForDeletion = {}; // IDs of photos to delete
  Map<String, Uint8List?> _thumbnails = {};
  bool _isLoading = true;
  bool _isDeleting = false;
  final PendingDeletionsService _deletionsService = PendingDeletionsService();

  @override
  void initState() {
    super.initState();
    _loadThumbnails();
  }

  Future<void> _loadThumbnails() async {
    setState(() => _isLoading = true);

    // Load thumbnails for all photos in parallel
    final futures = widget.photos.map((photo) async {
      try {
        final thumbnail = await photo.thumbnailDataWithSize(
          const ThumbnailSize(400, 400),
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

  void _toggleSelection(String photoId) {
    setState(() {
      if (_selectedForDeletion.contains(photoId)) {
        _selectedForDeletion.remove(photoId);
      } else {
        _selectedForDeletion.add(photoId);
      }
    });
  }

  void _selectAll() {
    setState(() {
      _selectedForDeletion.clear();
      for (final photo in widget.photos) {
        _selectedForDeletion.add(photo.id);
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
      // Increment cleaned items count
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
        Navigator.pop(context, true); // Return true to indicate deletion happened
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
          if (_selectedForDeletion.isEmpty)
            TextButton(
              onPressed: _selectAll,
              child: const Text("Select All"),
            )
          else
            TextButton(
              onPressed: _deselectAll,
              child: const Text("Deselect All"),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Info bar
                Container(
                  padding: const EdgeInsets.all(16),
                  color: Colors.blue.shade50,
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue.shade700),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _selectedForDeletion.isEmpty
                              ? "Tap photos to select for deletion"
                              : "${_selectedForDeletion.length} photo${_selectedForDeletion.length > 1 ? 's' : ''} selected",
                          style: TextStyle(
                            color: Colors.blue.shade900,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Photo grid
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(16),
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

                      return _buildPhotoCard(photo, thumbnail, isSelected);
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
  ) {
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
          // Selection overlay
          if (isSelected)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Colors.red.withAlphaFraction(0.3),
                border: Border.all(
                  color: Colors.red,
                  width: 3,
                ),
              ),
            ),
          // Checkbox
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? Colors.red : Colors.white.withAlphaFraction(0.8),
                border: Border.all(
                  color: isSelected ? Colors.red : Colors.grey,
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(
                      Icons.check,
                      color: Colors.white,
                      size: 20,
                    )
                  : null,
            ),
          ),
          // Photo info overlay (bottom)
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
                  Text(
                    "${photo.width}×${photo.height}",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    _formatDate(photo.createDateTime),
                    style: TextStyle(
                      color: Colors.white.withAlphaFraction(0.8),
                      fontSize: 10,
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

