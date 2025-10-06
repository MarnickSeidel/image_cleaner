import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'dart:typed_data';

class MediaCard extends StatelessWidget {
  final AssetEntity asset;
  final VoidCallback onSwipeTrash;
  final VoidCallback onSwipeKeep;

  const MediaCard({
    super.key,
    required this.asset,
    required this.onSwipeTrash,
    required this.onSwipeKeep,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: asset.thumbnailDataWithSize(const ThumbnailSize(800, 800)),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final bytes = snapshot.data!;
        return Stack(
          alignment: Alignment.bottomRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.memory(
                bytes,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
              ),
            ),
            if (asset.type == AssetType.video)
              const Padding(
                padding: EdgeInsets.all(8.0),
                child:
                    Icon(Icons.play_circle_fill, color: Colors.white, size: 40),
              ),
          ],
        );
      },
    );
  }
}
