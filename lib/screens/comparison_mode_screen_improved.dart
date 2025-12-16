import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../controllers/comparison_mode_controller.dart';
import '../models/review_item.dart';
import '../services/pending_deletions_service.dart';
import '../controllers/preferences_controller.dart';
import '../utils/color_extensions.dart';

/// Improved Comparison Mode screen with grid view and overlay preview
/// 
/// Features:
/// - Fast loading with thumbnails
/// - Grid view of all photos
/// - Overlay preview with navigation
/// - Bulk actions
/// - Visual highlighting of suggestions
class ComparisonModeScreenImproved extends StatelessWidget {
  final List<AssetEntity> images;
  final String? clusterTitle;
  final Function(List<AssetEntity> itemsToDelete)? onConfirmDelete;

  const ComparisonModeScreenImproved({
    super.key,
    required this.images,
    this.clusterTitle,
    this.onConfirmDelete,
  });

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ComparisonModeController(images),
      child: _ComparisonModeViewImproved(
        clusterTitle: clusterTitle,
        onConfirmDelete: onConfirmDelete,
      ),
    );
  }
}

class _ComparisonModeViewImproved extends StatefulWidget {
  final String? clusterTitle;
  final Function(List<AssetEntity> itemsToDelete)? onConfirmDelete;

  const _ComparisonModeViewImproved({
    this.clusterTitle,
    this.onConfirmDelete,
  });

  @override
  State<_ComparisonModeViewImproved> createState() =>
      _ComparisonModeViewImprovedState();
}

