import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

class AlbumTile extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(backgroundColor: color),
      title: Text(album.name),
      subtitle: FutureBuilder<int>(
        future: album.assetCountAsync,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Text("Loading...");
          }
          if (snapshot.hasError) return const Text("Error");
          return Text("${snapshot.data} photos");
        },
      ),
      onTap: onTap,
    );
  }
}
