import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../controllers/preferences_controller.dart';
import '../models/cleaner_preferences.dart';
import '../utils/color_extensions.dart';
import '../widgets/photo_card.dart';
import '../widgets/file_card.dart';
import '../services/pending_deletions_service.dart';
import '../services/safe_photos_service.dart';

class PendingDeletion {
  final AssetEntity image;
  final DateTime? deletionTime;
  final bool manualReview;
  Timer? deletionTimer;

  PendingDeletion({
    required this.image,
    this.deletionTime,
    this.manualReview = false,
    this.deletionTimer,
  });
}

enum AssetTypeFilter { all, images, videos, screenshots, files }

class CleanerScreen extends StatefulWidget {
  final AssetPathEntity album;
  final AssetTypeFilter? assetTypeFilter;

  const CleanerScreen({
    super.key,
    required this.album,
    this.assetTypeFilter,
  });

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
  double? _autoDelayOverride;
  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  final SafePhotosService _safePhotosService = SafePhotosService();
  final Set<String> _processingAssets = {}; // Track assets being processed
  bool _isNavigating = false; // Guard for back button navigation

  @override
  void initState() {
    super.initState();
    // Initialize services and load photos asynchronously without blocking
    _initializeServicesAndLoad().catchError((error) {
      debugPrint('Error initializing services: $error');
      // Still try to load photos even if service init fails
      _loadNextPage();
    });
    _startAutoDeletionTimer();
    _loadPersistedDeletions();
  }

  Future<void> _initializeServicesAndLoad() async {
    try {
      // Ensure SafePhotosService is initialized before loading photos
      // Since it's a singleton and initialized in main.dart, this should be fast
      await _safePhotosService.init();
    } catch (e) {
      debugPrint('Error initializing SafePhotosService: $e');
      // Continue anyway - the service will work with empty cache
    }
    
    // Filter out any safe photos that might already be in the list
    _filterSafePhotosFromExistingList();
    // Now load the first page with safe photos filtered
    _loadNextPage();
  }

  void _filterSafePhotosFromExistingList() {
    if (images.isEmpty) return;
    
    try {
      final safeIdsSet = _safePhotosService.getAllSafePhotoIds();
      if (safeIdsSet.isEmpty) return;
      
      final beforeCount = images.length;
      final filteredImages = images.where((asset) {
        final isSafe = safeIdsSet.contains(asset.id);
        if (isSafe) {
          debugPrint('Removing safe photo ${asset.id} from existing list');
        }
        return !isSafe;
      }).toList();
      
      final afterCount = filteredImages.length;
      if (beforeCount != afterCount) {
        debugPrint('Filtered ${beforeCount - afterCount} safe photos from existing list');
        if (mounted) {
          setState(() {
            images = filteredImages;
          });
          // If we filtered out all images, load more
          if (images.isEmpty) {
            _loadNextPage();
          }
        }
      }
    } catch (e) {
      debugPrint('Error filtering safe photos from existing list: $e');
      // Continue without filtering if there's an error
    }
  }

  Future<void> _loadPersistedDeletions() async {
    // Load persisted deletions and add them to pending list
    final persistedIds = await _deletionsService.loadPendingDeletions();
    if (persistedIds.isEmpty) return;

    debugPrint(
        'Loading ${persistedIds.length} persisted deletions into pending list');

    // Try to load AssetEntity objects from IDs
    // We need to search through all albums to find the assets
    try {
      // Get all albums to search through
      final allAlbums = await PhotoManager.getAssetPathList(onlyAll: true);
      if (allAlbums.isEmpty) return;

      final allAssetsAlbum = allAlbums.first;

      // Load assets from the "All" album in batches
      final List<AssetEntity> foundAssets = [];
      int start = 0;
      const int batchSize = 200;

      // Create a set for faster lookups
      final persistedIdsSet = persistedIds.toSet();

      while (foundAssets.length < persistedIds.length && start < 50000) {
        final assets = await allAssetsAlbum.getAssetListRange(
          start: start,
          end: start + batchSize,
        );

        if (assets.isEmpty) break;

        // Check if any of these assets match our persisted IDs
        for (final asset in assets) {
          if (persistedIdsSet.contains(asset.id)) {
            foundAssets.add(asset);
            persistedIdsSet.remove(asset.id); // Remove found ID to optimize
            debugPrint('Found persisted asset: ${asset.id}');

            // If we found all assets, break early
            if (persistedIdsSet.isEmpty) break;
          }
        }

        // If we found all assets, break early
        if (persistedIdsSet.isEmpty) break;

        start += batchSize;
      }

      // Add found assets to pending deletions list
      if (foundAssets.isNotEmpty && mounted) {
        final foundIdsSet = foundAssets.map((a) => a.id).toSet();
        setState(() {
          // Remove assets from images list if they're in trash
          images.removeWhere((img) => foundIdsSet.contains(img.id));

          // Add to pending deletions list
          for (final asset in foundAssets) {
            // Check if it's not already in pendingDeletions
            if (!pendingDeletions.any((p) => p.image.id == asset.id)) {
              pendingDeletions.add(
                PendingDeletion(
                  image: asset,
                  manualReview:
                      true, // All persisted deletions are treated as manual
                ),
              );
            }
          }
        });
        debugPrint(
            'Added ${foundAssets.length} persisted deletions to pending list');
        debugPrint('Removed items from images list that are already in trash');
      }
    } catch (e) {
      debugPrint('Error loading persisted deletions: $e');
    }
  }

