import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../controllers/comparison_mode_controller.dart';
import '../models/review_item.dart';
import '../services/pending_deletions_service.dart';
import '../controllers/preferences_controller.dart';
import '../utils/color_extensions.dart';

/// Comparison Mode screen for reviewing clusters of similar images
/// 
/// Features:
/// - Large preview of selected image
/// - Horizontal thumbnail strip for navigation
/// - Keep/Delete decisions for each image
/// - Auto-suggestions based on quality scores
/// - Final confirmation before deletion
class ComparisonModeScreen extends StatelessWidget {
  final List<AssetEntity> images;
  final String? clusterTitle;
  final Function(List<AssetEntity> itemsToDelete)? onConfirmDelete;

  const ComparisonModeScreen({
    super.key,
    required this.images,
    this.clusterTitle,
    this.onConfirmDelete,
  });

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ComparisonModeController(images),
      child: const _ComparisonModeView(),
    );
  }
}

class _ComparisonModeView extends StatelessWidget {
  const _ComparisonModeView();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ComparisonModeController>();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          controller.totalCount > 0
              ? "${controller.totalCount} Photos"
              : "Comparison Mode",
        ),
        actions: [
          if (controller.deleteCount > 0)
            TextButton.icon(
              onPressed: () => _showDeleteConfirmation(context, controller),
              icon: const Icon(Icons.delete_outline),
              label: Text("Delete (${controller.deleteCount})"),
              style: TextButton.styleFrom(
                foregroundColor: Colors.red,
              ),
            ),
        ],
      ),
      body: controller.isLoading
          ? const Center(child: CircularProgressIndicator())
          : controller.items.isEmpty
              ? const Center(child: Text("No images to compare"))
              : Column(
                  children: [
                    // Main preview area
                    Expanded(
                      flex: 3,
                      child: _buildPreviewArea(context, controller),
                    ),
                    // Thumbnail strip
                    _buildThumbnailStrip(context, controller),
                    // Decision buttons
                    _buildDecisionButtons(context, controller),
                  ],
                ),
    );
  }

  Widget _buildPreviewArea(
    BuildContext context,
    ComparisonModeController controller,
  ) {
    final item = controller.selectedItem;

    return Container(
      width: double.infinity,
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Main image
          FutureBuilder<Uint8List?>(
            future: item.asset.thumbnailDataWithSize(
              const ThumbnailSize(1200, 1200),
              quality: 100,
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final imageData = snapshot.data;
              if (imageData == null) {
                return const Center(
                  child: Icon(Icons.broken_image, color: Colors.white70),
                );
              }

              return InteractiveViewer(
                minScale: 0.5,
                maxScale: 3.0,
                child: Image.memory(
                  imageData,
                  fit: BoxFit.contain,
                ),
              );
            },
          ),
          // Overlay info
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: _buildImageInfoOverlay(item),
          ),
          // Decision badge
          Positioned(
            bottom: 16,
            right: 16,
            child: _buildDecisionBadge(item.decision),
          ),
        ],
      ),
    );
  }

  Widget _buildImageInfoOverlay(ReviewItem item) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withAlphaFraction(0.7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "${item.asset.width}×${item.asset.height}",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "Score: ${item.score.toStringAsFixed(1)}",
                style: TextStyle(
                  color: Colors.white.withAlphaFraction(0.9),
                  fontSize: 12,
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _getScoreColor(item.score).withAlphaFraction(0.3),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _getScoreColor(item.score),
                width: 2,
              ),
            ),
            child: Text(
              _getScoreLabel(item.score),
              style: TextStyle(
                color: _getScoreColor(item.score),
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDecisionBadge(ReviewDecision decision) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: decision == ReviewDecision.keep
            ? Colors.green.withAlphaFraction(0.9)
            : Colors.red.withAlphaFraction(0.9),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlphaFraction(0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            decision == ReviewDecision.keep ? Icons.check_circle : Icons.delete,
            color: Colors.white,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            decision == ReviewDecision.keep ? "KEEP" : "DELETE",
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThumbnailStrip(
    BuildContext context,
    ComparisonModeController controller,
  ) {
    return Container(
      height: 120,
      padding: const EdgeInsets.symmetric(vertical: 12),
      color: Colors.grey[900],
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: controller.items.length,
        itemBuilder: (context, index) {
          final item = controller.items[index];
          final isSelected = index == controller.selectedIndex;

          return GestureDetector(
            onTap: () => controller.selectItem(index),
            child: Container(
              width: 100,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? Colors.blue
                      : (item.decision == ReviewDecision.keep
                          ? Colors.green
                          : Colors.red),
                  width: isSelected ? 3 : 2,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: Colors.blue.withAlphaFraction(0.5),
                          blurRadius: 8,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: FutureBuilder<Uint8List?>(
                      future: item.asset.thumbnailDataWithSize(
                        const ThumbnailSize(200, 200),
                        quality: 100,
                      ),
                      builder: (context, snapshot) {
                        if (snapshot.hasData && snapshot.data != null) {
                          return Image.memory(
                            snapshot.data!,
                            fit: BoxFit.cover,
                          );
                        }
                        return Container(
                          color: Colors.grey[800],
                          child: const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      },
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
                  // Score badge
                  Positioned(
                    bottom: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withAlphaFraction(0.7),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.score.toStringAsFixed(0),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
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
    );
  }

  Widget _buildDecisionButtons(
    BuildContext context,
    ComparisonModeController controller,
  ) {
    final item = controller.selectedItem;

    return Container(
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
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: _buildDecisionButton(
                context: context,
                controller: controller,
                label: "KEEP",
                icon: Icons.check_circle,
                color: Colors.green,
                isSelected: item.decision == ReviewDecision.keep,
                onTap: () {
                  controller.setDecision(
                    controller.selectedIndex,
                    ReviewDecision.keep,
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildDecisionButton(
                context: context,
                controller: controller,
                label: "DELETE",
                icon: Icons.delete,
                color: Colors.red,
                isSelected: item.decision == ReviewDecision.delete,
                onTap: () {
                  controller.setDecision(
                    controller.selectedIndex,
                    ReviewDecision.delete,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDecisionButton({
    required BuildContext context,
    required ComparisonModeController controller,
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
              ? color.withAlphaFraction(0.2)
              : Colors.grey[100],
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? color : Colors.grey[300]!,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected ? color : Colors.grey[600],
              size: 24,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? color : Colors.grey[600],
                fontSize: 16,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ],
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

    // Perform deletion
    await _performDeletion(context, itemsToDelete);

    // Call callback if provided
    final screen = context.findAncestorWidgetOfExactType<ComparisonModeScreen>();
    if (screen?.onConfirmDelete != null) {
      screen!.onConfirmDelete!(itemsToDelete);
    }

    // Navigate back
    if (context.mounted) {
      Navigator.pop(context, itemsToDelete);
    }
  }

  Future<void> _performDeletion(
    BuildContext context,
    List<AssetEntity> itemsToDelete,
  ) async {
    final deletionsService = PendingDeletionsService();
    final prefsController = context.read<PreferencesController>();

    // Calculate total saved bytes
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

    // Save to persistent storage (deferred deletion)
    for (final photo in itemsToDelete) {
      await deletionsService.addPendingDeletion(photo.id.toString());
    }

    // Update statistics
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
    }
  }

  Color _getScoreColor(double score) {
    if (score >= 80) return Colors.green;
    if (score >= 60) return Colors.blue;
    if (score >= 40) return Colors.orange;
    return Colors.red;
  }

  String _getScoreLabel(double score) {
    if (score >= 80) return "Excellent";
    if (score >= 60) return "Good";
    if (score >= 40) return "Fair";
    return "Poor";
  }
}