class _ComparisonModeViewImprovedState
    extends State<_ComparisonModeViewImproved> {
  final Map<String, Uint8List?> _thumbnailCache = {};

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ComparisonModeController>();

    return Scaffold(
      appBar: _buildAppBar(context, controller),
      body: controller.isLoading
          ? _buildLoadingState()
          : controller.items.isEmpty
              ? _buildEmptyState()
              : _buildMainContent(context, controller),
      floatingActionButton: controller.deleteCount > 0
          ? FloatingActionButton.extended(
              onPressed: () => _showDeleteConfirmation(context, controller),
              icon: const Icon(Icons.delete_outline),
              label: Text("Delete ${controller.deleteCount}"),
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            )
          : null,
    );
  }

  AppBar _buildAppBar(BuildContext context, ComparisonModeController controller) {
    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.clusterTitle ?? "Comparison Mode",
            style: const TextStyle(fontSize: 16),
          ),
          Text(
            "${controller.totalCount} photos",
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withAlphaFraction(0.7),
            ),
          ),
        ],
      ),
      actions: [
        PopupMenuButton<String>(
          onSelected: (value) {
            switch (value) {
              case 'apply_suggestions':
                controller.applyAllSuggestions();
                break;
              case 'keep_all':
                controller.keepAll();
                break;
              case 'delete_all_except_best':
                controller.deleteAllExceptBest();
                break;
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'apply_suggestions',
              child: Row(
                children: [
                  Icon(Icons.auto_awesome, size: 20),
                  SizedBox(width: 8),
                  Text("Apply Suggestions"),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'keep_all',
              child: Row(
                children: [
                  Icon(Icons.check_circle, size: 20),
                  SizedBox(width: 8),
                  Text("Keep All"),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'delete_all_except_best',
              child: Row(
                children: [
                  Icon(Icons.star, size: 20),
                  SizedBox(width: 8),
                  Text("Keep Only Best"),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            "Analyzing photos...",
            style: TextStyle(color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Text("No images to compare"),
    );
  }

  Widget _buildMainContent(
    BuildContext context,
    ComparisonModeController controller,
  ) {
    return Column(
      children: [
        // Info banner
        _buildInfoBanner(controller),
        // Grid view
        Expanded(
          child: _buildGridView(context, controller),
        ),
      ],
    );
  }

  Widget _buildInfoBanner(ComparisonModeController controller) {
    final keepCount = controller.keepCount;
    final deleteCount = controller.deleteCount;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: Colors.blue.shade50,
      child: Row(
        children: [
          Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              keepCount > 0
                  ? "$keepCount to keep, $deleteCount to delete"
                  : "Tap photos to review",
              style: TextStyle(
                color: Colors.blue.shade900,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (controller.bestPhotoIndex >= 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.green.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.star, color: Colors.green.shade700, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    "Best",
                    style: TextStyle(
                      color: Colors.green.shade700,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGridView(
    BuildContext context,
    ComparisonModeController controller,
  ) {
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 0.75,
      ),
      itemCount: controller.items.length,
      itemBuilder: (context, index) {
        final item = controller.items[index];
        final isBest = index == controller.bestPhotoIndex;
        final isSuggestedDelete = item.decision == ReviewDecision.delete &&
            controller.bestPhotoIndex >= 0 &&
            index != controller.bestPhotoIndex;

        return _buildThumbnailCard(
          context,
          controller,
          item,
          index,
          isBest: isBest,
          isSuggestedDelete: isSuggestedDelete,
        );
      },
    );
  }

  Widget _buildThumbnailCard(
    BuildContext context,
    ComparisonModeController controller,
    ReviewItem item,
    int index, {
    required bool isBest,
    required bool isSuggestedDelete,
  }) {
    return GestureDetector(
      onTap: () => _openPreview(context, controller, index),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Thumbnail
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: _buildThumbnailImage(item),
          ),
          // Border overlay
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _getBorderColor(item, isBest),
                width: isBest ? 3 : 2,
              ),
            ),
          ),
          // Suggested delete overlay
          if (isSuggestedDelete)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.red.withAlphaFraction(0.2),
              ),
            ),
          // Decision indicator
          Positioned(
            top: 4,
            right: 4,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: item.decision == ReviewDecision.keep
                    ? Colors.green
                    : Colors.red,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlphaFraction(0.3),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Icon(
                item.decision == ReviewDecision.keep
                    ? Icons.check
                    : Icons.close,
                color: Colors.white,
                size: 16,
              ),
            ),
          ),
          // Best photo indicator
          if (isBest)
            Positioned(
              top: 4,
              left: 4,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.green,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlphaFraction(0.3),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.star,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
          // Score badge
          Positioned(
            bottom: 4,
            left: 4,
            right: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black.withAlphaFraction(0.7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _getScoreIcon(item.score),
                    color: _getScoreColor(item.score),
                    size: 12,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    item.score.toStringAsFixed(0),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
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

  Widget _buildThumbnailImage(ReviewItem item) {
    if (_thumbnailCache.containsKey(item.id) &&
        _thumbnailCache[item.id] != null) {
      return Image.memory(
        _thumbnailCache[item.id]!,
        fit: BoxFit.cover,
      );
    }

    return FutureBuilder<Uint8List?>(
      future: item.asset.thumbnailDataWithSize(
        const ThumbnailSize(300, 300),
        quality: 85,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data != null) {
          _thumbnailCache[item.id] = snapshot.data;
          return Image.memory(
            snapshot.data!,
            fit: BoxFit.cover,
          );
        }
        return Container(
          color: Colors.grey[300],
          child: const Center(
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
    );
  }

  Color _getBorderColor(ReviewItem item, bool isBest) {
    if (isBest) return Colors.green;
    if (item.decision == ReviewDecision.keep) return Colors.blue;
    return Colors.grey[400]!;
  }

  Color _getScoreColor(double score) {
    if (score >= 80) return Colors.green;
    if (score >= 60) return Colors.blue;
    if (score >= 40) return Colors.orange;
    return Colors.red;
  }

  IconData _getScoreIcon(double score) {
    if (score >= 80) return Icons.star;
    if (score >= 60) return Icons.check_circle;
    if (score >= 40) return Icons.info;
    return Icons.warning;
  }

  void _openPreview(
    BuildContext context,
    ComparisonModeController controller,
    int index,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => _PreviewOverlay(
          controller: controller,
          initialIndex: index,
          onDecisionChanged: () {
            setState(() {}); // Refresh grid
          },
        ),
      ),
    );
  }

  Future<void> _showDeleteConfirmation(
    BuildContext context,
    ComparisonModeController controller,
  ) async {
    final itemsToDelete = controller.getItemsToDelete();
    final itemsToKeep = controller.getItemsToKeep();

    if (itemsToDelete.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("No photos selected for deletion"),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Confirm Deletion"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "You are about to delete ${itemsToDelete.length} photo${itemsToDelete.length > 1 ? 's' : ''}.",
            ),
            if (itemsToKeep.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                "${itemsToKeep.length} photo${itemsToKeep.length > 1 ? 's' : ''} will be kept.",
                style: TextStyle(color: Colors.grey[600]),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              "This action cannot be undone.",
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
          ],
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

    await _performDeletion(context, itemsToDelete);
  }

  Future<void> _performDeletion(
    BuildContext context,
    List<AssetEntity> itemsToDelete,
  ) async {
    final deletionsService = PendingDeletionsService();
    final prefsController = context.read<PreferencesController>();

    double totalSavedBytes = 0;
    for (final photo in itemsToDelete) {
      try {
        final file = await photo.file;
        if (file != null) {
          totalSavedBytes += file.lengthSync().toDouble();
        }
      } catch (e) {
        debugPrint('Error getting file size for ${photo.id}: $e');
      }
    }

    for (final photo in itemsToDelete) {
      await deletionsService.addPendingDeletion(photo.id.toString());
    }

    await prefsController.addSavedBytes(totalSavedBytes);
    for (int i = 0; i < itemsToDelete.length; i++) {
      await prefsController.incrementCleanedItems();
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "${itemsToDelete.length} photo${itemsToDelete.length > 1 ? 's' : ''} added to trash",
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );

      if (widget.onConfirmDelete != null) {
        widget.onConfirmDelete!(itemsToDelete);
      }

      Navigator.pop(context, itemsToDelete);
    }
  }
}

/// Full-screen overlay preview with navigation
class _PreviewOverlay extends StatefulWidget {
  final ComparisonModeController controller;
  final int initialIndex;
  final VoidCallback onDecisionChanged;

  const _PreviewOverlay({
    required this.controller,
    required this.initialIndex,
    required this.onDecisionChanged,
  });

  @override
  State<_PreviewOverlay> createState() => _PreviewOverlayState();
}

class _PreviewOverlayState extends State<_PreviewOverlay> {
  late int _currentIndex;
  final Map<int, Uint8List?> _imageCache = {};

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    widget.controller.selectItem(_currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.controller.items[_currentIndex];

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          "${_currentIndex + 1} / ${widget.controller.totalCount}",
          style: const TextStyle(color: Colors.white),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: GestureDetector(
        onHorizontalDragEnd: (details) {
          if (details.primaryVelocity! > 0) {
            _previousImage();
          } else if (details.primaryVelocity! < 0) {
            _nextImage();
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Full-size image
            Center(
              child: _buildFullImage(item),
            ),
            // Navigation arrows
            if (_currentIndex > 0)
              Positioned(
                left: 16,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton(
                    icon: const Icon(Icons.chevron_left, size: 40),
                    color: Colors.white,
                    onPressed: _previousImage,
                  ),
                ),
              ),
            if (_currentIndex < widget.controller.totalCount - 1)
              Positioned(
                right: 16,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton(
                    icon: const Icon(Icons.chevron_right, size: 40),
                    color: Colors.white,
                    onPressed: _nextImage,
                  ),
                ),
              ),
            // Decision buttons
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: _buildDecisionButtons(item),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFullImage(ReviewItem item) {
    if (_imageCache.containsKey(_currentIndex) &&
        _imageCache[_currentIndex] != null) {
      return InteractiveViewer(
        minScale: 0.5,
        maxScale: 3.0,
        child: Image.memory(
          _imageCache[_currentIndex]!,
          fit: BoxFit.contain,
        ),
      );
    }

    return FutureBuilder<Uint8List?>(
      future: item.asset.thumbnailDataWithSize(
        const ThumbnailSize(1200, 1200),
        quality: 100,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data != null) {
          _imageCache[_currentIndex] = snapshot.data;
          return InteractiveViewer(
            minScale: 0.5,
            maxScale: 3.0,
            child: Image.memory(
              snapshot.data!,
              fit: BoxFit.contain,
            ),
          );
        }
        return const Center(child: CircularProgressIndicator());
      },
    );
  }

  Widget _buildDecisionButtons(ReviewItem item) {
    final isKeep = item.decision == ReviewDecision.keep;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withAlphaFraction(0.8),
          ],
        ),
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: _buildDecisionButton(
                label: "KEEP",
                icon: Icons.check_circle,
                color: Colors.green,
                isSelected: isKeep,
                onTap: () {
                  widget.controller.setDecision(
                    _currentIndex,
                    ReviewDecision.keep,
                  );
                  widget.onDecisionChanged();
                  setState(() {});
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildDecisionButton(
                label: "DELETE",
                icon: Icons.delete,
                color: Colors.red,
                isSelected: !isKeep,
                onTap: () {
                  widget.controller.setDecision(
                    _currentIndex,
                    ReviewDecision.delete,
                  );
                  widget.onDecisionChanged();
                  setState(() {});
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDecisionButton({
    required String label,
    required IconData icon,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withAlphaFraction(0.3)
              : Colors.white.withAlphaFraction(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? color : Colors.white.withAlphaFraction(0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isSelected ? color : Colors.white, size: 24),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? color : Colors.white,
                fontSize: 16,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _previousImage() {
    if (_currentIndex > 0) {
      setState(() {
        _currentIndex--;
        widget.controller.selectItem(_currentIndex);
      });
    }
  }

  void _nextImage() {
    if (_currentIndex < widget.controller.totalCount - 1) {
      setState(() {
        _currentIndex++;
        widget.controller.selectItem(_currentIndex);
      });
    }
  }
}

