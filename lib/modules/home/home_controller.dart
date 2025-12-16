import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../services/pending_deletions_service.dart';
import 'home_types.dart';

class HomeController extends ChangeNotifier {
  HomeController() {
    _searchController.addListener(_handleSearchChanged);
  }

  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  final TextEditingController _searchController = TextEditingController();

  AssetPathEntity? allAssetsAlbum;
  AssetPathEntity? screenshotsAlbum;
  List<AssetPathEntity> allAlbums = [];
  List<AssetPathEntity> imageAlbums = [];
  List<AssetPathEntity> videoAlbums = [];
  List<AssetPathEntity> fileAlbums = [];

  bool _isLoading = false;
  bool _isOpeningTrash = false;
  String _searchQuery = '';
  MediaTypeFilter _selectedMediaType = MediaTypeFilter.all;

  TextEditingController get searchController => _searchController;
  bool get isLoading => _isLoading;
  bool get isOpeningTrash => _isOpeningTrash;
  MediaTypeFilter get selectedMediaType => _selectedMediaType;
  String get searchQuery => _searchQuery;

  List<AssetPathEntity> get filteredAlbums {
    List<AssetPathEntity> filtered;
    switch (_selectedMediaType) {
      case MediaTypeFilter.images:
        filtered = imageAlbums;
        break;
      case MediaTypeFilter.videos:
        filtered = videoAlbums;
        break;
      case MediaTypeFilter.screenshots:
        filtered = screenshotsAlbum != null ? [screenshotsAlbum!] : [];
        break;
      case MediaTypeFilter.files:
        filtered = fileAlbums;
        break;
      case MediaTypeFilter.all:
        filtered = allAlbums;
        break;
    }

    if (_searchQuery.trim().isEmpty) return filtered;
    final query = _searchQuery.toLowerCase();
    return filtered
        .where((album) => album.name.toLowerCase().contains(query))
        .toList();
  }

  Future<void> init() async {
    await loadAlbums();
  }
  
  void refresh() {
    notifyListeners();
  }

