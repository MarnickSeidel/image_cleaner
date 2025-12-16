import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

class FileSizeInfo {
  final AssetEntity asset;
  final int sizeBytes;
  final String? filePath;

  FileSizeInfo({
    required this.asset,
    required this.sizeBytes,
    this.filePath,
  });
}

class Top10BiggestFilesController extends ChangeNotifier {
  bool _isScanning = false;
  String _statusMessage = 'Ready to scan';
  int _filesScanned = 0;
  List<FileSizeInfo> _biggestFiles = [];
  String? _errorMessage;
  final Set<String> _selectedFileIds = {};

  bool get isScanning => _isScanning;
  String get statusMessage => _statusMessage;
  int get filesScanned => _filesScanned;
  List<FileSizeInfo> get biggestFiles => List.unmodifiable(_biggestFiles);
  String? get errorMessage => _errorMessage;
  bool get hasResults => _biggestFiles.isNotEmpty;
  bool get canRefresh => !_isScanning;

  Set<String> get selectedFileIds => Set.unmodifiable(_selectedFileIds);
  bool isFileSelected(String assetId) => _selectedFileIds.contains(assetId);
  int get selectedCount => _selectedFileIds.length;

  void toggleFileSelection(String assetId) {
    if (_selectedFileIds.contains(assetId)) {
      _selectedFileIds.remove(assetId);
    } else {
      _selectedFileIds.add(assetId);
    }
    notifyListeners();
  }

  void selectAll() {
    _selectedFileIds.clear();
    _selectedFileIds.addAll(_biggestFiles.map((f) => f.asset.id));
    notifyListeners();
  }

  void deselectAll() {
    _selectedFileIds.clear();
    notifyListeners();
  }

  Future<void> scanForBiggestFiles() async {
    if (_isScanning) return;

    _isScanning = true;
    _errorMessage = null;
    _statusMessage = 'Loading assets...';
    _filesScanned = 0;
    _biggestFiles = [];
    _selectedFileIds.clear();
    notifyListeners();

    try {
      // Get all albums - PhotoManager already handles recursive traversal
      // The "onlyAll: true" option gets all assets from all directories
      final allAlbums = await PhotoManager.getAssetPathList(onlyAll: true);
      if (allAlbums.isEmpty) {
        _errorMessage = "No albums found. Please grant storage permissions.";
        _isScanning = false;
        notifyListeners();
        return;
      }

      final allAssetsAlbum = allAlbums.first;
      final totalCount = await allAssetsAlbum.assetCountAsync;

      _statusMessage = 'Scanning all files ($totalCount total)...';
      notifyListeners();

      // Collect ALL file sizes first, then sort to get true top 10
      // This ensures we don't miss large files that appear later in the scan
      final allFileSizes = <FileSizeInfo>[];
      const int batchSize = 500; // Process 500 files in parallel per batch
      int start = 0;

      // Scan ALL files - no arbitrary limit to ensure we find the true largest
      while (start < totalCount) {
        final end = (start + batchSize < totalCount)
            ? start + batchSize
            : totalCount;

        // Load assets batch
        final assets = await allAssetsAlbum.getAssetListRange(
          start: start,
          end: end,
        );

        if (assets.isEmpty) break;

        // Process batch in parallel with async file operations
        // Use reasonable timeout to avoid missing valid large files
        final batchResults = await Future.wait(
          assets.map((asset) async {
            try {
              // Get file with reasonable timeout - increased to avoid missing large files
              final file = await asset.file.timeout(
                const Duration(milliseconds: 1000), // 1 second timeout
                onTimeout: () => null,
              );

              if (file != null) {
                // Use async length() instead of sync lengthSync()
                final size = await file.length();
                if (size > 0) {
                  return FileSizeInfo(
                    asset: asset,
                    sizeBytes: size,
                    filePath: asset.relativePath,
                  );
                }
              }
            } catch (e) {
              // Skip assets that can't be processed
              // Don't log to avoid performance impact
            }
            return null;
          }),
        );

        // Add all valid results (not just top 10)
        allFileSizes.addAll(
          batchResults.whereType<FileSizeInfo>(),
        );

        _filesScanned += assets.length;
        final progressPercent = ((_filesScanned / totalCount) * 100).toInt();
        if (_filesScanned % 500 == 0 || _filesScanned == totalCount) {
          _statusMessage = 'Scanned $_filesScanned / $totalCount files ($progressPercent%)...';
          notifyListeners();
          // Yield to keep UI responsive
          await Future.delayed(const Duration(milliseconds: 10));
        }

        start += batchSize;
      }

      _statusMessage = 'Sorting results...';
      notifyListeners();

      // Sort ALL files by size descending (only once at the end)
      // This ensures we get the true top 10 largest files
      allFileSizes.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));

      // Get top 10 largest files
      _biggestFiles = allFileSizes.take(10).toList();

      _isScanning = false;
      _statusMessage = _biggestFiles.isEmpty
          ? 'No files found'
          : 'Found ${_biggestFiles.length} largest files from $_filesScanned scanned';
      notifyListeners();
    } catch (e, stackTrace) {
      debugPrint('Error scanning for biggest files: $e');
      debugPrint('Stack trace: $stackTrace');
      _errorMessage = "Error scanning files: $e";
      _isScanning = false;
      _statusMessage = 'Scan failed';
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    await scanForBiggestFiles();
  }

  void removeDeletedFiles(List<String> deletedIds) {
    _biggestFiles.removeWhere((file) => deletedIds.contains(file.asset.id));
    _selectedFileIds.removeAll(deletedIds);
    notifyListeners();
  }
}
