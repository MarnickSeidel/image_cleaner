import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../controllers/preferences_controller.dart';
import '../models/cleaner_preferences.dart';
import '../utils/color_extensions.dart';
import '../widgets/album_tile.dart';
import 'cleaner_screen.dart';
import 'statistics_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum MediaTypeFilter { all, images, videos, files }

class _HomeScreenState extends State<HomeScreen> {
  List<AssetPathEntity> allAlbums = [];
  List<AssetPathEntity> imageAlbums = [];
  List<AssetPathEntity> videoAlbums = [];
  List<AssetPathEntity> fileAlbums = [];
  bool _requesting = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  MediaTypeFilter _selectedMediaType = MediaTypeFilter.all;

  @override
  void initState() {
    super.initState();
    _loadAlbums();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAlbums() async {
    if (_requesting) return;
    setState(() => _requesting = true);
    final PermissionState ps = await PhotoManager.requestPermissionExtend();
    if (ps != PermissionState.authorized && ps != PermissionState.limited) {
      await PhotoManager.openSetting();
      setState(() => _requesting = false);
      return;
    }

    // Load all types
    final imageResult = await PhotoManager.getAssetPathList(
      onlyAll: false,
      type: RequestType.image,
    );
    final videoResult = await PhotoManager.getAssetPathList(
      onlyAll: false,
      type: RequestType.video,
    );
    // Load all albums (without type filter) to get files/other types
    final allResult = await PhotoManager.getAssetPathList(
      onlyAll: false,
    );

    // Filter file albums (albums that are not in image or video lists)
    final imageVideoIds = {
      ...imageResult.map((a) => a.id),
      ...videoResult.map((a) => a.id),
    };
    final fileResult =
        allResult.where((album) => !imageVideoIds.contains(album.id)).toList();

    setState(() {
      imageAlbums = imageResult;
      videoAlbums = videoResult;
      fileAlbums = fileResult;
      allAlbums = allResult;
      _requesting = false;
    });
  }

  List<AssetPathEntity> get _filteredAlbums {
    List<AssetPathEntity> filtered;

    // Filter by media type
    switch (_selectedMediaType) {
      case MediaTypeFilter.images:
        filtered = imageAlbums;
        break;
      case MediaTypeFilter.videos:
        filtered = videoAlbums;
        break;
      case MediaTypeFilter.files:
        filtered = fileAlbums;
        break;
      case MediaTypeFilter.all:
        filtered = allAlbums;
        break;
    }

    // Filter by search query
    if (_searchQuery.trim().isEmpty) return filtered;
    final query = _searchQuery.toLowerCase();
    return filtered
        .where((album) => album.name.toLowerCase().contains(query))
        .toList();
  }

  String _goalDescription(String vibe) {
    switch (vibe) {
      case "Story Keeper":
        return "Protect the highlights, trim the noise.";
      case "Zen Archivist":
        return "Slow, mindful swipes to stay present.";
      default:
        return "Fast combos, big storage wins.";
    }
  }

  Future<void> _openModeSheet(
    PreferencesController controller,
    CleanerPreferences prefs,
  ) async {
    // Ensure tempDelay is within valid slider range (10-120)
    double tempDelay = prefs.autoDestructSeconds.toDouble();
    if (tempDelay < 10 || tempDelay > 120) {
      tempDelay = 30.0; // Default to 30 if out of range
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            // Get current preferences inside the modal
            final currentPrefs = controller.preferences;

            Future<void> updateDelay(double value) async {
              setModalState(() {
                tempDelay = value;
              });
              await controller.updateAutoDestructDelay(value.round());
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 24,
                bottom: MediaQuery.of(context).viewInsets.bottom +
                    MediaQuery.of(context).size.height * 0.15 +
                    24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Cleanup style",
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  _modeSheetTile(
                    title: "Auto self-destruct",
                    subtitle:
                        "Trash empties itself after ${_formatDelay(tempDelay)}.",
                    icon: Icons.bolt,
                    selected: prefs.trashMode == TrashMode.autoDestruct,
                    onTap: () async {
                      await controller.updateTrashMode(TrashMode.autoDestruct);
                      setModalState(() {});
                    },
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      Text(
                        "Choose delay (${_formatDelay(tempDelay)})",
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Slider(
                        value: tempDelay,
                        min: 10,
                        max: 120,
                        divisions: 11,
                        label: _formatDelay(tempDelay),
                        onChanged:
                            currentPrefs.trashMode == TrashMode.autoDestruct
                                ? (value) => updateDelay(value)
                                : null,
                      ),
                      if (currentPrefs.trashMode != TrashMode.autoDestruct)
                        const Text(
                          "Enable auto mode to adjust timer",
                          style: TextStyle(color: Colors.black54),
                        ),
                    ],
                  ),
                  _modeSheetTile(
                    title: "Manual review list",
                    subtitle:
                        "Swipe now, delete the whole batch once you're sure.",
                    icon: Icons.fact_check,
                    selected: currentPrefs.trashMode == TrashMode.manualConfirm,
                    onTap: () async {
                      await controller.updateTrashMode(TrashMode.manualConfirm);
                      setModalState(() {});
                    },
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "Swipe Direction",
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  _modeSheetTile(
                    title: currentPrefs.swipeLeftToDelete
                        ? "Swipe left to delete"
                        : "Swipe right to delete",
                    subtitle: currentPrefs.swipeLeftToDelete
                        ? "Right swipe keeps the photo"
                        : "Left swipe keeps the photo",
                    icon: currentPrefs.swipeLeftToDelete
                        ? Icons.swipe_left
                        : Icons.swipe_right,
                    selected: false,
                    onTap: () async {
                      await controller.updateSwipeDirection(
                          !currentPrefs.swipeLeftToDelete);
                      setModalState(() {});
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHero(
    CleanerPreferences prefs, {
    VoidCallback? onTapMode,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0F0C29),
            Color(0xFF302B63),
            Color(0xFF24243E),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Hi ${prefs.displayName} 👋",
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _goalDescription(prefs.vibe),
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _StatBubble(
                label: "Total wins",
                value: prefs.totalCleanedItems.toString(),
                icon: Icons.verified,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const StatisticsScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(width: 12),
              _StatBubble(
                label: "Mode",
                value: prefs.trashMode == TrashMode.autoDestruct
                    ? "Auto ${prefs.autoDestructSeconds}s"
                    : "Manual review",
                icon: Icons.bolt,
                onTap: onTapMode,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _modeSheetTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: Colors.white,
          border: Border.all(
            color: selected ? const Color(0xFF7F7FD5) : Colors.grey[200]!,
            width: selected ? 2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: const Color(0xFF7F7FD5).withAlphaFraction(0.2),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFF7F7FD5).withAlphaFraction(0.15)
                    : Colors.grey[100],
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                color: selected ? const Color(0xFF7F7FD5) : Colors.grey[600],
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color:
                          selected ? const Color(0xFF7F7FD5) : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selected ? const Color(0xFF7F7FD5) : Colors.grey[400],
              size: 24,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: (value) => setState(() => _searchQuery = value),
      decoration: InputDecoration(
        hintText: "Search albums or folders",
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _searchQuery.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        filled: true,
        fillColor: Colors.white,
      ),
    );
  }

  Widget _buildQuickPicks() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildMediaTypeFilter(
            label: "All",
            icon: Icons.grid_view,
            filter: MediaTypeFilter.all,
            isSelected: _selectedMediaType == MediaTypeFilter.all,
          ),
          const SizedBox(width: 10),
          _buildMediaTypeFilter(
            label: "Images",
            icon: Icons.image,
            filter: MediaTypeFilter.images,
            isSelected: _selectedMediaType == MediaTypeFilter.images,
          ),
          const SizedBox(width: 10),
          _buildMediaTypeFilter(
            label: "Videos",
            icon: Icons.video_library,
            filter: MediaTypeFilter.videos,
            isSelected: _selectedMediaType == MediaTypeFilter.videos,
          ),
          const SizedBox(width: 10),
          _buildMediaTypeFilter(
            label: "Files",
            icon: Icons.insert_drive_file,
            filter: MediaTypeFilter.files,
            isSelected: _selectedMediaType == MediaTypeFilter.files,
          ),
        ],
      ),
    );
  }

  Widget _buildMediaTypeFilter({
    required String label,
    required IconData icon,
    required MediaTypeFilter filter,
    required bool isSelected,
  }) {
    return FilterChip(
      label: Text(label),
      avatar: Icon(icon, size: 18),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _selectedMediaType = filter;
          });
        }
      },
      selectedColor: const Color(0xFF7F7FD5).withAlphaFraction(0.2),
      checkmarkColor: const Color(0xFF7F7FD5),
      labelStyle: TextStyle(
        color: isSelected ? const Color(0xFF7F7FD5) : Colors.black87,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
      ),
      side: BorderSide(
        color: isSelected ? const Color(0xFF7F7FD5) : Colors.grey[300]!,
        width: isSelected ? 2 : 1,
      ),
    );
  }

