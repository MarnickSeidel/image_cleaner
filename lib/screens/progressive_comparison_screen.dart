import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../modules/smart_clean/smart_clean_controller.dart';
import '../services/thumbnail_cache_service.dart';
import '../services/pending_deletions_service.dart';
import '../utils/color_extensions.dart';

/// Progressive comparison screen that shows results as they're found
/// Navigates immediately when scan starts, displays results incrementally
class ProgressiveComparisonScreen extends StatefulWidget {
  final SmartCleanController controller;
  final String categoryTitle;

  const ProgressiveComparisonScreen({
    super.key,
    required this.controller,
    this.categoryTitle = "Smart Clean Results",
  });

  @override
  State<ProgressiveComparisonScreen> createState() =>
      _ProgressiveComparisonScreenState();
}

class _ProgressiveComparisonScreenState
    extends State<ProgressiveComparisonScreen> {
  final ThumbnailCacheService _thumbnailCacheService = ThumbnailCacheService();
  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  final Map<String, Uint8List?> _thumbnailCache = {};
  final Set<String> _selectedForDeletion = {};
  bool _isInitialized = false;

  // Progressive state
  final List<_ProgressiveItem> _items = [];
  int _processedCount = 0;
  bool _isScanning = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    await _thumbnailCacheService.init();
    
    // Start listening to controller updates
    widget.controller.addListener(_onControllerUpdate);
    
    // If scan is already in progress, get current state
    if (widget.controller.isAnalyzing) {
      _isScanning = true;
      _updateFromController();
    }
    
    setState(() => _isInitialized = true);
  }

  void _onControllerUpdate() {
    if (mounted) {
      _updateFromController();
    }
  }

  void _updateFromController() {
    setState(() {
      _isScanning = widget.controller.isAnalyzing;
      _processedCount = widget.controller.imagesProcessed;
      
      // Update items from controller results
      _updateItemsFromController();
    });
  }

  void _updateItemsFromController() {
    final controller = widget.controller;
    final allItems = <_ProgressiveItem>[];

    // Add duplicates
    for (final entry in controller.duplicateGroups) {
      for (final asset in entry.value) {
        allItems.add(_ProgressiveItem(
          asset: asset,
          category: 'duplicate',
          groupId: entry.key,
          groupSize: entry.value.length,
        ));
      }
    }

    // Add blurry photos
    for (final entry in controller.blurryPhotos) {
      allItems.add(_ProgressiveItem(
        asset: entry.key,
        category: 'blurry',
        blurScore: entry.value,
      ));
    }

    // Add similar photos
    for (final group in controller.similarPhotoGroups) {
      for (final asset in group) {
        allItems.add(_ProgressiveItem(
          asset: asset,
          category: 'similar',
          groupSize: group.length,
        ));
      }
    }

    // Add bad photos
    for (final info in controller.badPhotos) {
      allItems.add(_ProgressiveItem(
        asset: info.asset,
        category: 'bad',
        blurScore: info.blurScore,
        badScore: info.badScore,
      ));
    }

    // Update items list (preserve existing items, add new ones)
    final existingIds = _items.map((i) => i.asset.id).toSet();
    final newItems = allItems.where((i) => !existingIds.contains(i.asset.id)).toList();
    
    setState(() {
      _items.addAll(newItems);
      // Sort by category for better grouping
      _items.sort((a, b) => a.category.compareTo(b.category));
    });

    // Load thumbnails for new items
    _loadThumbnailsForItems(newItems);
  }

  Future<void> _loadThumbnailsForItems(List<_ProgressiveItem> items) async {
    for (final item in items) {
      final assetId = item.asset.id.toString();
      if (_thumbnailCache.containsKey(assetId)) continue;

      try {
        final thumbnail = await _thumbnailCacheService.getOrLoadThumbnail(
          item.asset,
          size: 200,
        );
        
        if (mounted) {
          setState(() {
            _thumbnailCache[assetId] = thumbnail;
          });
        }
      } catch (e) {
        debugPrint('Error loading thumbnail for ${item.asset.id}: $e');
      }
    }
  }

  void _toggleSelection(String assetId) {
    setState(() {
      if (_selectedForDeletion.contains(assetId)) {
        _selectedForDeletion.remove(assetId);
      } else {
        _selectedForDeletion.add(assetId);
      }
    });
  }

  void _selectAll() {
    setState(() {
      _selectedForDeletion.addAll(_items.map((i) => i.asset.id.toString()));
    });
  }

  void _deselectAll() {
    setState(() {
      _selectedForDeletion.clear();
    });
  }

  Future<void> _deleteSelected() async {
    if (_selectedForDeletion.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Photos'),
        content: Text(
          'Delete ${_selectedForDeletion.length} photo${_selectedForDeletion.length > 1 ? 's' : ''}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final assetsToDelete = _items
          .where((i) => _selectedForDeletion.contains(i.asset.id.toString()))
          .map((i) => i.asset)
          .toList();

      // Add all assets to pending deletions
      final current = await _deletionsService.loadPendingDeletions();
      final newIds = assetsToDelete.map((a) => a.id.toString()).toList();
      final updated = {...current, ...newIds}.toList();
      await _deletionsService.savePendingDeletions(updated);

      // Remove deleted items
      setState(() {
        _items.removeWhere(
          (i) => _selectedForDeletion.contains(i.asset.id.toString()),
        );
        _selectedForDeletion.clear();
      });

      // Refresh controller
      await widget.controller.filterTrashFromResults();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerUpdate);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: _buildAppBar(),
      body: Column(
        children: [
          // Progress banner
          if (_isScanning)
            Container(
              padding: const EdgeInsets.all(12),
              color: Colors.blue[50],
              child: Row(
                children: [
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Scanning...',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Colors.blue[900],
                          ),
                        ),
                        if (_processedCount > 0)
                          Text(
                            'Processed: $_processedCount images',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.blue[700],
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Quick stats
                  Wrap(
                    spacing: 6,
                    children: [
                      if (widget.controller.duplicatesFound > 0)
                        _buildStatChip(
                          '${widget.controller.duplicatesFound} dup',
                          Colors.orange,
                        ),
                      if (widget.controller.blurryFound > 0)
                        _buildStatChip(
                          '${widget.controller.blurryFound} blur',
                          Colors.red,
                        ),
                      if (widget.controller.similarFound > 0)
                        _buildStatChip(
                          '${widget.controller.similarFound} sim',
                          Colors.blue,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          // Selection info bar
          if (_selectedForDeletion.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: Colors.red[50],
              child: Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.red[700], size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_selectedForDeletion.length} selected',
                      style: TextStyle(
                        color: Colors.red[900],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _deselectAll,
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ),
          // Results grid
          Expanded(
            child: _items.isEmpty
                ? _buildEmptyState()
                : _buildResultsGrid(),
          ),
        ],
      ),
      floatingActionButton: _selectedForDeletion.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: _deleteSelected,
              icon: const Icon(Icons.delete_outline),
              label: Text('Delete ${_selectedForDeletion.length}'),
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            )
          : null,
    );
  }

  Widget _buildStatChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlphaFraction(0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlphaFraction(0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          color: _getDarkShade(color),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.categoryTitle),
          if (_items.isNotEmpty)
            Text(
              '${_items.length} result${_items.length > 1 ? 's' : ''}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withAlphaFraction(0.7),
              ),
            ),
        ],
      ),
      actions: [
        if (_items.isNotEmpty)
          IconButton(
            icon: const Icon(Icons.select_all),
            tooltip: _selectedForDeletion.length == _items.length
                ? 'Deselect All'
                : 'Select All',
            onPressed: _selectedForDeletion.length == _items.length
                ? _deselectAll
                : _selectAll,
          ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _isScanning ? Icons.search : Icons.check_circle_outline,
            size: 64,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 16),
          Text(
            _isScanning
                ? 'Scanning for issues...'
                : 'No issues found',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            _isScanning
                ? 'Results will appear here as they are found'
                : 'Your photos look clean!',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey[600],
                ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildResultsGrid() {
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1,
      ),
      itemCount: _items.length,
      itemBuilder: (context, index) {
        final item = _items[index];
        final assetId = item.asset.id.toString();
        final thumbnail = _thumbnailCache[assetId];
        final isSelected = _selectedForDeletion.contains(assetId);

        return _buildPhotoCard(item, thumbnail, isSelected);
      },
    );
  }

  Widget _buildPhotoCard(
    _ProgressiveItem item,
    Uint8List? thumbnail,
    bool isSelected,
  ) {
    final categoryColor = _getCategoryColor(item.category);

    return GestureDetector(
      onTap: () => _toggleSelection(item.asset.id.toString()),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Thumbnail or placeholder
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: thumbnail != null
                ? Image.memory(
                    thumbnail,
                    fit: BoxFit.cover,
                  )
                : Container(
                    color: Colors.grey[300],
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
          ),
          // Category badge
          Positioned(
            top: 4,
            left: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: categoryColor.withAlphaFraction(0.9),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                _getCategoryLabel(item.category),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          // Selection overlay
          if (isSelected)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.red.withAlphaFraction(0.3),
                border: Border.all(color: Colors.red, width: 3),
              ),
            ),
          // Checkbox
          Positioned(
            top: 4,
            right: 4,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? Colors.red
                    : Colors.white.withAlphaFraction(0.8),
                border: Border.all(
                  color: isSelected ? Colors.red : Colors.grey,
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(
                      Icons.check,
                      color: Colors.white,
                      size: 16,
                    )
                  : null,
            ),
          ),
          // Score overlay (for blurry/bad)
          if (item.blurScore != null && item.blurScore! < 50)
            Positioned(
              bottom: 4,
              left: 4,
              right: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withAlphaFraction(0.6),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Blur: ${item.blurScore!.toStringAsFixed(0)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 8,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'duplicate':
        return Colors.orange;
      case 'blurry':
        return Colors.red;
      case 'similar':
        return Colors.blue;
      case 'bad':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  String _getCategoryLabel(String category) {
    switch (category) {
      case 'duplicate':
        return 'DUP';
      case 'blurry':
        return 'BLUR';
      case 'similar':
        return 'SIM';
      case 'bad':
        return 'BAD';
      default:
        return '?';
    }
  }

  Color _getDarkShade(Color color) {
    // Return a darker shade of the color
    return Color.fromRGBO(
      (color.red * 0.7).round().clamp(0, 255),
      (color.green * 0.7).round().clamp(0, 255),
      (color.blue * 0.7).round().clamp(0, 255),
      1.0,
    );
  }
}

/// Progressive item representing a photo with metadata
class _ProgressiveItem {
  final AssetEntity asset;
  final String category; // duplicate, blurry, similar, bad
  final String? groupId;
  final int? groupSize;
  final double? blurScore;
  final double? badScore;

  _ProgressiveItem({
    required this.asset,
    required this.category,
    this.groupId,
    this.groupSize,
    this.blurScore,
    this.badScore,
  });
}

