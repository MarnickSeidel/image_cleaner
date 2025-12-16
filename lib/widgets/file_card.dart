import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../utils/color_extensions.dart';

class FileCard extends StatelessWidget {
  final AssetEntity file;
  final VoidCallback onSwipeTrash;
  final VoidCallback onSwipeKeep;
  final bool disableGestures;
  final Offset? externalOffset;
  final bool swipeLeftToDelete;

  const FileCard({
    super.key,
    required this.file,
    required this.onSwipeTrash,
    required this.onSwipeKeep,
    this.disableGestures = false,
    this.externalOffset,
    this.swipeLeftToDelete = true,
  });

  IconData _getFileIcon(String? fileName, AssetType type) {
    if (fileName == null) {
      return type == AssetType.audio ? Icons.audio_file : Icons.insert_drive_file;
    }
    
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
      case 'html':
      case 'htm':
        return Icons.html;
      case 'json':
        return Icons.code;
      default:
        return type == AssetType.audio ? Icons.audio_file : Icons.insert_drive_file;
    }
  }

  String _getFileTypeLabel(String? fileName, AssetType type) {
    if (fileName == null) {
      return type == AssetType.audio ? 'Audio' : 'File';
    }
    
    final extension = fileName.split('.').last.toUpperCase();
    if (extension.isEmpty || extension == fileName) {
      return type == AssetType.audio ? 'Audio' : 'File';
    }
    return extension;
  }

  String _formatFileSize(int? bytes) {
    if (bytes == null || bytes == 0) return 'Unknown size';
    
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Offset get _effectiveOffset => externalOffset ?? Offset.zero;

  double get _trashOpacity {
    if (swipeLeftToDelete) {
      return _effectiveOffset.dx < 0
          ? (-_effectiveOffset.dx / 160).clamp(0, 1).toDouble()
          : 0;
    } else {
      return _effectiveOffset.dx > 0
          ? (_effectiveOffset.dx / 160).clamp(0, 1).toDouble()
          : 0;
    }
  }

  double get _keepOpacity {
    if (swipeLeftToDelete) {
      return _effectiveOffset.dx > 0
          ? (_effectiveOffset.dx / 160).clamp(0, 1).toDouble()
          : 0;
    } else {
      return _effectiveOffset.dx < 0
          ? (-_effectiveOffset.dx / 160).clamp(0, 1).toDouble()
          : 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fileName = file.title ?? file.relativePath?.split('/').last;
    final fileIcon = _getFileIcon(fileName, file.type);
    final fileTypeLabel = _getFileTypeLabel(fileName, file.type);
    final createdDate = file.createDateTime;

    final stackContent = Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Container(
            color: Colors.grey[200],
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    fileIcon,
                    size: 80,
                    color: Colors.grey[600],
                  ),
                  const SizedBox(height: 16),
                  if (fileName != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        fileName.length > 30 ? '${fileName.substring(0, 27)}...' : fileName,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[800],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      fileTypeLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[700],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // KEEP badge
        Positioned(
          top: 28,
          left: swipeLeftToDelete ? 24 : null,
          right: swipeLeftToDelete ? null : 24,
          child: Opacity(
            opacity: swipeLeftToDelete ? _keepOpacity : _trashOpacity,
            child: _SwipeBadge(
              label: "KEEP",
              color: const Color(0xFF2BD2FF),
            ),
          ),
        ),
        // TRASH badge
        Positioned(
          top: 28,
          left: swipeLeftToDelete ? null : 24,
          right: swipeLeftToDelete ? 24 : null,
          child: Opacity(
            opacity: swipeLeftToDelete ? _trashOpacity : _keepOpacity,
            child: _SwipeBadge(
              label: "TRASH",
              color: const Color(0xFFFF5F6D),
            ),
          ),
        ),
      ],
    );

    final content = disableGestures
        ? stackContent
        : Transform.translate(
            offset: _effectiveOffset,
            child: Transform.rotate(
              angle: _effectiveOffset.dx * 0.002,
              child: stackContent,
            ),
          );

    if (disableGestures) {
      return SizedBox.expand(child: content);
    }

    return SizedBox.expand(child: content);
  }
}

class _SwipeBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _SwipeBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color, width: 3),
        color: color.withAlphaFraction(0.1),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: 2,
        ),
      ),
    );
  }
}