  @override
  void dispose() {
    deletionTimer?.cancel();
    super.dispose();
  }

  void _startAutoDeletionTimer() {
    // This periodic timer is for cleanup - actual deletion happens via individual timers
    // We keep this for UI cleanup of expired items that might have been processed
    deletionTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      final now = DateTime.now();
      setState(() {
        // Remove items that have passed their deletion time (should already be deleted by their timers)
        pendingDeletions.removeWhere(
          (d) =>
              !d.manualReview &&
              d.deletionTime != null &&
              now.isAfter(d.deletionTime!),
        );
      });
    });
  }

  Future<void> _loadNextPage() async {
    final newAssets =
        await widget.album.getAssetListPaged(page: currentPage, size: pageSize);

    // Filter assets by type if filter is specified
    List<AssetEntity> filteredAssets = newAssets;
    if (widget.assetTypeFilter != null &&
        widget.assetTypeFilter != AssetTypeFilter.all) {
      filteredAssets = newAssets.where((asset) {
        switch (widget.assetTypeFilter!) {
          case AssetTypeFilter.images:
            return asset.type == AssetType.image;
          case AssetTypeFilter.videos:
            return asset.type == AssetType.video;
          case AssetTypeFilter.screenshots:
            // Check if asset is in screenshots album or has screenshot in name
            final albumName = widget.album.name.toLowerCase();
            return asset.type == AssetType.image &&
                (albumName.contains('screenshot') ||
                    asset.title?.toLowerCase().contains('screenshot') == true ||
                    asset.relativePath?.toLowerCase().contains('screenshot') ==
                        true);
          case AssetTypeFilter.files:
            return asset.type == AssetType.other ||
                asset.type == AssetType.audio;
          default:
            return true;
        }
      }).toList();
    }

    // Filter out assets that are already in trash (persistent storage)
    final persistedIds = await _deletionsService.loadPendingDeletions();
    if (persistedIds.isNotEmpty) {
      final persistedIdsSet = persistedIds.toSet();
      filteredAssets = filteredAssets.where((asset) {
        final isInTrash = persistedIdsSet.contains(asset.id);
        if (isInTrash) {
          debugPrint('Filtering out asset ${asset.id} - already in trash');
        }
        return !isInTrash;
      }).toList();
    }

    // Filter out assets that are marked as safe
    final safeIdsSet = _safePhotosService.getAllSafePhotoIds();
    debugPrint('Checking ${filteredAssets.length} assets against ${safeIdsSet.length} safe photos');
    if (safeIdsSet.isNotEmpty) {
      final beforeCount = filteredAssets.length;
      filteredAssets = filteredAssets.where((asset) {
        final isSafe = safeIdsSet.contains(asset.id);
        if (isSafe) {
          debugPrint('Filtering out asset ${asset.id} - marked as safe');
        }
        return !isSafe;
      }).toList();
      final afterCount = filteredAssets.length;
      debugPrint('Filtered ${beforeCount - afterCount} safe photos from ${beforeCount} assets');
    }

    setState(() {
      images.addAll(filteredAssets);
      currentPage++;
    });
  }

  Future<void> _handleTrash(AssetEntity image) async {
    // Prevent duplicate calls for the same asset
    if (_processingAssets.contains(image.id)) {
      debugPrint('Already processing ${image.id}, skipping');
      return;
    }

    if (!mounted) {
      debugPrint('Widget not mounted, returning');
      return;
    }

    setState(() {
      _processingAssets.add(image.id);
    });

    try {
      final controller = context.read<PreferencesController>();
      final prefs = controller.preferences;
      debugPrint('Current trash mode: ${prefs.trashMode}');
      if (prefs.trashMode == TrashMode.manualConfirm) {
        debugPrint('Adding to manual review');
        await _queueManualReview(image);
        if (mounted) {
          await controller.incrementCleanedItems();
        }
        return;
      }

      final delay = Duration(seconds: prefs.autoDestructSeconds);
      debugPrint('Scheduling for deletion with delay: $delay');
      await _scheduleForDeletion(image, delay: delay);
      if (mounted) {
        await controller.incrementCleanedItems();
      }
    } catch (e, stackTrace) {
      debugPrint('Error in _handleTrash: $e');
      debugPrint('Stack trace: $stackTrace');
    } finally {
      if (mounted) {
        setState(() {
          _processingAssets.remove(image.id);
        });
      }
    }
  }

  Future<void> _queueManualReview(AssetEntity image) async {
    try {
      debugPrint('_queueManualReview called for image: ${image.id}');

      // Save to persistent storage instead of deleting immediately
      try {
        final assetId = image.id.toString();
        debugPrint(
            'Adding asset ID to storage: $assetId (type: ${assetId.runtimeType})');
        await _deletionsService.addPendingDeletion(assetId);
        debugPrint('Successfully added $assetId to persistent storage');

        // Verify it was saved
        final saved = await _deletionsService.loadPendingDeletions();
        debugPrint('Current saved deletions count: ${saved.length}');
        if (saved.contains(assetId)) {
          debugPrint('Confirmed: $assetId is in saved deletions');
        } else {
          debugPrint('WARNING: $assetId was NOT found in saved deletions!');
        }
      } catch (e, stackTrace) {
        debugPrint('Error adding to persistent storage: $e');
        debugPrint('Stack trace: $stackTrace');
      }

      final file = await image.file;
      final controller = context.read<PreferencesController>();
      if (file != null) {
        final bytes = file.lengthSync().toDouble();
        setState(() {
          totalSavedBytes += bytes;
        });
        await controller.addSavedBytes(bytes);
      }

      if (mounted) {
        setState(() {
          images.remove(image);
          pendingDeletions.add(
            PendingDeletion(
              image: image,
              manualReview: true,
            ),
          );
        });
        debugPrint(
            'Added to pendingDeletions. Total pending: ${pendingDeletions.length}');
      }

      if (images.length < 5) _loadNextPage();
    } catch (e) {
      debugPrint('Error in _queueManualReview: $e');
    }
  }

  Future<void> _scheduleForDeletion(AssetEntity image,
      {Duration delay = const Duration(seconds: 30)}) async {
    try {
      final file = await image.file;
      final controller = context.read<PreferencesController>();
      if (file != null) {
        final bytes = file.lengthSync().toDouble();
        setState(() {
          totalSavedBytes += bytes;
        });
        await controller.addSavedBytes(bytes);
      }

      final pending = PendingDeletion(
        image: image,
        deletionTime: DateTime.now().add(delay),
      );

      // Save to persistent storage instead of deleting immediately
      try {
        final assetId = image.id.toString();
        debugPrint(
            'Adding asset ID to storage: $assetId (type: ${assetId.runtimeType})');
        await _deletionsService.addPendingDeletion(assetId);
        debugPrint('Successfully added $assetId to persistent storage');

        // Verify it was saved
        final saved = await _deletionsService.loadPendingDeletions();
        debugPrint('Current saved deletions count: ${saved.length}');
        if (saved.contains(assetId)) {
          debugPrint('Confirmed: $assetId is in saved deletions');
        } else {
          debugPrint('WARNING: $assetId was NOT found in saved deletions!');
        }
      } catch (e, stackTrace) {
        debugPrint('Error adding to persistent storage: $e');
        debugPrint('Stack trace: $stackTrace');
      }

      // Auto self-destruct: Actually delete from device when timer expires
      pending.deletionTimer = Timer(delay, () async {
        try {
          debugPrint(
              'Auto self-destruct timer expired for asset: ${pending.image.id}');

          // Check permission before deleting
          final PermissionState ps =
              await PhotoManager.requestPermissionExtend();
          if (ps != PermissionState.authorized &&
              ps != PermissionState.limited) {
            debugPrint(
                'Permission denied for auto self-destruct - item will be deleted on next app start');
            // Item stays in persistent storage - will be deleted on next app start
            if (mounted) {
              setState(() {
                pendingDeletions.remove(pending);
              });
            }
            return;
          }

          // Actually delete from device
          await PhotoManager.editor.deleteWithIds([pending.image.id]);
          debugPrint(
              'Successfully deleted asset ${pending.image.id} via auto self-destruct');

          // Remove from persistent storage since it's now deleted
          await _deletionsService
              .removePendingDeletion(pending.image.id.toString());

          // Remove from UI
          if (mounted) {
            setState(() {
              pendingDeletions.remove(pending);
            });
          }
        } catch (e, stackTrace) {
          debugPrint('Error in auto self-destruct deletion: $e');
          debugPrint('Stack trace: $stackTrace');

          // If deletion fails, item stays in persistent storage for next app start
          // This ensures no data loss if permission is denied
          // Remove from UI anyway to avoid showing expired items
          if (mounted) {
            setState(() {
              pendingDeletions.remove(pending);
            });
          }
        }
      });

      if (mounted) {
        setState(() {
          images.remove(image);
          pendingDeletions.add(pending);
        });
      }

      if (images.length < 5) _loadNextPage();
    } catch (e) {
      debugPrint('Error in _scheduleForDeletion: $e');
    }
  }

  Future<void> _keepImage(AssetEntity image) async {
    // Mark photo as safe in persistent storage
    await _safePhotosService.markPhotoAsSafe(
      photoId: image.id,
      groupId: widget.album.name, // Use album name as group ID
    );
    debugPrint('Marked photo ${image.id} as safe in album ${widget.album.name}');

    setState(() {
      images.remove(image);
    });
    if (images.length < 5) _loadNextPage();
  }

  void _undoPendingDeletion(PendingDeletion pending) async {
    // cancel scheduled deletion
    pending.deletionTimer?.cancel();

    // Remove from persistent storage
    await _deletionsService.removePendingDeletion(pending.image.id.toString());

    final file = await pending.image.file;
    final controller = context.read<PreferencesController>();
    if (file != null) {
      final bytes = file.lengthSync().toDouble();
      setState(() {
        totalSavedBytes -= bytes;
        if (totalSavedBytes < 0) totalSavedBytes = 0;
      });
      // Subtract from total saved bytes
      await controller.addSavedBytes(-bytes);
    }

    setState(() {
      pendingDeletions.remove(pending);
      images.insert(0, pending.image);
    });
  }

  Future<void> _applyManualDeletion() async {
    final manualItems =
        pendingDeletions.where((pending) => pending.manualReview).toList();
    if (manualItems.isEmpty) return;

    final itemCount = manualItems.length;

    // All items are already saved to persistent storage when swiped
    // They will be deleted on next app start with permission
    // Just remove from UI - actual deletion happens on next app start
    if (!mounted) return;
    setState(() {
      pendingDeletions.removeWhere((pending) => pending.manualReview);
    });

    // Show notification
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("$itemCount item(s) will be deleted on next app start"),
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _applyAutoDeletionNow() async {
    final autoItems =
        pendingDeletions.where((pending) => !pending.manualReview).toList();
    if (autoItems.isEmpty) return;

    for (final pending in autoItems) {
      pending.deletionTimer?.cancel();
    }

    final itemCount = autoItems.length;

    // All items are already saved to persistent storage
    // Just remove from UI - actual deletion happens on next app start
    if (!mounted) return;
    setState(() {
      pendingDeletions.removeWhere((pending) => !pending.manualReview);
    });

    // Show notification
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content:
            Text("$itemCount timed item(s) will be deleted on next app start"),
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'OK',
          textColor: Colors.white,
          onPressed: () {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
          },
        ),
      ),
    );
  }

  void _openPendingDeletions() async {
    // Reload persisted deletions before opening the screen
    await _loadPersistedDeletions();

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PendingDeletionsScreen(
          pendingDeletions: pendingDeletions,
          onApplyManualDeletion: _applyManualDeletion,
          onApplyAutoDeletion: _applyAutoDeletionNow,
          onUndo: _undoPendingDeletion,
        ),
      ),
    ).then((_) {
      // Reload persisted deletions when returning to ensure list is up to date
      if (mounted) {
        _loadPersistedDeletions();
      }
    });
  }

  Widget _buildAutoTimerControl(CleanerPreferences prefs) {
    double value = _autoDelayOverride ?? prefs.autoDestructSeconds.toDouble();
    // Ensure value is within valid slider range (10-120)
    if (value < 10 || value > 120) {
      value = 30.0; // Default to 30 if out of range
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: Colors.white.withAlphaFraction(0.1),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.timelapse, color: Colors.white70),
                const SizedBox(width: 8),
                Text(
                  "Auto delete after ${_formatDelay(value)}",
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            Slider(
              value: value,
              min: 10,
              max: 120,
              divisions: 11,
              label: _formatDelay(value),
              onChanged: (val) => _onAutoDelayChanged(val),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onAutoDelayChanged(double value) async {
    setState(() => _autoDelayOverride = value);
    await context
        .read<PreferencesController>()
        .updateAutoDestructDelay(value.round());
  }

  String _formatDelay(double seconds) {
    if (seconds >= 60) {
      final minutes = seconds / 60;
      final rounded = minutes >= 1 && minutes < 2
          ? minutes.toStringAsFixed(1)
          : minutes.toStringAsFixed(0);
      return "$rounded min";
    }
    return "${seconds.round()} sec";
  }

  Widget _buildEmptyState() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: const [
        Icon(Icons.celebration, size: 64, color: Colors.white),
        SizedBox(height: 12),
        Text(
          "All clean!",
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 6),
        Text(
          "No more photos to swipe through 🎉",
          style: TextStyle(color: Colors.white70),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required Color borderColor,
    required Color iconColor,
    double size = 50,
    VoidCallback? onTap,
    Widget? badge,
    LinearGradient? gradient,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: onTap != null ? () => onTap() : null,
          child: Opacity(
            opacity: onTap != null ? 1.0 : 0.5,
            child: ClipOval(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withAlphaFraction(0.25),
                    border: Border.all(
                      color: borderColor.withAlphaFraction(0.5),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlphaFraction(0.2),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                      BoxShadow(
                        color: borderColor.withAlphaFraction(0.2),
                        blurRadius: 15,
                        offset: const Offset(0, 0),
                      ),
                    ],
                  ),
                  child: Icon(icon, color: iconColor, size: size * 0.45),
                ),
              ),
            ),
          ),
        ),
        if (badge != null)
          Positioned(
            top: -4,
            right: -4,
            child: badge,
          ),
      ],
    );
  }

  Widget _buildCombinedInfoBar() {
    // Get filtered images (excluding safe photos)
    Set<String> safeIdsSet = {};
    try {
      safeIdsSet = _safePhotosService.getAllSafePhotoIds();
    } catch (e) {
      debugPrint('Error getting safe photo IDs in info bar: $e');
    }
    
    final filteredImages = safeIdsSet.isEmpty 
        ? images 
        : images.where((asset) => !safeIdsSet.contains(asset.id)).toList();
    final currentImage = filteredImages.isEmpty ? null : filteredImages.first;
    if (currentImage == null) return const SizedBox.shrink();

    final isFile = currentImage.type == AssetType.other ||
        currentImage.type == AssetType.audio;
    final createdDate = currentImage.createDateTime;
    final savedMB = (totalSavedBytes / (1024 * 1024)).toStringAsFixed(2);
    final percent = (totalSavedBytes / (100 * 1024 * 1024)).clamp(0.0, 1.0);

    String _formatDate(DateTime date) {
      return "${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}/${date.year}";
    }

    String _formatFileSize(int? bytes) {
      if (bytes == null || bytes == 0) return 'Unknown size';
      if (bytes < 1024) return '$bytes B';
      if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
      if (bytes < 1024 * 1024 * 1024)
        return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white.withAlphaFraction(0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withAlphaFraction(0.2),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Photo/File info
              isFile
                  ? FutureBuilder<File?>(
                      future: currentImage.file,
                      builder: (context, snapshot) {
                        final fileSize = snapshot.data?.lengthSync();
                        return Text(
                          "Size: ${_formatFileSize(fileSize)} • Created ${_formatDate(createdDate)}",
                          style: TextStyle(
                            color: Colors.white.withAlphaFraction(0.9),
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        );
                      },
                    )
                  : Text(
                      "Resolution ${currentImage.width}×${currentImage.height} • Captured ${_formatDate(createdDate)}",
                      style: TextStyle(
                        color: Colors.white.withAlphaFraction(0.9),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
              const SizedBox(height: 12),
              // Saved MB info
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withAlphaFraction(0.2),
                    ),
                    child: const Icon(Icons.savings,
                        color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "$savedMB MB reclaimed",
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: percent,
                            minHeight: 4,
                            backgroundColor:
                                Colors.white.withAlphaFraction(0.15),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFF5EFCE8),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSwipeableCard(AssetEntity currentAsset, bool swipeLeftToDelete) {
    // Check if it's a file (other or audio type)
    final isFile = currentAsset.type == AssetType.other ||
        currentAsset.type == AssetType.audio;

    if (isFile) {
      return SwipeableFileCard(
        file: currentAsset,
        onSwipeLeft: swipeLeftToDelete
            ? () {
                final fileToDelete = images.isNotEmpty ? images.first : null;
                if (fileToDelete != null) {
                  _handleTrash(fileToDelete).catchError((error) {
                    debugPrint('Error handling trash: $error');
                  });
                }
              }
            : () {
                final fileToKeep = images.isNotEmpty ? images.first : null;
                if (fileToKeep != null) {
                  _keepImage(fileToKeep).catchError((error) {
                    debugPrint('Error keeping file: $error');
                  });
                }
              },
        onSwipeRight: swipeLeftToDelete
            ? () {
                final fileToKeep = images.isNotEmpty ? images.first : null;
                if (fileToKeep != null) {
                  _keepImage(fileToKeep).catchError((error) {
                    debugPrint('Error keeping file: $error');
                  });
                }
              }
            : () {
                final fileToDelete = images.isNotEmpty ? images.first : null;
                if (fileToDelete != null) {
                  _handleTrash(fileToDelete).catchError((error) {
                    debugPrint('Error handling trash: $error');
                  });
                }
              },
      );
    }

    return SwipeablePhotoCard(
      image: currentAsset,
      onSwipeLeft: swipeLeftToDelete
          ? () {
              final imageToDelete = images.isNotEmpty ? images.first : null;
              if (imageToDelete != null) {
                _handleTrash(imageToDelete).catchError((error) {
                  debugPrint('Error handling trash: $error');
                });
              }
            }
          : () {
              final imageToKeep = images.isNotEmpty ? images.first : null;
              if (imageToKeep != null) {
                _keepImage(imageToKeep).catchError((error) {
                  debugPrint('Error keeping image: $error');
                });
              }
            },
      onSwipeRight: swipeLeftToDelete
          ? () {
              final imageToKeep = images.isNotEmpty ? images.first : null;
              if (imageToKeep != null) {
                _keepImage(imageToKeep).catchError((error) {
                  debugPrint('Error keeping image: $error');
                });
              }
            }
          : () {
              final imageToDelete = images.isNotEmpty ? images.first : null;
              if (imageToDelete != null) {
                _handleTrash(imageToDelete).catchError((error) {
                  debugPrint('Error handling trash: $error');
                });
              }
            },
    );
  }

  Widget _buildFloatingActions(AssetEntity currentImage, TrashMode mode) {
    final manualCount =
        pendingDeletions.where((pending) => pending.manualReview).length;
    final autoCount = pendingDeletions.length - manualCount;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status label above buttons
            if (mode == TrashMode.autoDestruct)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF5EFCE8).withAlphaFraction(0.2),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF5EFCE8).withAlphaFraction(0.4),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      "$autoCount timed photo${autoCount == 1 ? "" : "s"} waiting",
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF45AAF2).withAlphaFraction(0.2),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF45AAF2).withAlphaFraction(0.4),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      "Manual review: $manualCount item${manualCount == 1 ? "" : "s"}",
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            // Buttons container with liquid glass
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlphaFraction(0.2),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withAlphaFraction(0.3),
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildActionButton(
                        icon: Icons.refresh,
                        borderColor: const Color(0xFFFFC371),
                        iconColor: const Color(0xFFFFC371),
                        size: 50,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            const Color(0xFFFFC371).withAlphaFraction(0.35),
                            const Color(0xFFFF8A00).withAlphaFraction(0.25),
                          ],
                        ),
                        onTap: () {
                          if (pendingDeletions.isNotEmpty) {
                            _undoPendingDeletion(pendingDeletions.last);
                          }
                        },
                      ),
                      _buildActionButton(
                        icon: Icons.close,
                        borderColor: const Color(0xFFFF5F6D),
                        iconColor: const Color(0xFFFF5F6D),
                        size: 60,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            const Color(0xFFFF5F6D).withAlphaFraction(0.35),
                            const Color(0xFFFF5F6D).withAlphaFraction(0.25),
                          ],
                        ),
                        onTap: _processingAssets.contains(currentImage.id)
                            ? null // Disable if processing
                            : () => _handleTrash(currentImage),
                      ),
                      _buildActionButton(
                        icon: mode == TrashMode.autoDestruct
                            ? Icons.folder_special
                            : Icons.list_alt,
                        borderColor: const Color(0xFF45AAF2),
                        iconColor: const Color(0xFF45AAF2),
                        size: 50,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            const Color(0xFF45AAF2).withAlphaFraction(0.35),
                            const Color(0xFF2BD2FF).withAlphaFraction(0.25),
                          ],
                        ),
                        onTap: _openPendingDeletions,
                        badge: (mode == TrashMode.autoDestruct
                                    ? autoCount
                                    : manualCount) ==
                                0
                            ? null
                            : Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 3),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF45AAF2),
                                      Color(0xFF2BD2FF),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF45AAF2)
                                          .withAlphaFraction(0.5),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  "${mode == TrashMode.autoDestruct ? autoCount : manualCount}",
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                      ),
                      _buildActionButton(
                        icon: Icons.favorite,
                        borderColor: const Color(0xFF5EFCE8),
                        iconColor: const Color(0xFF5EFCE8),
                        size: 60,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            const Color(0xFF5EFCE8).withAlphaFraction(0.35),
                            const Color(0xFF2BD2FF).withAlphaFraction(0.25),
                          ],
                        ),
                        onTap: () {
                          _keepImage(currentImage).catchError((error) {
                            debugPrint('Error keeping image: $error');
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Filter safe photos from list before getting current image
    // This ensures we never display a safe photo
    // Use try-catch to handle cases where service isn't ready yet
    Set<String> safeIdsSet = {};
    try {
      safeIdsSet = _safePhotosService.getAllSafePhotoIds();
    } catch (e) {
      debugPrint('Error getting safe photo IDs in build: $e');
      // Continue with empty set if there's an error
    }
    
    final filteredImages = safeIdsSet.isEmpty 
        ? images 
        : images.where((asset) => !safeIdsSet.contains(asset.id)).toList();
    
    // Update images list if it changed (but don't call setState during build)
    if (filteredImages.length != images.length && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            images = filteredImages;
          });
          // If we filtered out all images, load more
          if (images.isEmpty) {
            _loadNextPage();
          }
        }
      });
    }
    
    final currentImage = filteredImages.isEmpty ? null : filteredImages.first;
    final prefs = context.watch<PreferencesController>().preferences;
    final swipeLeftToDelete = prefs.swipeLeftToDelete;
    if (prefs.trashMode != TrashMode.autoDestruct &&
        _autoDelayOverride != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _autoDelayOverride = null);
        }
      });
    }

    return PopScope(
      canPop: !_isNavigating,
      onPopInvoked: (didPop) {
        if (!didPop && !_isNavigating) {
          setState(() => _isNavigating = true);
          Navigator.pop(context);
          // Reset navigation state after a short delay
          Future.delayed(const Duration(milliseconds: 300), () {
            if (mounted) {
              setState(() => _isNavigating = false);
            }
          });
        }
      },
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF0F0C29),
                Color(0xFF302B63),
                Color(0xFF24243E),
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                if (prefs.trashMode == TrashMode.autoDestruct)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: _buildAutoTimerControl(prefs),
                  ),
                const SizedBox(height: 8),
                Expanded(
                  child: currentImage == null
                      ? _buildEmptyState()
                      : Stack(
                          children: [
                            // Image takes full space
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: _buildSwipeableCard(
                                currentImage,
                                swipeLeftToDelete,
                              ),
                            ),
                            // Floating info bar overlay at top
                            Positioned(
                              left: 0,
                              right: 0,
                              top: 0,
                              child: SafeArea(
                                bottom: false,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 20, vertical: 16),
                                  child: _buildCombinedInfoBar(),
                                ),
                              ),
                            ),
                            // Floating buttons overlay at bottom
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: _buildFloatingActions(
                                  currentImage, prefs.trashMode),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Swipeable photo card
