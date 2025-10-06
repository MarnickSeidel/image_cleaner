import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import '../widgets/photo_card.dart';

class PendingDeletion {
  final AssetEntity image;
  final DateTime deletionTime;
  Timer? deletionTimer;

  PendingDeletion({
    required this.image,
    required this.deletionTime,
    this.deletionTimer,
  });
}

class CleanerScreen extends StatefulWidget {
  final AssetPathEntity album;

  const CleanerScreen({super.key, required this.album});

  @override
  State<CleanerScreen> createState() => _CleanerScreenState();
}

class _CleanerScreenState extends State<CleanerScreen> {
  List<AssetEntity> images = [];
  List<PendingDeletion> pendingDeletions = [];
  int currentPage = 0;
  final int pageSize = 20;
  double totalSavedBytes = 0;
  Timer? deletionTimer;

  @override
  void initState() {
    super.initState();
    _loadNextPage();
    _startAutoDeletionTimer();
  }

  @override
  void dispose() {
    deletionTimer?.cancel();
    super.dispose();
  }

  void _startAutoDeletionTimer() {
    deletionTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      final now = DateTime.now();
      setState(() {
        pendingDeletions.removeWhere((d) => now.isAfter(d.deletionTime));
      });
    });
  }

  Future<void> _loadNextPage() async {
    final newImages =
        await widget.album.getAssetListPaged(page: currentPage, size: pageSize);
    setState(() {
      images.addAll(newImages);
      currentPage++;
    });
  }

  void _scheduleForDeletion(AssetEntity image,
      {Duration delay = const Duration(seconds: 30)}) async {
    final file = await image.file;
    if (file != null) {
      setState(() {
        totalSavedBytes += file.lengthSync();
      });
    }

    final pending = PendingDeletion(
      image: image,
      deletionTime: DateTime.now().add(delay),
    );

    // schedule actual device deletion
    pending.deletionTimer = Timer(delay, () async {
      await PhotoManager.editor.deleteWithIds([pending.image.id]);
      setState(() {
        pendingDeletions.remove(pending);
      });
    });

    setState(() {
      images.remove(image);
      pendingDeletions.add(pending);
    });

    if (images.length < 5) _loadNextPage();
  }

  Future<void> deleteAsset(AssetEntity asset) async {
    await PhotoManager.editor.deleteWithIds([asset.id]);
  }

  void _keepImage(AssetEntity image) {
    setState(() {
      images.remove(image);
    });
    if (images.length < 5) _loadNextPage();
  }

  void _undoPendingDeletion(PendingDeletion pending) async {
    // cancel scheduled deletion
    pending.deletionTimer?.cancel();

    final file = await pending.image.file;
    if (file != null) {
      setState(() {
        totalSavedBytes -= file.lengthSync();
        if (totalSavedBytes < 0) totalSavedBytes = 0;
      });
    }

    setState(() {
      pendingDeletions.remove(pending);
      images.insert(0, pending.image);
    });
  }

  Future<void> _removeFromPendingDeletions(AssetEntity image) async {
    final idx = pendingDeletions.indexWhere((p) => p.image.id == image.id);
    if (idx == -1) return; // Not in pending deletions

    final pending = pendingDeletions[idx];
    final file = await pending.image.file;

    setState(() {
      // revert saved bytes if the file exists
      if (file != null) {
        totalSavedBytes -= file.lengthSync();
        if (totalSavedBytes < 0) totalSavedBytes = 0;
      }

      // remove from pending deletions
      pendingDeletions.removeAt(idx);

      // reinsert the image at the front of the images list
      images.insert(0, pending.image);
    });
  }

  void _openPendingDeletions() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PendingDeletionsScreen(
          pendingDeletions: pendingDeletions,
          onApplyDeletion: () {
            setState(() {
              pendingDeletions.clear();
            });
          },
          onUndo: _undoPendingDeletion,
        ),
      ),
    );
  }

  Widget _buildSavedBar() {
    final savedMB = (totalSavedBytes / (1024 * 1024)).toStringAsFixed(2);
    return Container(
      height: 40,
      color: Colors.blueGrey[50],
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          const Icon(Icons.savings, color: Colors.blue),
          const SizedBox(width: 8),
          Text(
            "Saved: $savedMB MB",
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: LinearProgressIndicator(
              value: (totalSavedBytes / (100 * 1024 * 1024)).clamp(0, 1),
              backgroundColor: Colors.grey[300],
              color: Colors.green,
            ),
          ),
        ],
      ),
    );
  }

  FloatingActionButton _buildFAB(
      {required IconData icon,
      required Color color,
      required VoidCallback onPressed,
      String? label}) {
    return label == null
        ? FloatingActionButton(
            heroTag: icon.toString(),
            backgroundColor: Colors.white,
            child: Icon(icon, color: color),
            onPressed: onPressed,
          )
        : FloatingActionButton.extended(
            heroTag: icon.toString(),
            backgroundColor: Colors.white,
            icon: Icon(icon, color: color),
            label: Text(label, style: TextStyle(color: color)),
            onPressed: onPressed,
          );
  }

  @override
  Widget build(BuildContext context) {
    final currentImage = images.isEmpty ? null : images.first;

    return Scaffold(
      backgroundColor: Colors.grey[300],
      body: SafeArea(
        child: Column(
          children: [
            _buildSavedBar(),
            Expanded(
              child: Center(
                child: currentImage == null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.celebration,
                              size: 60, color: Colors.green),
                          SizedBox(height: 12),
                          Text("No more photos 🎉",
                              style: TextStyle(fontSize: 20)),
                        ],
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: SwipeablePhotoCard(
                          image: currentImage,
                          onSwipeLeft: () => _scheduleForDeletion(currentImage),
                          onSwipeRight: () => _keepImage(currentImage),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: currentImage == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 50, top: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildFAB(
                      icon: Icons.delete_outline,
                      color: Colors.red,
                      onPressed: () => _scheduleForDeletion(currentImage)),
                  _buildFAB(
                      icon: Icons.check_circle_outline,
                      color: Colors.green,
                      onPressed: () => _keepImage(currentImage)),
                  _buildFAB(
                      icon: Icons.undo,
                      color: Colors.orange,
                      onPressed: () {
                        if (pendingDeletions.isNotEmpty) {
                          _undoPendingDeletion(pendingDeletions.last);
                        }
                      }),
                  _buildFAB(
                      icon: Icons.delete,
                      color: Colors.blueGrey,
                      label: "Pending (${pendingDeletions.length})",
                      onPressed: _openPendingDeletions),
                ],
              ),
            ),
    );
  }
}

