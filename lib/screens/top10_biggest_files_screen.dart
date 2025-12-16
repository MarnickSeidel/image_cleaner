import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../controllers/preferences_controller.dart';
import '../modules/top10_biggest_files/top10_biggest_files_controller.dart';
import '../services/pending_deletions_service.dart';
import '../utils/color_extensions.dart';
import 'video_player_screen.dart';

class Top10BiggestFilesScreen extends StatelessWidget {
  const Top10BiggestFilesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => Top10BiggestFilesController(),
      child: const _Top10BiggestFilesView(),
    );
  }
}

class _Top10BiggestFilesView extends StatelessWidget {
  const _Top10BiggestFilesView();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<Top10BiggestFilesController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Top 10 Biggest Files"),
        actions: [
          if (controller.canRefresh)
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: controller.refresh,
              tooltip: 'Refresh',
            ),
        ],
      ),
      body: controller.isScanning
          ? _buildScanningView(context, controller)
          : controller.hasResults
              ? _buildResultsView(context, controller)
              : _buildEmptyState(context, controller),
    );
  }

  Widget _buildScanningView(
    BuildContext context,
    Top10BiggestFilesController controller,
  ) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 24),
          Text(
            controller.statusMessage,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            "Scanned: ${controller.filesScanned} files",
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Text(
            "This may take a while depending on your library size.",
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    Top10BiggestFilesController controller,
  ) {
    if (controller.errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.redAccent),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                controller.errorMessage!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: controller.refresh,
              child: const Text("Try again"),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 40),
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF7F7FD5),
                  Color(0xFF86A8E7),
                  Color(0xFF91EAE4),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7F7FD5).withOpacity(0.3),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: const Icon(
              Icons.folder_zip,
              size: 64,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 32),
          Text(
            "Top 10 Biggest Files",
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[900],
                ),
          ),
          const SizedBox(height: 12),
          Text(
            "Find and manage your largest files to free up storage space",
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Colors.grey[600],
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: controller.scanForBiggestFiles,
              icon: const Icon(Icons.search, size: 24),
              label: const Text(
                "Start Scan",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7F7FD5),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsView(
    BuildContext context,
    Top10BiggestFilesController controller,
  ) {
    final files = controller.biggestFiles;
    final selectedCount = controller.selectedCount;

    return Column(
      children: [
        // Summary card
        Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Color(0xFF7F7FD5),
                Color(0xFF86A8E7),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF7F7FD5).withOpacity(0.3),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.storage, color: Colors.white, size: 32),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "${files.length} Largest Files",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Total: ${_formatTotalSize(files)}",
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              if (selectedCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "$selectedCount selected",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),

        // Action buttons
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: selectedCount == files.length
                      ? controller.deselectAll
                      : controller.selectAll,
                  icon: Icon(
                    selectedCount == files.length
                        ? Icons.deselect
                        : Icons.select_all,
                  ),
                  label: Text(
                    selectedCount == files.length
                        ? "Deselect All"
                        : "Select All",
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: selectedCount > 0
                      ? () => _deleteSelectedFiles(context, controller)
                      : null,
                  icon: const Icon(Icons.delete_outline),
                  label: Text("Delete ($selectedCount)"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    disabledBackgroundColor: Colors.grey[300],
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Files list
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: files.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final fileInfo = files[index];
              final isSelected = controller.isFileSelected(fileInfo.asset.id);

              return _buildFileTile(
                context,
                controller,
                fileInfo,
                index + 1,
                isSelected,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFileTile(
    BuildContext context,
    Top10BiggestFilesController controller,
    FileSizeInfo fileInfo,
    int rank,
    bool isSelected,
  ) {
    final asset = fileInfo.asset;
    final fileName = asset.title ?? asset.relativePath?.split('/').last ?? 'Unknown';
    final filePath = fileInfo.filePath ?? 'Unknown path';
    final fileSize = _formatBytes(fileInfo.sizeBytes);
    final fileIcon = _getFileIcon(fileName, asset.type);
    final color = Colors.primaries[rank % Colors.primaries.length];
    final isMedia = asset.type == AssetType.image || asset.type == AssetType.video;

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        onTap: () => controller.toggleFileSelection(asset.id),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: Colors.white,
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF7F7FD5)
                  : color.withAlphaFraction(0.2),
              width: isSelected ? 2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: (isSelected
                        ? const Color(0xFF7F7FD5)
                        : color)
                    .withAlphaFraction(0.15),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              // Rank badge
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withAlphaFraction(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    "#$rank",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: color,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              // Thumbnail or icon
              GestureDetector(
                onTap: isMedia
                    ? () => _previewMedia(context, asset)
                    : null,
                child: Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    color: isMedia ? Colors.transparent : color.withAlphaFraction(0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: color.withAlphaFraction(0.2),
                      width: 1,
                    ),
                  ),
                  child: isMedia
                      ? _buildThumbnail(asset, color)
                      : Center(
                          child: Icon(
                            fileIcon,
                            color: color,
                            size: 40,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 16),
              // File info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName.length > 35 ? '${fileName.substring(0, 32)}...' : fileName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      filePath.length > 45 ? '${filePath.substring(0, 42)}...' : filePath,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          asset.type == AssetType.video
                              ? Icons.video_library
                              : asset.type == AssetType.image
                                  ? Icons.image
                                  : Icons.insert_drive_file,
                          size: 16,
                          color: color,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          fileSize,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Selection checkbox
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected
                      ? const Color(0xFF7F7FD5)
                      : Colors.transparent,
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF7F7FD5)
                        : Colors.grey[400]!,
                    width: 2,
                  ),
                ),
                child: isSelected
                    ? const Icon(
                        Icons.check,
                        color: Colors.white,
                        size: 16,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnail(AssetEntity asset, Color color) {
    return FutureBuilder<Uint8List?>(
      future: asset.type == AssetType.video
          ? asset.thumbnailDataWithSize(
              const ThumbnailSize(300, 300),
              quality: 100,
            )
          : asset.thumbnailDataWithSize(const ThumbnailSize(300, 300)),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            color: color.withAlphaFraction(0.1),
            child: const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }

        if (!snapshot.hasData || snapshot.data == null) {
          return Container(
            color: color.withAlphaFraction(0.1),
            child: Icon(
              asset.type == AssetType.video ? Icons.video_library : Icons.image,
              color: color,
              size: 40,
            ),
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(
                snapshot.data!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    color: color.withAlphaFraction(0.1),
                    child: Icon(
                      asset.type == AssetType.video
                          ? Icons.video_library
                          : Icons.broken_image,
                      color: color,
                      size: 40,
                    ),
                  );
                },
              ),
              if (asset.type == AssetType.video)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withAlphaFraction(0.2),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.play_circle_filled,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _previewMedia(BuildContext context, AssetEntity asset) {
    if (asset.type == AssetType.video) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoPlayerScreen(video: asset),
        ),
      );
    } else if (asset.type == AssetType.image) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _ImagePreviewScreen(image: asset),
        ),
      );
    }
  }

  IconData _getFileIcon(String fileName, AssetType type) {
    final extension = fileName.split('.').last.toLowerCase();
    switch (extension) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'doc':
      case 'docx':
        return Icons.description;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart;
      case 'ppt':
      case 'pptx':
        return Icons.slideshow;
      case 'txt':
        return Icons.text_snippet;
      case 'zip':
      case 'rar':
      case '7z':
        return Icons.folder_zip;
      case 'mp3':
      case 'wav':
      case 'm4a':
        return Icons.audio_file;
      case 'mp4':
      case 'mov':
      case 'avi':
        return Icons.video_file;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
        return Icons.image;
      default:
        if (type == AssetType.video) return Icons.video_file;
        if (type == AssetType.image) return Icons.image;
        if (type == AssetType.audio) return Icons.audio_file;
        return Icons.insert_drive_file;
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String _formatTotalSize(List<FileSizeInfo> files) {
    final totalBytes = files.fold<int>(
      0,
      (sum, file) => sum + file.sizeBytes,
    );
    return _formatBytes(totalBytes);
  }

  Future<void> _deleteSelectedFiles(
    BuildContext context,
    Top10BiggestFilesController controller,
  ) async {
    final selectedIds = controller.selectedFileIds.toList();
    if (selectedIds.isEmpty) return;

    final selectedFiles = controller.biggestFiles
        .where((f) => selectedIds.contains(f.asset.id))
        .toList();

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete Files?"),
        content: Text(
          "Are you sure you want to delete ${selectedFiles.length} file${selectedFiles.length > 1 ? 's' : ''}?\n\n"
          "This action cannot be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    // Show loading
    if (context.mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    try {
      final deletionsService = PendingDeletionsService();
      final prefsController = context.read<PreferencesController>();

      // Calculate total saved bytes
      double totalSavedBytes = 0;
      for (final fileInfo in selectedFiles) {
        try {
          final file = await fileInfo.asset.file;
          if (file != null) {
            totalSavedBytes += file.lengthSync().toDouble();
          }
        } catch (e) {
          debugPrint('Error getting file size: $e');
        }
      }

      // Add to pending deletions
      for (final fileInfo in selectedFiles) {
        await deletionsService.addPendingDeletion(fileInfo.asset.id.toString());
      }

      // Update statistics
      await prefsController.addSavedBytes(totalSavedBytes);
      for (int i = 0; i < selectedFiles.length; i++) {
        await prefsController.incrementCleanedItems();
      }

      // Remove from list
      controller.removeDeletedFiles(selectedIds);

      if (context.mounted) {
        Navigator.pop(context); // Close loading dialog

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "${selectedFiles.length} file${selectedFiles.length > 1 ? 's' : ''} added to trash\n"
              "Freed ${_formatBytes(totalSavedBytes.toInt())}",
            ),
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error deleting files: $e');
      if (context.mounted) {
        Navigator.pop(context); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error deleting files: $e"),
            duration: const Duration(seconds: 3),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

class _ImagePreviewScreen extends StatelessWidget {
  final AssetEntity image;

  const _ImagePreviewScreen({required this.image});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: FutureBuilder<Uint8List?>(
          future: image.thumbnailDataWithSize(
            const ThumbnailSize(2000, 2000),
            quality: 100,
          ),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const CircularProgressIndicator(color: Colors.white);
            }

            if (!snapshot.hasData || snapshot.data == null) {
              return const Text(
                'Could not load image',
                style: TextStyle(color: Colors.white),
              );
            }

            return InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: Image.memory(
                snapshot.data!,
                fit: BoxFit.contain,
              ),
            );
          },
        ),
      ),
    );
  }
}

