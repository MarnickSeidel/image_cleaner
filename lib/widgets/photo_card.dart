import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

class PhotoCard extends StatefulWidget {
  final AssetEntity image;
  final VoidCallback onSwipeTrash; // swipe right
  final VoidCallback onSwipeKeep;  // swipe left

  const PhotoCard({
    super.key,
    required this.image,
    required this.onSwipeTrash,
    required this.onSwipeKeep,
  });

  @override
  State<PhotoCard> createState() => _PhotoCardState();
}

class _PhotoCardState extends State<PhotoCard> {
  Offset offset = Offset.zero;
  double rotation = 0;
  double swipeOpacity = 0; // opacity for the cross/check

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);

    // Determine color & opacity for swipe indicator
    Color? indicatorColor;
    if (offset.dx > 0) {
      indicatorColor = Colors.red; // swiping right → remove
      swipeOpacity = (offset.dx / 150).clamp(0, 1);
    } else if (offset.dx < 0) {
      indicatorColor = Colors.green; // swiping left → keep
      swipeOpacity = (-offset.dx / 150).clamp(0, 1);
    } else {
      swipeOpacity = 0;
    }

    return GestureDetector(
      onPanUpdate: (details) {
        setState(() {
          offset += details.delta;
          rotation = offset.dx / 300; // rotate based on horizontal drag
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
          swipeOpacity = 0;
        });
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          FutureBuilder<Uint8List?>(
            future: widget.image.thumbnailDataWithSize(const ThumbnailSize(800, 800)),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return Container(color: Colors.grey[300]);

              return Transform.translate(
                offset: offset,
                child: Transform.rotate(
                  angle: rotation,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      image: DecorationImage(
                        image: MemoryImage(snapshot.data!),
                        fit: BoxFit.cover,
                      ),
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
                    ),
                  ),
                ),
              );
            },
          ),
          // Swipe indicator on top
          Positioned(
            top: 20,
            child: Opacity(
              opacity: swipeOpacity,
              child: Icon(
                offset.dx > 0 ? Icons.close : Icons.check,
                color: indicatorColor,
                size: 80,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
