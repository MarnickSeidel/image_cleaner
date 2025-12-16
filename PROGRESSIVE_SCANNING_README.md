# Progressive/Lazy Loading Scanning Implementation

## Overview

This implementation adds progressive/lazy loading to the Smart Clean app's scanning feature. Results appear in the UI as they're found, without waiting for the entire scan to complete.

## Key Features

### 1. **Progressive Results Streaming**
- Results are emitted via `Stream<ProgressiveScanResult>` as they're found
- UI updates incrementally (every 25 images by default)
- No blocking - scanning continues in background

### 2. **Thumbnail Caching**
- Thumbnails are cached in memory (500 max) and on disk (Hive)
- Avoids repeated loading from disk
- Faster UI rendering

### 3. **Background Processing**
- All heavy computation runs in Dart isolates
- UI remains responsive during scanning
- Batch processing (30 images in parallel)

### 4. **Progressive UI Updates**
- Results appear as they're found
- Progress banner shows current status
- Quick stats update in real-time

## Files Created/Modified

### New Files

1. **`lib/services/progressive_photo_analysis_service.dart`**
   - Stream-based progressive scanning
   - Emits results as they're found
   - Uses `OptimizedPhotoAnalysisService` for batch processing

2. **`lib/services/thumbnail_cache_service.dart`**
   - Caches thumbnails in memory and on disk
   - Reduces repeated thumbnail loading
   - Automatic cache size management

### Modified Files

1. **`lib/services/optimized_photo_analysis_service.dart`**
   - Made `analyzeBatch()` public for progressive scanning
   - Can be called incrementally

2. **`lib/modules/smart_clean/smart_clean_controller.dart`**
   - Added `_runProgressiveScan()` method
   - Handles stream subscription
   - Updates UI progressively via `notifyListeners()`

3. **`lib/screens/smart_clean_screen.dart`**
   - Added `_buildProgressiveResultsView()` 
   - Shows progress banner while scanning
   - Results appear as they're found

## Usage

### Enabling Progressive Scanning

Progressive scanning is enabled by default (`_useProgressiveScanning = true`). The controller automatically uses it when `refresh()` is called.

### How It Works

1. **Scan Starts**: Controller calls `_runProgressiveScan()`
2. **Stream Subscription**: Listens to `ProgressivePhotoAnalysisService.scanProgressive()`
3. **Batch Processing**: Processes 30 images in parallel batches
4. **Progressive Updates**: Emits results every 25 images
5. **UI Updates**: Controller calls `notifyListeners()` on each update
6. **Final Result**: Emits `isComplete: true` when done

### Example Flow

```dart
// In SmartCleanController
await _runProgressiveScan();

// Service emits results progressively:
// - After 25 images: First batch of results
// - After 50 images: More results added
// - After 75 images: Even more results
// - ...
// - Final: Complete results with isComplete: true
```

## Performance

### Before (Blocking)
- UI freezes during scan
- Results only appear after full scan
- No progress feedback
- Time: 5-10 minutes for 5K images

### After (Progressive)
- UI stays responsive
- Results appear as found
- Real-time progress updates
- Time: Same, but better UX

## Configuration

### Progress Update Interval

Change how often results are emitted:

```dart
final stream = _progressiveService.scanProgressive(
  allAssetsAlbum: _allAssetsAlbum!,
  enabledTypes: enabledTypes,
  maxAssetsToScan: _scanLimit,
  progressUpdateInterval: 25, // Change this (default: 25)
);
```

### Thumbnail Cache Size

Adjust memory cache size in `ThumbnailCacheService`:

```dart
static const int _maxMemoryCacheSize = 500; // Change this
```

## Future Enhancements

1. **Lazy Grid View**: Use `GridView.builder` for truly lazy loading
2. **Placeholder Widgets**: Show skeleton loaders for unprocessed images
3. **Pause/Resume**: Allow pausing and resuming scans
4. **Background Scanning**: Continue scanning when app is backgrounded

## Integration Notes

- Progressive scanning is backward compatible
- Falls back to optimized scanning if `_useProgressiveScanning = false`
- All existing features (duplicates, blurry, similar, bad photos) work the same
- Caching and scoring logic unchanged

## Testing

To test progressive scanning:

1. Run the app
2. Go to Smart Clean
3. Select detection types
4. Tap "Start Smart Clean"
5. Watch results appear progressively
6. UI should remain responsive throughout

## Troubleshooting

**Issue**: Results not appearing progressively
- Check that `_useProgressiveScanning = true`
- Verify stream subscription is active
- Check console for errors

**Issue**: UI still freezes
- Reduce `processBatchSize` (currently 30)
- Increase `progressUpdateInterval` (currently 25)
- Check isolate usage

**Issue**: Thumbnails not caching
- Verify Hive is initialized
- Check disk space
- Clear cache and retry

