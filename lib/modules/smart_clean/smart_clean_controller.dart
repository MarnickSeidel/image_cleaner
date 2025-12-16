import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../services/pending_deletions_service.dart';
import '../../services/photo_analysis_service.dart'
    show PhotoAnalysisService, BadPhotoInfo;
import '../../services/safe_photos_service.dart';
import '../../services/time_proximity_service.dart';
import '../../services/optimized_photo_analysis_service.dart';
import '../../services/progressive_photo_analysis_service.dart';
import '../../services/thumbnail_cache_service.dart';
import '../../models/time_proximity_group.dart';

enum SmartCleanFilter { all, duplicates, blurry, similar, bad, timeProximity }

enum DetectionType { duplicates, blurry, similar, bad, timeProximity }

class SmartCleanController extends ChangeNotifier {
  SmartCleanController({
    PhotoAnalysisService? analysisService,
    PendingDeletionsService? deletionsService,
    SafePhotosService? safePhotosService,
  })  : _analysisService = analysisService ?? PhotoAnalysisService(),
        _deletionsService = deletionsService ?? PendingDeletionsService(),
        _safePhotosService = safePhotosService ?? SafePhotosService();

  final PhotoAnalysisService _analysisService;
  final OptimizedPhotoAnalysisService _optimizedService =
      OptimizedPhotoAnalysisService();
  final ProgressivePhotoAnalysisService _progressiveService =
      ProgressivePhotoAnalysisService();
  final ThumbnailCacheService _thumbnailCache = ThumbnailCacheService();
  final PendingDeletionsService _deletionsService;
  final SafePhotosService _safePhotosService;
  final TimeProximityService _timeProximityService = TimeProximityService();
  static const int _scanLimit = 4000;
  bool _useOptimizedScanning = true; // Toggle to use optimized scanning
  bool _useProgressiveScanning = true; // Toggle to use progressive scanning
  StreamSubscription<ProgressiveScanResult>? _progressiveScanSubscription;

  bool _isInitialized = false;
  bool _isAnalyzing = false;
  int _imagesProcessed = 0;
  int _duplicatesFound = 0;
  int _blurryFound = 0;
  int _similarFound = 0;
  int _badPhotosFound = 0;
  int _timeProximityFound = 0;
  String _statusMessage = 'Preparing...';
  AssetPathEntity? _allAssetsAlbum;
  SmartCleanFilter _activeFilter = SmartCleanFilter.all;
  String? _errorMessage;

  // Selected detection types (default: all selected)
  final Set<DetectionType> _selectedTypes = {
    DetectionType.duplicates,
    DetectionType.blurry,
    DetectionType.similar,
    DetectionType.bad,
    DetectionType.timeProximity,
  };

  Map<String, List<AssetEntity>> _duplicateGroups = {};
  List<MapEntry<AssetEntity, double>> _blurryPhotos = [];
  List<List<AssetEntity>> _similarPhotoGroups = [];
  List<BadPhotoInfo> _badPhotos = [];
  List<TimeProximityGroup> _timeProximityGroups = [];

  bool get isAnalyzing => _isAnalyzing;
  int get imagesProcessed => _imagesProcessed;
  int get duplicatesFound => _duplicatesFound;
  int get blurryFound => _blurryFound;
  int get similarFound => _similarFound;
  int get badPhotosFound => _badPhotosFound;
  int get timeProximityFound => _timeProximityFound;
  String get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  bool get canRefresh => !_isAnalyzing && _allAssetsAlbum != null;
  bool get hasResults =>
      _duplicateGroups.isNotEmpty ||
      _blurryPhotos.isNotEmpty ||
      _similarPhotoGroups.isNotEmpty ||
      _badPhotos.isNotEmpty ||
      _timeProximityGroups.isNotEmpty;
  SmartCleanFilter get activeFilter => _activeFilter;

  List<MapEntry<String, List<AssetEntity>>> get duplicateGroups =>
      _duplicateGroups.entries.toList();
  List<MapEntry<AssetEntity, double>> get blurryPhotos => _blurryPhotos;
  List<List<AssetEntity>> get similarPhotoGroups => _similarPhotoGroups;
  List<BadPhotoInfo> get badPhotos => _badPhotos;
  List<TimeProximityGroup> get timeProximityGroups => _timeProximityGroups;

  Set<DetectionType> get selectedTypes => Set.unmodifiable(_selectedTypes);
  bool isTypeSelected(DetectionType type) => _selectedTypes.contains(type);

