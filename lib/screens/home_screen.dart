import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import '../widgets/album_tile.dart';
import 'cleaner_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<AssetPathEntity> albums = [];
  bool loading = true;
  bool permissionDenied = false;

  @override
  void initState() {
    super.initState();
    _loadAlbums();
  }

  Future<void> _loadAlbums() async {
    setState(() {
      loading = true;
      permissionDenied = false;
    });

    try {
      final PermissionState ps = await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
          iosAccessLevel: IosAccessLevel.readWrite,
        ),
      );

      if (ps == PermissionState.authorized || ps == PermissionState.limited) {
        // Permission granted, load albums
        final result = await PhotoManager.getAssetPathList(
          type: RequestType.image,
          onlyAll: false,
        );

        setState(() {
          albums = result;
          loading = false;
        });
      } else {
        // Permission denied
        setState(() {
          permissionDenied = true;
          loading = false;
        });
      }
    } catch (e) {
      print("Error loading albums: $e");
      setState(() {
        loading = false;
        permissionDenied = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Albums"),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadAlbums,
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : permissionDenied
          ? Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Permission required to access photos.",
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadAlbums,
              child: const Text("Retry Permission"),
            ),
          ],
        ),
      )
          : albums.isEmpty
          ? const Center(child: Text("No albums found."))
          : GridView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: albums.length,
        gridDelegate:
        const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemBuilder: (context, index) {
          final album = albums[index];
          return AlbumTile(
            album: album,
            color: Colors.primaries[
            index % Colors.primaries.length],
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CleanerScreen(album: album),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
