import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../utils/color_extensions.dart';

class AlbumTile extends StatefulWidget {
  final AssetPathEntity album;
  final Color color;
  final VoidCallback onTap;

  const AlbumTile({
    super.key,
    required this.album,
    required this.color,
    required this.onTap,
  });

  @override
  State<AlbumTile> createState() => _AlbumTileState();
}

class _AlbumTileState extends State<AlbumTile> {
  late Future<int> _countFuture;
  late Future<Uint8List?> _previewFuture;

  @override
  void initState() {
    super.initState();
    _countFuture = widget.album.assetCountAsync;
    _previewFuture = _loadPreview();
  }

  Future<Uint8List?> _loadPreview() async {
    final assets = await widget.album.getAssetListRange(start: 0, end: 1);
    if (assets.isEmpty) return null;
    return assets.first.thumbnailDataWithSize(const ThumbnailSize(300, 300));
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
            FutureBuilder<Uint8List?>(
              future: _previewFuture,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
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
                return ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.memory(
                    snapshot.data!,
                    width: 70,
                    height: 70,
                    fit: BoxFit.cover,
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

extension on Color {
  Color darken([double amount = .2]) {
    final hsl = HSLColor.fromColor(this);
    final hslDark = hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0));
    return hslDark.toColor();
  }
}