  void _openCleaner(AssetPathEntity album) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CleanerScreen(album: album),
      ),
    );
  }

  Widget _buildAlbumList(List<AssetPathEntity> data) {
    if (data.isEmpty) {
      return Center(
        child: Text(
          _searchQuery.isEmpty
              ? "No albums yet. Try refreshing."
              : "No matches for \"$_searchQuery\"",
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: data.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final album = data[index];
        return AlbumTile(
          album: album,
          color: Colors.primaries[index % Colors.primaries.length],
          onTap: () => _openCleaner(album),
        );
      },
    );
  }

  String _formatDelay(double seconds) {
    if (seconds >= 60) {
      final minutes = (seconds / 60).toStringAsFixed(1);
      return "$minutes min";
    }
    return "${seconds.round()} sec";
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PreferencesController>();
    final prefs = controller.preferences;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("image_cleaner", style: TextStyle(fontSize: 14)),
            Text(
              "Ready when you are",
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            onPressed: () => _openModeSheet(controller, prefs),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: SafeArea(
          bottom: true,
          child: Column(
            children: [
              _buildHero(
                prefs,
                onTapMode: () => _openModeSheet(controller, prefs),
              ),
              const SizedBox(height: 16),
              _buildSearchField(),
              const SizedBox(height: 12),
              _buildQuickPicks(),
              const SizedBox(height: 12),
              Expanded(
                child: _requesting && allAlbums.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : _buildAlbumList(_filteredAlbums),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatBubble extends StatelessWidget {
  const _StatBubble({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white.withAlphaFraction(0.12),
        border: Border.all(color: Colors.white30),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );

    return Expanded(
      child: onTap == null
          ? card
          : InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap,
              child: card,
            ),
    );
  }
}