  void toggleDetectionType(DetectionType type) {
    if (_selectedTypes.contains(type)) {
      _selectedTypes.remove(type);
    } else {
      _selectedTypes.add(type);
    }
    notifyListeners();
  }

  bool get canStartAnalysis => _selectedTypes.isNotEmpty;

  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;
    await _thumbnailCache.init();
  }

  @override
  void dispose() {
    _progressiveScanSubscription?.cancel();
    super.dispose();
  }

  Future<void> refresh({Function()? onScanStart}) async {
    if (_allAssetsAlbum == null) {
      await _loadAlbumAndAnalyze(onScanStart: onScanStart);
      return;
    }
    _duplicateGroups.clear();
    _blurryPhotos = [];
    _similarPhotoGroups = [];
    _badPhotos = [];
    _timeProximityGroups = [];
    _imagesProcessed = 0;
    _duplicatesFound = 0;
    _blurryFound = 0;
    _similarFound = 0;
    _badPhotosFound = 0;
    _timeProximityFound = 0;
    _errorMessage = null;
    _statusMessage = 'Preparing...';
    _isAnalyzing = true;
    notifyListeners();
    
    // Call callback to navigate immediately if provided
    if (onScanStart != null && _useProgressiveScanning) {
      onScanStart();
    }
    
    await _runAnalysis();
  }

  Future<void> filterTrashFromResults() async {
    if (!hasResults) return;

    final trashIds = await _deletionsService.loadPendingDeletions();
    final trashIdsSet = trashIds.toSet();
    final safeIdsSet = _safePhotosService.getAllSafePhotoIds();

    final filteredDuplicates = <String, List<AssetEntity>>{};
    for (final entry in _duplicateGroups.entries) {
      final filtered = entry.value
          .where((asset) =>
              !trashIdsSet.contains(asset.id) &&
              !safeIdsSet.contains(asset.id))
          .toList();
      if (filtered.length >= 2) {
        filteredDuplicates[entry.key] = filtered;
      }
    }

    final filteredBlurry = _blurryPhotos
        .where((entry) =>
            !trashIdsSet.contains(entry.key.id) &&
            !safeIdsSet.contains(entry.key.id))
        .toList();

    final filteredSimilar = <List<AssetEntity>>[];
    for (final group in _similarPhotoGroups) {
      final filtered = group
          .where((asset) =>
              !trashIdsSet.contains(asset.id) &&
              !safeIdsSet.contains(asset.id))
          .toList();
      if (filtered.length >= 2) {
        filteredSimilar.add(filtered);
      }
    }

    final filteredBad = _badPhotos
        .where((info) =>
            !trashIdsSet.contains(info.asset.id) &&
            !safeIdsSet.contains(info.asset.id))
        .toList();

    final filteredTimeProximity = <TimeProximityGroup>[];
    for (final group in _timeProximityGroups) {
      final filtered = group.photos
          .where((asset) =>
              !trashIdsSet.contains(asset.id) &&
              !safeIdsSet.contains(asset.id))
          .toList();
      if (filtered.length >= 2) {
        filteredTimeProximity.add(TimeProximityGroup(
          groupId: group.groupId,
          photos: filtered,
          startTimestamp: group.startTimestamp,
          endTimestamp: group.endTimestamp,
        ));
      }
    }

    _duplicateGroups = filteredDuplicates;
    _blurryPhotos = filteredBlurry;
    _similarPhotoGroups = filteredSimilar;
    _badPhotos = filteredBad;
    _timeProximityGroups = filteredTimeProximity;
    _duplicatesFound = _duplicateGroups.length;
    _blurryFound = _blurryPhotos.length;
    _similarFound = _similarPhotoGroups.length;
    _badPhotosFound = _badPhotos.length;
    _timeProximityFound = _timeProximityGroups.length;
    notifyListeners();
  }

  Future<void> _loadAlbumAndAnalyze({Function()? onScanStart}) async {
    _isAnalyzing = true;
    _errorMessage = null;
    _statusMessage = 'Preparing...';
    notifyListeners();

    final allAlbums = await PhotoManager.getAssetPathList(onlyAll: true);
    if (allAlbums.isEmpty) {
      _errorMessage = "No albums found";
      _isAnalyzing = false;
      notifyListeners();
      return;
    }

    _allAssetsAlbum = allAlbums.first;
    
    // Call callback to navigate immediately if provided
    if (onScanStart != null && _useProgressiveScanning) {
      onScanStart();
    }
    
    await _runAnalysis();
  }

  Future<void> _runAnalysis() async {
    if (_allAssetsAlbum == null) return;
    if (_selectedTypes.isEmpty) {
      _errorMessage = "Please select at least one detection type";
      _isAnalyzing = false;
      notifyListeners();
      return;
    }

    try {
      // Use progressive scanning if enabled (best UX)
      if (_useProgressiveScanning) {
        await _runProgressiveScan();
      } else if (_useOptimizedScanning) {
        await _runOptimizedScan();
      } else {
        // Fallback to original scanning
        await _runOriginalScan();
      }

      if (_selectedTypes.contains(DetectionType.timeProximity)) {
        await _runStage(
          stageLabel: 'Scanning photos taken close together',
          run: () async {
            _timeProximityGroups = await _timeProximityService
                .findTimeProximityGroups(
              allAssetsAlbum: _allAssetsAlbum!,
              maxAssetsToScan: _scanLimit,
              onProgress: ({
                required int imagesProcessed,
                required int groupsFound,
              }) {
                _imagesProcessed = imagesProcessed;
                _timeProximityFound = groupsFound;
                notifyListeners();
              },
            );
            _timeProximityFound = _timeProximityGroups.length;
          },
        );
      }

      _isAnalyzing = false;
      _statusMessage = hasResults ? 'Analysis complete' : 'No issues detected';
      notifyListeners();
    } catch (e) {
      debugPrint('Error during analysis: $e');
      _errorMessage = "Error analyzing photos: $e";
      _isAnalyzing = false;
      notifyListeners();
    }
  }

  /// Run progressive scan (results appear as they're found)
  Future<void> _runProgressiveScan() async {
    final enabledTypes = <String>{};
    if (_selectedTypes.contains(DetectionType.duplicates)) {
      enabledTypes.add('duplicates');
    }
    if (_selectedTypes.contains(DetectionType.similar)) {
      enabledTypes.add('similar');
    }
    if (_selectedTypes.contains(DetectionType.blurry)) {
      enabledTypes.add('blurry');
    }
    if (_selectedTypes.contains(DetectionType.bad)) {
      enabledTypes.add('bad');
    }

    if (enabledTypes.isEmpty) return;

    // Initialize thumbnail cache
    await _thumbnailCache.init();

    _statusMessage = 'Scanning photos (progressive)...';
    notifyListeners();

    // Cancel any existing subscription
    await _progressiveScanSubscription?.cancel();

    // Start progressive scan
    final stream = _progressiveService.scanProgressive(
      allAssetsAlbum: _allAssetsAlbum!,
      enabledTypes: enabledTypes,
      maxAssetsToScan: _scanLimit,
      progressUpdateInterval: 10, // Update every 10 images for smooth progressive display
    );

    _progressiveScanSubscription = stream.listen(
      (result) {
        // Update results progressively
        _duplicateGroups = result.duplicateGroups;
        _blurryPhotos = result.blurryPhotos;
        _similarPhotoGroups = result.similarGroups;
        _badPhotos = result.badPhotos;
        _imagesProcessed = result.imagesProcessed;

        _duplicatesFound = result.duplicateGroups.length;
        _blurryFound = result.blurryPhotos.length;
        _similarFound = result.similarGroups.length;
        _badPhotosFound = result.badPhotos.length;

        _statusMessage = result.isComplete
            ? 'Analysis complete'
            : 'Scanning... ${result.imagesProcessed}/${result.totalImages}';

        notifyListeners();
      },
      onError: (error) {
        debugPrint('Error in progressive scan: $error');
        _errorMessage = "Error scanning photos: $error";
        _isAnalyzing = false;
        notifyListeners();
      },
      onDone: () {
        _isAnalyzing = false;
        _statusMessage = hasResults ? 'Analysis complete' : 'No issues detected';
        notifyListeners();
      },
    );
  }

  /// Run optimized one-pass scan
  Future<void> _runOptimizedScan() async {
    final enabledTypes = <String>{};
    if (_selectedTypes.contains(DetectionType.duplicates)) {
      enabledTypes.add('duplicates');
    }
    if (_selectedTypes.contains(DetectionType.similar)) {
      enabledTypes.add('similar');
    }
    if (_selectedTypes.contains(DetectionType.blurry)) {
      enabledTypes.add('blurry');
    }
    if (_selectedTypes.contains(DetectionType.bad)) {
      enabledTypes.add('bad');
    }

    if (enabledTypes.isEmpty) return;

    await _runStage(
      stageLabel: 'Scanning photos (optimized)',
      run: () async {
        final result = await _optimizedService.scanAll(
          allAssetsAlbum: _allAssetsAlbum!,
          enabledTypes: enabledTypes,
          maxAssetsToScan: _scanLimit,
          onProgress: ({
            required int imagesProcessed,
            required int duplicatesFound,
            required int blurryFound,
            required int similarFound,
            required int badPhotosFound,
          }) {
            _imagesProcessed = imagesProcessed;
            _duplicatesFound = duplicatesFound;
            _blurryFound = blurryFound;
            _similarFound = similarFound;
            _badPhotosFound = badPhotosFound;
            notifyListeners();
          },
        );

        _duplicateGroups = result.duplicateGroups;
        _blurryPhotos = result.blurryPhotos;
        _similarPhotoGroups = result.similarGroups;
        _badPhotos = result.badPhotos;
        _imagesProcessed = result.imagesProcessed;

        _duplicatesFound = _duplicateGroups.length;
        _blurryFound = _blurryPhotos.length;
        _similarFound = _similarPhotoGroups.length;
        _badPhotosFound = _badPhotos.length;
      },
    );
  }

  /// Run original multi-pass scan (fallback)
  Future<void> _runOriginalScan() async {
    if (_selectedTypes.contains(DetectionType.duplicates)) {
      await _runStage(
        stageLabel: 'Scanning duplicates',
        run: () async {
          _duplicateGroups = await _analysisService.findDuplicates(
            allAssetsAlbum: _allAssetsAlbum!,
            maxAssetsToScan: _scanLimit,
            onProgress: ({
              required int imagesProcessed,
              required int duplicatesFound,
              required int blurryFound,
              required int similarFound,
              required int badPhotosFound,
            }) {
              _imagesProcessed = imagesProcessed;
              _duplicatesFound = duplicatesFound;
              notifyListeners();
            },
          );
          _duplicatesFound = _duplicateGroups.length;
        },
      );
    }

    if (_selectedTypes.contains(DetectionType.blurry)) {
      await _runStage(
        stageLabel: 'Scanning blurry photos',
        run: () async {
          _blurryPhotos = await _analysisService.findBlurryPhotos(
            allAssetsAlbum: _allAssetsAlbum!,
            maxAssetsToScan: _scanLimit,
            onProgress: ({
              required int imagesProcessed,
              required int duplicatesFound,
              required int blurryFound,
              required int similarFound,
              required int badPhotosFound,
            }) {
              _imagesProcessed = imagesProcessed;
              _blurryFound = blurryFound;
              notifyListeners();
            },
          );
          _blurryFound = _blurryPhotos.length;
        },
      );
    }

    if (_selectedTypes.contains(DetectionType.similar)) {
      await _runStage(
        stageLabel: 'Scanning similar photos',
        run: () async {
          _similarPhotoGroups = await _analysisService.findSimilarPhotos(
            allAssetsAlbum: _allAssetsAlbum!,
            maxAssetsToScan: _scanLimit,
            onProgress: ({
              required int imagesProcessed,
              required int duplicatesFound,
              required int blurryFound,
              required int similarFound,
              required int badPhotosFound,
            }) {
              _imagesProcessed = imagesProcessed;
              _similarFound = similarFound;
              notifyListeners();
            },
          );
          _similarFound = _similarPhotoGroups.length;
        },
      );
    }

    if (_selectedTypes.contains(DetectionType.bad)) {
      await _runStage(
        stageLabel: 'Scanning bad photos',
        run: () async {
          _badPhotos = await _analysisService.findBadPhotos(
            allAssetsAlbum: _allAssetsAlbum!,
            maxAssetsToScan: _scanLimit,
            onProgress: ({
              required int imagesProcessed,
              required int duplicatesFound,
              required int blurryFound,
              required int similarFound,
              required int badPhotosFound,
            }) {
              _imagesProcessed = imagesProcessed;
              _badPhotosFound = badPhotosFound;
              notifyListeners();
            },
          );
          _badPhotosFound = _badPhotos.length;
        },
      );
    }
  }

  Future<void> _runStage({
    required String stageLabel,
    required Future<void> Function() run,
  }) async {
    _statusMessage = stageLabel;
    notifyListeners();
    await run();
  }

  void setActiveFilter(SmartCleanFilter filter) {
    if (_activeFilter == filter) return;
    _activeFilter = filter;
    notifyListeners();
  }
}
