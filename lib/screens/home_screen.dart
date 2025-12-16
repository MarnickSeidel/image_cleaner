import 'dart:async';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../controllers/preferences_controller.dart';
import '../models/cleaner_preferences.dart';
import '../modules/home/home_controller.dart';
import '../modules/home/home_types.dart';
import '../modules/trash/trash_screen.dart';
import '../utils/color_extensions.dart';
import '../widgets/album_tile.dart';
import 'cleaner_screen.dart' show CleanerScreen, AssetTypeFilter;
import 'smart_clean_screen.dart';
import 'statistics_screen.dart';
import 'top10_biggest_files_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => HomeController()..init(),
      child: const _HomeView(),
    );
  }
}

class _HomeView extends StatefulWidget {
  const _HomeView();

  @override
  State<_HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<_HomeView> {
  int _refreshKey = 0;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<HomeController>();
    final prefsController = context.watch<PreferencesController>();
    final prefs = prefsController.preferences;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: _buildAppBar(context, controller, prefsController),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: SafeArea(
          bottom: true,
          child: Column(
            children: [
              _buildHero(
                context,
                prefs,
                onTapMode: () =>
                    _openModeSheet(context, prefsController, prefs),
              ),
              const SizedBox(height: 16),
              _buildSearchField(controller),
              const SizedBox(height: 12),
              _buildQuickPicks(controller, context),
              const SizedBox(height: 12),
              Expanded(
                child: controller.isLoading && controller.allAlbums.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : _buildAlbumList(
                        controller.filteredAlbums,
                        controller,
                        context,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  AppBar _buildAppBar(
    BuildContext context,
    HomeController controller,
    PreferencesController prefsController,
  ) {
    final prefs = prefsController.preferences;

    return AppBar(
      title: Image.asset(
        'assets/images/image.png',
        height: 32,
        fit: BoxFit.contain,
      ),
      actions: [
        IconButton(
          icon: Stack(
            children: [
              const Icon(Icons.delete_outline),
              FutureBuilder<int>(
                future: controller.pendingDeletionCount(),
                builder: (context, snapshot) {
                  final count = snapshot.data ?? 0;
                  if (count == 0) return const SizedBox.shrink();
                  return Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      child: Text(
                        count > 99 ? '99+' : count.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          onPressed: controller.isOpeningTrash
              ? null
              : () async {
                  controller.setOpeningTrash(true);
                  try {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const TrashScreen(),
                      ),
                    );
                  } finally {
                    controller.setOpeningTrash(false);
                  }
                },
          tooltip: 'Trash',
        ),
        IconButton(
          icon: const Icon(Icons.tune),
          onPressed: () => _openModeSheet(context, prefsController, prefs),
        ),
      ],
    );
  }

  void _openSmartClean(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SmartCleanScreen(),
      ),
    );
  }

  void _openTop10BiggestFiles(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const Top10BiggestFilesScreen(),
      ),
    );
  }

  Future<void> _openModeSheet(
    BuildContext context,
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
                    title: "Auto self delete",
                    subtitle:
                        "Trash empties itself after ${_formatDelay(tempDelay)}.",
                    icon: Icons.bolt,
                    selected: currentPrefs.trashMode == TrashMode.autoDestruct,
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
    BuildContext context,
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
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _StatBubble(
                  label: _formatBytes(prefs.totalSavedBytes),
                  value: "${prefs.totalCleanedItems} items removed",
                  icon: Icons.verified,
                  subtitle: "See more →",
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const StatisticsScreen(),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              _SmartCleanButton(
                onTap: () => _openSmartClean(context),
              ),
              const SizedBox(width: 12),
              _Top10BiggestFilesButton(
                onTap: () => _openTop10BiggestFiles(context),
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

  Widget _buildSearchField(HomeController controller) {
    return TextField(
      controller: controller.searchController,
      decoration: InputDecoration(
        hintText: "Search albums or folders",
        prefixIcon: const Icon(Icons.search),
        suffixIcon: controller.searchQuery.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close),
                onPressed: controller.clearSearch,
              ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        filled: true,
        fillColor: Colors.white,
      ),
    );
  }

  Widget _buildQuickPicks(HomeController controller, BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildMediaTypeFilter(
            label: "All",
            icon: Icons.grid_view,
            filter: MediaTypeFilter.all,
            isSelected: controller.selectedMediaType == MediaTypeFilter.all,
            onSelected: () => controller.selectFilter(MediaTypeFilter.all),
          ),
          const SizedBox(width: 10),
          _buildMediaTypeFilter(
            label: "Images",
            icon: Icons.image,
            filter: MediaTypeFilter.images,
            isSelected: controller.selectedMediaType == MediaTypeFilter.images,
            onSelected: () => controller.selectFilter(MediaTypeFilter.images),
          ),
          const SizedBox(width: 10),
          _buildMediaTypeFilter(
            label: "Videos",
            icon: Icons.video_library,
            filter: MediaTypeFilter.videos,
            isSelected: controller.selectedMediaType == MediaTypeFilter.videos,
            onSelected: () => controller.selectFilter(MediaTypeFilter.videos),
          ),
          const SizedBox(width: 10),
          _buildMediaTypeFilter(
            label: "Screenshots",
            icon: Icons.camera_alt,
            filter: MediaTypeFilter.screenshots,
            isSelected:
                controller.selectedMediaType == MediaTypeFilter.screenshots,
            onSelected: () =>
                controller.selectFilter(MediaTypeFilter.screenshots),
          ),
          const SizedBox(width: 10),
          _buildMediaTypeFilter(
            label: "Files",
            icon: Icons.insert_drive_file,
            filter: MediaTypeFilter.files,
            isSelected: controller.selectedMediaType == MediaTypeFilter.files,
            onSelected: () => controller.selectFilter(MediaTypeFilter.files),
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
    required VoidCallback onSelected,
  }) {
    return FilterChip(
      label: Text(label),
      avatar: Icon(icon, size: 18),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) onSelected();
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

  Future<void> _openCleaner(
    BuildContext context,
    HomeController controller,
    AssetPathEntity album,
  ) async {
    AssetTypeFilter? filter;
    switch (controller.selectedMediaType) {
      case MediaTypeFilter.images:
        filter = AssetTypeFilter.images;
        break;
      case MediaTypeFilter.videos:
        filter = AssetTypeFilter.videos;
        break;
      case MediaTypeFilter.screenshots:
        filter = AssetTypeFilter.screenshots;
        break;
      case MediaTypeFilter.files:
        filter = AssetTypeFilter.files;
        break;
      default:
        filter = null;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CleanerScreen(
          album: album,
          assetTypeFilter: filter,
        ),
      ),
    );

    // If we returned from cleaner screen, refresh the album list to update thumbnails
    if (mounted) {
      setState(() {
        _refreshKey++; // Force AlbumTile widgets to rebuild with new previews
      });
    }
  }

  Widget _buildAlbumList(
    List<AssetPathEntity> data,
    HomeController controller,
    BuildContext context,
  ) {
    // Show album list filtered by selected media type
    if (data.isEmpty) {
      return Center(
        child: Text(
          controller.searchQuery.isEmpty
              ? "No albums yet. Try refreshing."
              : "No matches for \"${controller.searchQuery}\"",
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      );
    }

    // Determine what type to count based on the selected filter
    AssetType? countType;
    switch (controller.selectedMediaType) {
      case MediaTypeFilter.videos:
        countType = AssetType.video;
        break;
      case MediaTypeFilter.images:
        countType = AssetType.image;
        break;
      case MediaTypeFilter.screenshots:
        // Screenshots are images, so count only images
        countType = AssetType.image;
        break;
      case MediaTypeFilter.files:
        // Files can be other or audio types, but for counting we'll count all
        // since fileAlbums might contain mixed content
        countType = null;
        break;
      default:
        countType = null; // Count all for "all"
    }

    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: data.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final album = data[index];
        return AlbumTile(
          key: ValueKey(
              '${album.id}_${countType}_${controller.selectedMediaType}_${_refreshKey}'),
          album: album,
          color: Colors.primaries[index % Colors.primaries.length],
          onTap: () => _openCleaner(context, controller, album),
          countType: countType,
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

  String _formatBytes(double bytes) {
    if (bytes < 1024 * 1024) {
      return "${(bytes / 1024).toStringAsFixed(1)} KB";
    } else if (bytes < 1024 * 1024 * 1024) {
      return "${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB";
    } else {
      return "${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB";
    }
  }
}

class _StatBubble extends StatelessWidget {
  const _StatBubble({
    required this.label,
    required this.value,
    required this.icon,
    this.subtitle,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? subtitle;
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
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: TextStyle(
                color: Colors.white.withAlphaFraction(0.8),
                fontSize: 12,
              ),
            ),
          ],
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

class _SmartCleanButton extends StatelessWidget {
  const _SmartCleanButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: 100,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            colors: [
              Color(0xFF7F7FD5),
              Color(0xFF66A6FF),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF66A6FF).withOpacity(0.35),
              blurRadius: 16,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Icon(Icons.auto_awesome, color: Colors.white, size: 22),
            SizedBox(height: 8),
            Text(
              "Smart\nClean",
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
            SizedBox(height: 6),
            Text(
              "Find dupes",
              style: TextStyle(
                color: Colors.white70,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Top10BiggestFilesButton extends StatelessWidget {
  const _Top10BiggestFilesButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: 100,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            colors: [
              Color(0xFFFF6B6B),
              Color(0xFFFF8E53),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFFF8E53).withOpacity(0.35),
              blurRadius: 16,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Icon(Icons.folder_zip, color: Colors.white, size: 22),
            SizedBox(height: 8),
            Text(
              "Top 10\nFiles",
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
            SizedBox(height: 6),
            Text(
              "Biggest",
              style: TextStyle(
                color: Colors.white70,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
