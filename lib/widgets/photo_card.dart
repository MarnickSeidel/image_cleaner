import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../utils/color_extensions.dart';
import '../screens/video_player_screen.dart';

class PhotoCard extends StatefulWidget {
  final AssetEntity image;
  final VoidCallback onSwipeTrash; // swipe to delete
  final VoidCallback onSwipeKeep; // swipe to keep
  final bool
      disableGestures; // When true, don't handle gestures (for use in SwipeablePhotoCard)
  final Offset?
      externalOffset; // External offset for badge display when gestures are disabled
  final bool swipeLeftToDelete; // true = left delete, false = right delete

  const PhotoCard({
    super.key,
    required this.image,
    required this.onSwipeTrash,
    required this.onSwipeKeep,
    this.disableGestures = false,
    this.externalOffset,
    this.swipeLeftToDelete = true,
  });

  @override
  State<PhotoCard> createState() => _PhotoCardState();
}

class _PhotoCardState extends State<PhotoCard> {
  Offset offset = Offset.zero;
  double rotation = 0;

  Offset get _effectiveOffset => widget.externalOffset ?? offset;

  double get _trashOpacity {
    if (widget.swipeLeftToDelete) {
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
    if (widget.swipeLeftToDelete) {
      return _effectiveOffset.dx > 0
          ? (_effectiveOffset.dx / 160).clamp(0, 1).toDouble()
          : 0;
    } else {
      return _effectiveOffset.dx < 0
          ? (-_effectiveOffset.dx / 160).clamp(0, 1).toDouble()
          : 0;
    }
  }

  String _formatAge(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inDays >= 365) {
      final years = (diff.inDays / 365).floor();
      return "$years yr${years > 1 ? "s" : ""}";
    }
    if (diff.inDays >= 30) {
      final months = (diff.inDays / 30).floor();
      return "$months mo";
    }
    if (diff.inDays > 0) return "${diff.inDays} d";
    return "${diff.inHours} h";
  }

  String _formatDate(DateTime date) {
    return "${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}/${date.year}";
  }

  @override
  Widget build(BuildContext context) {
    final createdDate = widget.image.createDateTime;
    final resolution = "${widget.image.width}×${widget.image.height}";

    final stackContent = Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: SizedBox.expand(
            child: FutureBuilder<Uint8List?>(
              future: widget.image.type == AssetType.video
                  ? widget.image.thumbnailDataWithSize(
                      const ThumbnailSize(1200, 1200),
                      quality: 100,
                    )
                  : widget.image.thumbnailDataWithSize(
                      const ThumbnailSize(900, 900),
                    ),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return Container(
                    color: Colors.grey[300],
                    child: widget.image.type == AssetType.video
                        ? const Center(
                            child: Icon(Icons.video_library, size: 60),
                          )
                        : null,
                  );
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(
                      snapshot.data!,
                      fit: BoxFit.cover,
                    ),
                    if (widget.image.type == AssetType.video)
                      Positioned.fill(
                        child: GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    VideoPlayerScreen(video: widget.image),
                              ),
                            );
                          },
                          child: Container(
                            color: Colors.black.withAlphaFraction(0.2),
                            child: const Center(
                              child: Icon(
                                Icons.play_circle_filled,
                                color: Colors.white,
                                size: 80,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        // KEEP badge - shows on opposite side of delete
        Positioned(
          top: 28,
          left: widget.swipeLeftToDelete ? 24 : null,
          right: widget.swipeLeftToDelete ? null : 24,
          child: Opacity(
            opacity: widget.swipeLeftToDelete ? _keepOpacity : _trashOpacity,
            child: _SwipeBadge(
              label: "KEEP",
              color: const Color(0xFF2BD2FF),
            ),
          ),
        ),
        // TRASH badge - shows on delete side
        Positioned(
          top: 28,
          left: widget.swipeLeftToDelete ? null : 24,
          right: widget.swipeLeftToDelete ? 24 : null,
          child: Opacity(
            opacity: widget.swipeLeftToDelete ? _trashOpacity : _keepOpacity,
            child: _SwipeBadge(
              label: "TRASH",
              color: const Color(0xFFFF5F6D),
            ),
          ),
        ),
      ],
    );

    // When disableGestures is true, don't apply transform here (SwipeablePhotoCard handles it)
    // When false, apply the transform for standalone use
    final content = widget.disableGestures
        ? stackContent
        : Transform.translate(
            offset: _effectiveOffset,
            child: Transform.rotate(
              angle: rotation,
              child: stackContent,
            ),
          );

    if (widget.disableGestures) {
      return SizedBox.expand(
        child: content,
      );
    }

    return AspectRatio(
      aspectRatio: 0.68,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            offset += details.delta;
            rotation = offset.dx / 300;
          });
        },
        onPanEnd: (details) {
          if (offset.dx > 150) {
            widget.onSwipeTrash();
          } else if (offset.dx < -150) {
            widget.onSwipeKeep();
          }
          setState(() {
            offset = Offset.zero;
            rotation = 0;
          });
        },
        child: content,
      ),
    );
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