  Future<void> loadAlbums() async {
    if (_isLoading) return;
    _setLoading(true);
    final PermissionState ps = await PhotoManager.requestPermissionExtend();
    if (ps != PermissionState.authorized && ps != PermissionState.limited) {
      await PhotoManager.openSetting();
      _setLoading(false);
      return;
    }

    AssetPathEntity? allVideosAlbum;
    try {
      final videoAllAlbums = await PhotoManager.getAssetPathList(
        onlyAll: true,
        type: RequestType.video,
      );
      if (videoAllAlbums.isNotEmpty) {
        allVideosAlbum = videoAllAlbums.first;
      }
    } catch (e) {
      debugPrint('Error loading All Videos album: $e');
    }

    List<AssetPathEntity> allAlbumsList = [];
    try {
      allAlbumsList = await PhotoManager.getAssetPathList(onlyAll: false);
    } catch (e) {
      debugPrint('Error loading all albums: $e');
      try {
        allAlbumsList = await PhotoManager.getAssetPathList(
          onlyAll: false,
          type: RequestType.image,
        );
      } catch (e2) {
        debugPrint('Error loading image albums: $e2');
      }
    }

    final List<AssetPathEntity> imageAlbumsList = [];
    final List<AssetPathEntity> videoAlbumsList = [];
    final List<AssetPathEntity> fileAlbumsList = [];
    final Set<String> processedIds = {};

    if (allVideosAlbum != null) {
      videoAlbumsList.add(allVideosAlbum);
    }

    for (final album in allAlbumsList) {
      if (processedIds.contains(album.id)) continue;
      processedIds.add(album.id);

      try {
        final isCameraAlbum = album.name.toLowerCase().contains('camera') ||
            album.name.toLowerCase().contains('dcim');
        final sampleSize = isCameraAlbum ? 100 : 30;
        final sampleAssets =
            await album.getAssetListRange(start: 0, end: sampleSize);
        if (sampleAssets.isEmpty) continue;

        final hasImages =
            sampleAssets.any((asset) => asset.type == AssetType.image);
        final hasVideos =
            sampleAssets.any((asset) => asset.type == AssetType.video);
        final hasOther = sampleAssets.any((asset) =>
            asset.type == AssetType.other || asset.type == AssetType.audio);

        if (hasImages) {
          imageAlbumsList.add(album);
        }
        if (hasVideos) {
          videoAlbumsList.add(album);
        }
        if (hasOther) {
          final fileCount = sampleAssets
              .where((asset) =>
                  asset.type == AssetType.other ||
                  asset.type == AssetType.audio)
              .length;
          final totalSample = sampleAssets.length;
          if (fileCount > totalSample * 0.5 ||
              (!hasImages && !hasVideos && hasOther)) {
            if (!fileAlbumsList.any((a) => a.id == album.id)) {
              fileAlbumsList.add(album);
            }
          }
        }
      } catch (e) {
        debugPrint('Error checking album ${album.name}: $e');
        imageAlbumsList.add(album);
      }
    }

    final combinedAlbums = List<AssetPathEntity>.from(allAlbumsList);

    try {
      final audioAlbums = await PhotoManager.getAssetPathList(
        onlyAll: false,
        type: RequestType.audio,
      );
      for (final album in audioAlbums) {
        if (!processedIds.contains(album.id)) {
          fileAlbumsList.add(album);
          processedIds.add(album.id);
        }
      }

      final allAudioAlbums = await PhotoManager.getAssetPathList(
        onlyAll: true,
        type: RequestType.audio,
      );
      if (allAudioAlbums.isNotEmpty) {
        final allAudioAlbum = allAudioAlbums.first;
        if (!fileAlbumsList.any((a) => a.id == allAudioAlbum.id)) {
          fileAlbumsList.insert(0, allAudioAlbum);
        }
      }
    } catch (e) {
      debugPrint('Error loading file/audio albums: $e');
    }

    for (final album in allAlbumsList) {
      final albumNameLower = album.name.toLowerCase();
      if ((albumNameLower.contains('download') ||
              albumNameLower.contains('document') ||
              albumNameLower.contains('file')) &&
          !processedIds.contains(album.id)) {
        try {
          final sampleAssets = await album.getAssetListRange(start: 0, end: 20);
          if (sampleAssets.isNotEmpty) {
            final hasFiles = sampleAssets.any((asset) =>
                asset.type == AssetType.other ||
                asset.type == AssetType.audio);
            if (hasFiles && !fileAlbumsList.any((a) => a.id == album.id)) {
              fileAlbumsList.add(album);
            }
          }
        } catch (e) {
          debugPrint('Error checking album ${album.name} for files: $e');
        }
      }
    }

    try {
      final videoAllAlbums = await PhotoManager.getAssetPathList(
        onlyAll: true,
        type: RequestType.video,
      );
      if (videoAllAlbums.isNotEmpty) {
        final allVideos = videoAllAlbums.first;
        videoAlbumsList
          ..clear()
          ..add(allVideos);
        if (!combinedAlbums.any((a) => a.id == allVideos.id)) {
          combinedAlbums.add(allVideos);
        }
      }
    } catch (e) {
      debugPrint('Error loading All Videos album: $e');
    }

    AssetPathEntity? allAssets;
    try {
      final imageAll = await PhotoManager.getAssetPathList(
        onlyAll: true,
        type: RequestType.image,
      );
      if (imageAll.isNotEmpty) {
        allAssets = imageAll.first;
      }
    } catch (e) {
      debugPrint('Error loading image All album: $e');
    }

    if (allAssets == null) {
      try {
        final allAlbumsList =
            await PhotoManager.getAssetPathList(onlyAll: true);
        if (allAlbumsList.isNotEmpty) {
          allAssets = allAlbumsList.first;
        }
      } catch (e) {
        debugPrint('Error loading All album without type: $e');
      }
    }

    if (allAssets == null && combinedAlbums.isNotEmpty) {
      allAssets = combinedAlbums.first;
    }

    AssetPathEntity? screenshots;
    for (final album in combinedAlbums) {
      if (album.name.toLowerCase().contains('screenshot')) {
        screenshots = album;
        break;
      }
    }

    allAlbums = combinedAlbums;
    imageAlbums = imageAlbumsList;
    videoAlbums = videoAlbumsList;
    fileAlbums = fileAlbumsList;
    allAssetsAlbum = allAssets;
    screenshotsAlbum = screenshots;

    _setLoading(false);
  }

  void selectFilter(MediaTypeFilter filter) {
    if (_selectedMediaType == filter) return;
    _selectedMediaType = filter;
    notifyListeners();
  }

  void clearSearch() {
    if (_searchController.text.isEmpty) return;
    _searchController.clear();
  }

  void _handleSearchChanged() {
    final query = _searchController.text;
    if (query == _searchQuery) return;
    _searchQuery = query;
    notifyListeners();
  }

  Future<int> pendingDeletionCount() async {
    final pendingIds = await _deletionsService.loadPendingDeletions();
    return pendingIds.length;
  }

  void setOpeningTrash(bool value) {
    if (_isOpeningTrash == value) return;
    _isOpeningTrash = value;
    notifyListeners();
  }

  void _setLoading(bool value) {
    if (_isLoading == value) return;
    _isLoading = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _searchController.removeListener(_handleSearchChanged);
    _searchController.dispose();
    super.dispose();
  }
}