class SwipeableFileCard extends StatefulWidget {
  final AssetEntity file;
  final VoidCallback onSwipeLeft; // schedule deletion
  final VoidCallback onSwipeRight; // keep

  const SwipeableFileCard({
    super.key,
    required this.file,
    required this.onSwipeLeft,
    required this.onSwipeRight,
  });

  @override
  State<SwipeableFileCard> createState() => _SwipeableFileCardState();
}

class _SwipeableFileCardState extends State<SwipeableFileCard> {
  Offset _offset = Offset.zero;

  void _onPanStart(DragStartDetails details) {
    setState(() {
      _offset = Offset.zero;
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (mounted) {
      setState(() {
        _offset += details.delta;
      });
    }
  }

  void _onPanEnd(DragEndDetails details) {
    const threshold = 150;
    if (_offset.dx > threshold) {
      widget.onSwipeRight();
      setState(() => _offset = Offset.zero);
    } else if (_offset.dx < -threshold) {
      widget.onSwipeLeft();
      setState(() => _offset = Offset.zero);
    } else {
      setState(() => _offset = Offset.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: _onPanStart,
      onPanUpdate: _onPanUpdate,
      onPanEnd: _onPanEnd,
      behavior: HitTestBehavior.opaque,
      child: Transform.translate(
        offset: _offset,
        child: Transform.rotate(
          angle: _offset.dx * 0.002,
          child: Builder(
            builder: (context) {
              final prefs = context.watch<PreferencesController>().preferences;
              final swipeLeftToDelete = prefs.swipeLeftToDelete;
              return FileCard(
                file: widget.file,
                onSwipeTrash: swipeLeftToDelete
                    ? widget.onSwipeLeft
                    : widget.onSwipeRight,
                onSwipeKeep: swipeLeftToDelete
                    ? widget.onSwipeRight
                    : widget.onSwipeLeft,
                disableGestures: true,
                externalOffset: _offset,
                swipeLeftToDelete: swipeLeftToDelete,
              );
            },
          ),
        ),
      ),
    );
  }
}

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

  void _onPanStart(DragStartDetails details) {
    // Reset offset when starting a new gesture
    debugPrint('Pan started');
    setState(() {
      _offset = Offset.zero;
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (mounted) {
      setState(() {
        _offset += details.delta;
      });
    }
  }

  void _onPanEnd(DragEndDetails details) {
    const threshold = 150;
    debugPrint('Pan ended: offset.dx = ${_offset.dx}, threshold = $threshold');
    if (_offset.dx > threshold) {
      debugPrint('Swipe right detected - calling onSwipeRight');
      widget.onSwipeRight();
      setState(() => _offset = Offset.zero);
    } else if (_offset.dx < -threshold) {
      debugPrint('Swipe left detected - calling onSwipeLeft');
      widget.onSwipeLeft();
      setState(() => _offset = Offset.zero);
    } else {
      // Snap back if threshold not met
      debugPrint('Swipe threshold not met, snapping back');
      setState(() => _offset = Offset.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: _onPanStart,
      onPanUpdate: _onPanUpdate,
      onPanEnd: _onPanEnd,
      behavior: HitTestBehavior.opaque,
      child: Transform.translate(
        offset: _offset,
        child: Transform.rotate(
          angle: _offset.dx * 0.002,
          child: Builder(
            builder: (context) {
              final prefs = context.watch<PreferencesController>().preferences;
              final swipeLeftToDelete = prefs.swipeLeftToDelete;
              return PhotoCard(
                image: widget.image,
                onSwipeTrash: swipeLeftToDelete
                    ? widget.onSwipeLeft
                    : widget.onSwipeRight,
                onSwipeKeep: swipeLeftToDelete
                    ? widget.onSwipeRight
                    : widget.onSwipeLeft,
                disableGestures: true,
                externalOffset: _offset,
                swipeLeftToDelete: swipeLeftToDelete,
              );
            },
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
  final Future<void> Function() onApplyManualDeletion;
  final Future<void> Function() onApplyAutoDeletion;

  const PendingDeletionsScreen({
    super.key,
    required this.pendingDeletions,
    required this.onApplyManualDeletion,
    required this.onApplyAutoDeletion,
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
    final manualCount =
        widget.pendingDeletions.where((p) => p.manualReview).length;
    final autoCount =
        widget.pendingDeletions.where((p) => !p.manualReview).length;

    return Scaffold(
      appBar: AppBar(title: const Text("Pending Deletions")),
      body: widget.pendingDeletions.isEmpty
          ? const Center(child: Text("Nothing waiting right now."))
          : ListView.builder(
              itemCount: widget.pendingDeletions.length,
              itemBuilder: (context, index) {
                final pending = widget.pendingDeletions[index];
                final isManual = pending.manualReview;
                final remaining = pending.deletionTime == null
                    ? Duration.zero
                    : pending.deletionTime!.difference(DateTime.now());
                final safeRemaining =
                    remaining.isNegative ? Duration.zero : remaining;

                return ListTile(
                  leading: FutureBuilder<Uint8List?>(
                    future: _thumbnailFutures[index], // cached future
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const SizedBox(width: 50, height: 50);
                      }
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          snapshot.data!,
                          width: 50,
                          height: 50,
                          fit: BoxFit.cover,
                        ),
                      );
                    },
                  ),
                  title: Text(
                    isManual
                        ? "Waiting for manual confirm"
                        : "Deletes in: ${safeRemaining.inMinutes}m ${safeRemaining.inSeconds % 60}s",
                  ),
                  subtitle: Text(
                    pending.image.title ?? "Untitled",
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.undo, color: Colors.orange),
                    onPressed: () => widget.onUndo(pending),
                  ),
                );
              },
            ),
      bottomNavigationBar: (manualCount == 0 && autoCount == 0)
          ? null
          : SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (manualCount > 0)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () async {
                            await widget.onApplyManualDeletion();
                            if (!context.mounted) return;
                            Navigator.pop(context);
                          },
                          child: Text("Delete $manualCount selected"),
                        ),
                      ),
                    if (manualCount > 0 && autoCount > 0)
                      const SizedBox(height: 12),
                    if (autoCount > 0)
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () async {
                            await widget.onApplyAutoDeletion();
                            if (!context.mounted) return;
                            Navigator.pop(context);
                          },
                          child: Text("Empty auto queue ($autoCount)"),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