/// Swipeable photo card
class SwipeablePhotoCard extends StatefulWidget {
  final AssetEntity image;
  final VoidCallback onSwipeLeft; // schedule deletion
  final VoidCallback onSwipeRight; // keep

  const SwipeablePhotoCard({
    super.key,
    required this.image,
    required this.onSwipeLeft,
    required this.onSwipeRight,
  });

  @override
  State<SwipeablePhotoCard> createState() => _SwipeablePhotoCardState();
}

class _SwipeablePhotoCardState extends State<SwipeablePhotoCard> {
  Offset _offset = Offset.zero;

  void _onPanUpdate(DragUpdateDetails details) {
    setState(() {
      _offset += details.delta;
    });
  }

  void _onPanEnd(DragEndDetails details) {
    const threshold = 150;
    if (_offset.dx > threshold) {
      widget.onSwipeRight();
    } else if (_offset.dx < -threshold) {
      widget.onSwipeLeft();
    }
    setState(() => _offset = Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: _offset,
      child: Transform.rotate(
        angle: _offset.dx * 0.002,
        child: GestureDetector(
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          child: PhotoCard(
            image: widget.image,
            onSwipeTrash: widget.onSwipeLeft,
            onSwipeKeep: widget.onSwipeRight,
          ),
        ),
      ),
    );
  }
}

/// Pending deletions screen
class PendingDeletionsScreen extends StatefulWidget {
  final List<PendingDeletion> pendingDeletions;
  final Function(PendingDeletion) onUndo;
  final VoidCallback onApplyDeletion;

  const PendingDeletionsScreen({
    super.key,
    required this.pendingDeletions,
    required this.onApplyDeletion,
    required this.onUndo,
  });

  @override
  State<PendingDeletionsScreen> createState() => _PendingDeletionsScreenState();
}

class _PendingDeletionsScreenState extends State<PendingDeletionsScreen> {
  late Timer _timer;
  late List<Future<Uint8List?>> _thumbnailFutures;

  @override
  void initState() {
    super.initState();

    // create futures once for each pending deletion
    _thumbnailFutures = widget.pendingDeletions
        .map(
            (p) => p.image.thumbnailDataWithSize(const ThumbnailSize(100, 100)))
        .toList();

    // timer to rebuild countdown every second
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Pending Deletions")),
      body: ListView.builder(
        itemCount: widget.pendingDeletions.length,
        itemBuilder: (context, index) {
          final pending = widget.pendingDeletions[index];
          final remaining = pending.deletionTime.difference(DateTime.now());

          return ListTile(
            leading: FutureBuilder<Uint8List?>(
              future: _thumbnailFutures[index], // cached future
              builder: (context, snapshot) {
                if (!snapshot.hasData)
                  return const SizedBox(width: 50, height: 50);
                return Image.memory(
                  snapshot.data!,
                  width: 50,
                  height: 50,
                  fit: BoxFit.cover,
                );
              },
            ),
            title: Text(
              "Deletes in: ${remaining.inMinutes}m ${remaining.inSeconds % 60}s",
            ),
            trailing: IconButton(
              icon: const Icon(Icons.undo, color: Colors.orange),
              onPressed: () => widget.onUndo(pending),
            ),
          );
        },
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16),
        child: ElevatedButton(
          child: const Text("Apply All Deletions Now"),
          onPressed: () {
            widget.onApplyDeletion();
            Navigator.pop(context);
          },
        ),
      ),
    );
  }
}
