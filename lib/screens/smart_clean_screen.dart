import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../modules/smart_clean/smart_clean_controller.dart'
    show SmartCleanController, SmartCleanFilter, DetectionType;
import '../services/photo_analysis_service.dart' show BadPhotoInfo;
import '../models/time_proximity_group.dart';
import '../utils/color_extensions.dart';
import 'cluster_comparison_screen.dart';
import 'comparison_mode_screen.dart';
import 'comparison_mode_screen_improved.dart';

class SmartCleanScreen extends StatelessWidget {
  const SmartCleanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => SmartCleanController(),
      child: const _SmartCleanView(      ),
    );
  }
}

/// Lazy result item for progressive display
class _LazyResultItem {
  final AssetEntity asset;
  final String category; // duplicate, blurry, similar, bad, timeProximity
  final String? groupId;
  final int? groupSize;
  final double? blurScore;
  final double? badScore;

  _LazyResultItem({
    required this.asset,
    required this.category,
    this.groupId,
    this.groupSize,
    this.blurScore,
    this.badScore,
  });
}

class _SmartCleanView extends StatelessWidget {
  const _SmartCleanView();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SmartCleanController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Smart Clean"),
        actions: [
          if (controller.canRefresh)
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: controller.refresh,
              tooltip: 'Refresh',
            ),
        ],
      ),
      body: controller.isAnalyzing || controller.hasResults
          ? _buildProgressiveResultsView(context, controller)
          : _buildEmptyState(context, controller),
    );
  }

  /// Progressive results view - shows results as they come in
  Widget _buildProgressiveResultsView(
    BuildContext context,
    SmartCleanController controller,
  ) {
    return Column(
      children: [
        // Progress banner (always visible when scanning)
        if (controller.isAnalyzing)
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.blue[50],
            child: Row(
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        controller.statusMessage,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      if (controller.imagesProcessed > 0)
                        Text(
                          "${controller.imagesProcessed} images processed",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                    ],
                  ),
                ),
                // Quick stats
                if (controller.duplicatesFound > 0 ||
                    controller.blurryFound > 0 ||
                    controller.similarFound > 0)
                  Wrap(
                    spacing: 8,
                    children: [
                      if (controller.duplicatesFound > 0)
                        Chip(
                          label: Text('${controller.duplicatesFound} dup'),
                          padding: EdgeInsets.zero,
                          labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                      if (controller.blurryFound > 0)
                        Chip(
                          label: Text('${controller.blurryFound} blur'),
                          padding: EdgeInsets.zero,
                          labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                      if (controller.similarFound > 0)
                        Chip(
                          label: Text('${controller.similarFound} sim'),
                          padding: EdgeInsets.zero,
                          labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        // Results view (updates progressively with lazy loading)
        Expanded(
          child: controller.hasResults
              ? _buildLazyResultsView(context, controller)
              : _buildStatusBanner(context, controller),
        ),
      ],
    );
  }

  Widget _buildStatusBanner(
    BuildContext context,
    SmartCleanController controller,
  ) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (controller.isAnalyzing)
            const CircularProgressIndicator()
          else
            const Icon(Icons.check_circle, color: Colors.green),
          const SizedBox(height: 16),
          Text(
            controller.statusMessage,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            "Hang tight — scanning can take a little while depending on your library size.",
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            "Processed: ${controller.imagesProcessed} images",
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (controller.duplicatesFound > 0 ||
              controller.blurryFound > 0 ||
              controller.similarFound > 0 ||
              controller.timeProximityFound > 0) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (controller.duplicatesFound > 0)
                  Chip(
                    avatar: const Icon(Icons.copy, size: 18),
                    label: Text("${controller.duplicatesFound} duplicates"),
                  ),
                if (controller.blurryFound > 0)
                  Chip(
                    avatar: const Icon(Icons.blur_on, size: 18),
                    label: Text("${controller.blurryFound} blurry"),
                  ),
                if (controller.similarFound > 0)
                  Chip(
                    avatar: const Icon(Icons.photo_library, size: 18),
                    label: Text("${controller.similarFound} similar"),
                  ),
                if (controller.timeProximityFound > 0)
                  Chip(
                    avatar: const Icon(Icons.access_time, size: 18),
                    label: Text("${controller.timeProximityFound} time groups"),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    SmartCleanController controller,
  ) {
    if (controller.errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.redAccent),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                controller.errorMessage!,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: controller.refresh,
              child: const Text("Try again"),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 20),
          // Hero icon with gradient background
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF7F7FD5),
                  Color(0xFF86A8E7),
                  Color(0xFF91EAE4),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7F7FD5).withOpacity(0.3),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: const Icon(
              Icons.auto_awesome,
              size: 64,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 32),
          // Title
          Text(
            "Smart Clean",
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[900],
                ),
          ),
          const SizedBox(height: 12),
          Text(
            "Select which types to scan for",
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Colors.grey[600],
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          // Start button (moved up)
          SizedBox(
            width: double.infinity,
            child: InkWell(
              onTap: controller.canStartAnalysis ? controller.refresh : null,
              borderRadius: BorderRadius.circular(20),
              child: Opacity(
                opacity: controller.canStartAnalysis ? 1.0 : 0.5,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF7F7FD5),
                        Color(0xFF86A8E7),
                        Color(0xFF91EAE4),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF7F7FD5).withOpacity(0.4),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.play_arrow_rounded,
                          color: Colors.white, size: 26),
                      SizedBox(width: 12),
                      Text(
                        "Start Smart Clean",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          // Feature selection cards
          Text(
            "What to scan:",
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[700],
                ),
          ),
          const SizedBox(height: 16),
          Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildSelectableFeatureCard(
                      controller: controller,
                      detectionType: DetectionType.duplicates,
                      icon: Icons.copy,
                      label: "Duplicates",
                      color: Colors.orange,
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF9800), Color(0xFFFFB74D)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildSelectableFeatureCard(
                      controller: controller,
                      detectionType: DetectionType.blurry,
                      icon: Icons.blur_on,
                      label: "Blurry",
                      color: Colors.red,
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE53935), Color(0xFFEF5350)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildSelectableFeatureCard(
                      controller: controller,
                      detectionType: DetectionType.similar,
                      icon: Icons.photo_library,
                      label: "Similar",
                      color: Colors.blue,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2196F3), Color(0xFF64B5F6)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildSelectableFeatureCard(
                      controller: controller,
                      detectionType: DetectionType.bad,
                      icon: Icons.thumb_down,
                      label: "Bad Photos",
                      color: Colors.purple,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF9C27B0), Color(0xFFBA68C8)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildSelectableFeatureCard(
                      controller: controller,
                      detectionType: DetectionType.timeProximity,
                      icon: Icons.access_time,
                      label: "Taken Close Together",
                      color: Colors.teal,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF009688), Color(0xFF4DB6AC)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          // Info card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.grey[200]!),
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.1),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7F7FD5).withAlphaFraction(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.info_outline,
                    color: Color(0xFF7F7FD5),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Faster scanning",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[900],
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Select only the types you need to scan faster. More selections = longer scan time.",
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildSelectableFeatureCard({
    required SmartCleanController controller,
    required DetectionType detectionType,
    required IconData icon,
    required String label,
    required Color color,
    required Gradient gradient,
  }) {
    final isSelected = controller.isTypeSelected(detectionType);

    return InkWell(
      onTap: () => controller.toggleDetectionType(detectionType),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: gradient,
          border: Border.all(
            color: isSelected ? Colors.white : Colors.white.withOpacity(0.3),
            width: isSelected ? 3 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(isSelected ? 0.4 : 0.2),
              blurRadius: isSelected ? 16 : 8,
              offset: Offset(0, isSelected ? 8 : 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Stack(
              alignment: Alignment.topRight,
              children: [
                Icon(icon, color: Colors.white, size: 32),
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.white
                          : Colors.white.withOpacity(0.5),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? color : Colors.white,
                        width: 2,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(
                            Icons.check,
                            color: Colors.green,
                            size: 14,
                          )
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Lazy loading results view - shows results progressively as they're found
  Widget _buildLazyResultsView(
    BuildContext context,
    SmartCleanController controller,
  ) {
    // Collect all items for lazy loading - ONLY show actual issues
    final allItems = <_LazyResultItem>[];
    
    // Add duplicates - ONLY groups with 2+ photos
    for (final entry in controller.duplicateGroups) {
      // Filter: only show groups that are actual duplicates (2+ photos)
      if (entry.value.length >= 2) {
        for (final asset in entry.value) {
          allItems.add(_LazyResultItem(
            asset: asset,
            category: 'duplicate',
            groupId: entry.key,
            groupSize: entry.value.length,
          ));
        }
      }
    }
    
    // Add blurry photos - only those that meet the threshold
    for (final entry in controller.blurryPhotos) {
      // Already filtered in service (blurScore < 50), but double-check
      if (entry.value < 50.0) {
        allItems.add(_LazyResultItem(
          asset: entry.key,
          category: 'blurry',
          blurScore: entry.value,
        ));
      }
    }
    
    // Add similar photos - ONLY groups with 2+ photos
    for (final group in controller.similarPhotoGroups) {
      // Filter: only show groups that are actual similar groups (2+ photos)
      if (group.length >= 2) {
        for (final asset in group) {
          allItems.add(_LazyResultItem(
            asset: asset,
            category: 'similar',
            groupSize: group.length,
          ));
        }
      }
    }
    
    // Add bad photos - only those that meet the threshold
    for (final info in controller.badPhotos) {
      // Already filtered in service (badScore <= 30), but double-check
      if (info.badScore <= 30.0) {
        allItems.add(_LazyResultItem(
          asset: info.asset,
          category: 'bad',
          blurScore: info.blurScore,
          badScore: info.badScore,
        ));
      }
    }
    
    // Add time proximity - only groups with 2+ photos
    for (final group in controller.timeProximityGroups) {
      // Filter: only show groups that are actual time proximity groups (2+ photos)
      if (group.photos.length >= 2) {
        for (final asset in group.photos) {
          allItems.add(_LazyResultItem(
            asset: asset,
            category: 'timeProximity',
            groupSize: group.photos.length,
          ));
        }
      }
    }

    // Only show results if we have actual issues AND scan is complete or we have confirmed results
    // During scanning, only show if we have confirmed groups (not single photos)
    if (allItems.isEmpty) {
      return _buildStatusBanner(context, controller);
    }

    return Column(
      children: [
        // Compact filter chips (wrap layout to prevent overflow)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.start,
            children: [
              _buildFilterChip(
                label: "Duplicates",
                count: controller.duplicatesFound,
                icon: Icons.copy,
                color: Colors.orange,
                selected: controller.activeFilter == SmartCleanFilter.duplicates,
                onTap: () => controller.setActiveFilter(
                  controller.activeFilter == SmartCleanFilter.duplicates
                      ? SmartCleanFilter.all
                      : SmartCleanFilter.duplicates,
                ),
              ),
              _buildFilterChip(
                label: "Blurry",
                count: controller.blurryFound,
                icon: Icons.blur_on,
                color: Colors.red,
                selected: controller.activeFilter == SmartCleanFilter.blurry,
                onTap: () => controller.setActiveFilter(
                  controller.activeFilter == SmartCleanFilter.blurry
                      ? SmartCleanFilter.all
                      : SmartCleanFilter.blurry,
                ),
              ),
              _buildFilterChip(
                label: "Similar",
                count: controller.similarFound,
                icon: Icons.photo_library,
                color: Colors.blue,
                selected: controller.activeFilter == SmartCleanFilter.similar,
                onTap: () => controller.setActiveFilter(
                  controller.activeFilter == SmartCleanFilter.similar
                      ? SmartCleanFilter.all
                      : SmartCleanFilter.similar,
                ),
              ),
              _buildFilterChip(
                label: "Bad",
                count: controller.badPhotosFound,
                icon: Icons.thumb_down,
                color: Colors.purple,
                selected: controller.activeFilter == SmartCleanFilter.bad,
                onTap: () => controller.setActiveFilter(
                  controller.activeFilter == SmartCleanFilter.bad
                      ? SmartCleanFilter.all
                      : SmartCleanFilter.bad,
                ),
              ),
              _buildFilterChip(
                label: "Time",
                count: controller.timeProximityFound,
                icon: Icons.access_time,
                color: Colors.teal,
                selected: controller.activeFilter == SmartCleanFilter.timeProximity,
                onTap: () => controller.setActiveFilter(
                  controller.activeFilter == SmartCleanFilter.timeProximity
                      ? SmartCleanFilter.all
                      : SmartCleanFilter.timeProximity,
                ),
              ),
            ],
          ),
        ),
        // Lazy loaded grid of results
        Expanded(
          child: _buildLazyGrid(context, controller, allItems),
        ),
      ],
    );
  }

  /// Lazy loaded grid using GridView.builder
  Widget _buildLazyGrid(
    BuildContext context,
    SmartCleanController controller,
    List<_LazyResultItem> items,
  ) {
    // Filter items based on active filter
    final filteredItems = controller.activeFilter == SmartCleanFilter.all
        ? items
        : items.where((item) {
            switch (controller.activeFilter) {
              case SmartCleanFilter.duplicates:
                return item.category == 'duplicate';
              case SmartCleanFilter.blurry:
                return item.category == 'blurry';
              case SmartCleanFilter.similar:
                return item.category == 'similar';
              case SmartCleanFilter.bad:
                return item.category == 'bad';
              case SmartCleanFilter.timeProximity:
                return item.category == 'timeProximity';
              default:
                return true;
            }
          }).toList();

    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4, // Increased to 4 since thumbnails are smaller
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1,
      ),
      itemCount: filteredItems.length,
      itemBuilder: (context, index) {
        final item = filteredItems[index];
        return _buildLazyPhotoCard(context, controller, item);
      },
    );
  }

  /// Build a photo card for lazy grid
  Widget _buildLazyPhotoCard(
    BuildContext context,
    SmartCleanController controller,
    _LazyResultItem item,
  ) {
    final categoryColor = _getLazyCategoryColor(item.category);
    
    return FutureBuilder<Uint8List?>(
      future: item.asset.thumbnailDataWithSize(const ThumbnailSize(150, 150)),
      builder: (context, snapshot) {
        return GestureDetector(
          onTap: () {
            // Open carousel for this item's group
            final groupPhotos = _getLazyGroupPhotos(controller, item);
            _openCarousel(context, controller, groupPhotos, _getLazyCategoryTitle(item.category));
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Thumbnail or placeholder
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: snapshot.hasData && snapshot.data != null
                    ? Image.memory(
                        snapshot.data!,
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
                    _getLazyCategoryLabel(item.category),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              // Group size badge (if in a group)
              if (item.groupSize != null && item.groupSize! > 1)
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withAlphaFraction(0.6),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${item.groupSize}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              // Blur score overlay
              if (item.blurScore != null && item.blurScore! < 50)
                Positioned(
                  bottom: 4,
                  left: 4,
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
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  List<AssetEntity> _getLazyGroupPhotos(SmartCleanController controller, _LazyResultItem item) {
    switch (item.category) {
      case 'duplicate':
        if (item.groupId != null) {
          final group = controller.duplicateGroups
              .firstWhere(
                (e) => e.key == item.groupId,
                orElse: () => MapEntry('', <AssetEntity>[]),
              );
          return group.value.isNotEmpty ? group.value : [item.asset];
        }
        return [item.asset];
      case 'similar':
        for (final group in controller.similarPhotoGroups) {
          if (group.contains(item.asset)) {
            return group;
          }
        }
        return [item.asset];
      case 'timeProximity':
        for (final group in controller.timeProximityGroups) {
          if (group.photos.contains(item.asset)) {
            return group.photos;
          }
        }
        return [item.asset];
      default:
        return [item.asset];
    }
  }

  String _getLazyCategoryTitle(String category) {
    switch (category) {
      case 'duplicate':
        return 'Duplicates';
      case 'blurry':
        return 'Blurry Photos';
      case 'similar':
        return 'Similar Photos';
      case 'bad':
        return 'Bad Photos';
      case 'timeProximity':
        return 'Photos Taken Close Together';
      default:
        return 'Photos';
    }
  }

  Color _getLazyCategoryColor(String category) {
    switch (category) {
      case 'duplicate':
        return Colors.orange;
      case 'blurry':
        return Colors.red;
      case 'similar':
        return Colors.blue;
      case 'bad':
        return Colors.purple;
      case 'timeProximity':
        return Colors.teal;
      default:
        return Colors.grey;
    }
  }

  String _getLazyCategoryLabel(String category) {
    switch (category) {
      case 'duplicate':
        return 'DUP';
      case 'blurry':
        return 'BLUR';
      case 'similar':
        return 'SIM';
      case 'bad':
        return 'BAD';
      case 'timeProximity':
        return 'TIME';
      default:
        return '?';
    }
  }

  Widget _buildResultsView(
    BuildContext context,
    SmartCleanController controller,
  ) {
    final duplicates = controller.duplicateGroups;
    final blurry = controller.blurryPhotos;
    final similar = controller.similarPhotoGroups;
    final badPhotos = controller.badPhotos;
    final timeProximity = controller.timeProximityGroups;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildSummaryCard(
                  label: "Duplicates",
                  count: controller.duplicatesFound,
                  icon: Icons.copy,
                  color: Colors.orange,
                  selected:
                      controller.activeFilter == SmartCleanFilter.duplicates,
                  onTap: () => controller.setActiveFilter(
                    controller.activeFilter == SmartCleanFilter.duplicates
                        ? SmartCleanFilter.all
                        : SmartCleanFilter.duplicates,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildSummaryCard(
                  label: "Blurry",
                  count: controller.blurryFound,
                  icon: Icons.blur_on,
                  color: Colors.red,
                  selected: controller.activeFilter == SmartCleanFilter.blurry,
                  onTap: () => controller.setActiveFilter(
                    controller.activeFilter == SmartCleanFilter.blurry
                        ? SmartCleanFilter.all
                        : SmartCleanFilter.blurry,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildSummaryCard(
                  label: "Similar",
                  count: controller.similarFound,
                  icon: Icons.photo_library,
                  color: Colors.blue,
                  selected: controller.activeFilter == SmartCleanFilter.similar,
                  onTap: () => controller.setActiveFilter(
                    controller.activeFilter == SmartCleanFilter.similar
                        ? SmartCleanFilter.all
                        : SmartCleanFilter.similar,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildSummaryCard(
                  label: "Bad Photos",
                  count: controller.badPhotosFound,
                  icon: Icons.thumb_down,
                  color: Colors.purple,
                  selected: controller.activeFilter == SmartCleanFilter.bad,
                  onTap: () => controller.setActiveFilter(
                    controller.activeFilter == SmartCleanFilter.bad
                        ? SmartCleanFilter.all
                        : SmartCleanFilter.bad,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildSummaryCard(
                  label: "Taken Close Together",
                  count: controller.timeProximityFound,
                  icon: Icons.access_time,
                  color: Colors.teal,
                  selected: controller.activeFilter ==
                      SmartCleanFilter.timeProximity,
                  onTap: () => controller.setActiveFilter(
                    controller.activeFilter == SmartCleanFilter.timeProximity
                        ? SmartCleanFilter.all
                        : SmartCleanFilter.timeProximity,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (duplicates.isNotEmpty &&
              (controller.activeFilter == SmartCleanFilter.all ||
                  controller.activeFilter == SmartCleanFilter.duplicates)) ...[
            _buildSectionHeader("Duplicate Photos", duplicates.length),
            const SizedBox(height: 12),
            _buildBatchDeleteButton(
              "Delete All Duplicates",
              () {
                final allDuplicates = <AssetEntity>[];
                for (final entry in duplicates) {
                  allDuplicates.addAll(entry.value);
                }
                _openCarousel(
                  context,
                  controller,
                  allDuplicates,
                  "All Duplicates",
                );
              },
            ),
            const SizedBox(height: 12),
            ...duplicates.map(
              (entry) => _buildDuplicateGroupTile(
                context,
                controller,
                entry.value,
                entry.key,
              ),
            ),
            const SizedBox(height: 24),
          ],
          if (blurry.isNotEmpty &&
              (controller.activeFilter == SmartCleanFilter.all ||
                  controller.activeFilter == SmartCleanFilter.blurry)) ...[
            _buildSectionHeader("Blurry Photos", blurry.length),
            const SizedBox(height: 12),
            _buildBatchDeleteButton(
              "Delete All Blurry Photos",
              () => _openCarousel(
                context,
                controller,
                blurry.map((e) => e.key).toList(),
                "Blurry Photos",
              ),
            ),
            const SizedBox(height: 12),
            ...blurry.map(
              (entry) => _buildBlurryPhotoTile(
                context,
                controller,
                entry.key,
                entry.value,
              ),
            ),
            const SizedBox(height: 24),
          ],
          if (similar.isNotEmpty &&
              (controller.activeFilter == SmartCleanFilter.all ||
                  controller.activeFilter == SmartCleanFilter.similar)) ...[
            _buildSectionHeader("Similar Photos", similar.length),
            const SizedBox(height: 12),
            _buildBatchDeleteButton(
              "Delete All Similar Photos",
              () {
                final allSimilar = <AssetEntity>[];
                for (final group in similar) {
                  allSimilar.addAll(group);
                }
                _openCarousel(
                  context,
                  controller,
                  allSimilar,
                  "All Similar Photos",
                );
              },
            ),
            const SizedBox(height: 12),
            ...similar.asMap().entries.map(
                  (entry) => _buildSimilarGroupTile(
                    context,
                    controller,
                    entry.value,
                    entry.key,
                  ),
                ),
          ],
          if (badPhotos.isNotEmpty &&
              (controller.activeFilter == SmartCleanFilter.all ||
                  controller.activeFilter == SmartCleanFilter.bad)) ...[
            _buildSectionHeader("Bad Photos", badPhotos.length),
            const SizedBox(height: 12),
            _buildBatchDeleteButton(
              "Delete All Bad Photos",
              () => _openCarousel(
                context,
                controller,
                badPhotos.map((info) => info.asset).toList(),
                "Bad Photos",
              ),
            ),
            const SizedBox(height: 12),
            ...badPhotos.map(
              (info) => _buildBadPhotoTile(
                context,
                controller,
                info,
              ),
            ),
            const SizedBox(height: 24),
          ],
          if (timeProximity.isNotEmpty &&
              (controller.activeFilter == SmartCleanFilter.all ||
                  controller.activeFilter ==
                      SmartCleanFilter.timeProximity)) ...[
            _buildSectionHeader("Taken Close Together", timeProximity.length),
            const SizedBox(height: 12),
            _buildBatchDeleteButton(
              "Delete All Time Proximity Photos",
              () {
                final allPhotos = <AssetEntity>[];
                for (final group in timeProximity) {
                  allPhotos.addAll(group.photos);
                }
                _openCarousel(
                  context,
                  controller,
                  allPhotos,
                  "All Photos Taken Close Together",
                );
              },
            ),
            const SizedBox(height: 12),
            ...timeProximity.asMap().entries.map(
                  (entry) => _buildTimeProximityGroupTile(
                    context,
                    controller,
                    entry.value,
                    entry.key,
                  ),
                ),
            const SizedBox(height: 24),
          ],
          if (duplicates.isEmpty &&
              blurry.isEmpty &&
              similar.isEmpty &&
              badPhotos.isEmpty &&
              timeProximity.isEmpty)
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 64,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "All clean!",
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "No duplicates, blurry, similar, bad, or time proximity photos found",
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Compact filter chip that wraps to prevent overflow
  Widget _buildFilterChip({
    required String label,
    required int count,
    required IconData icon,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? color.withAlphaFraction(0.2)
              : color.withAlphaFraction(0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? color.withAlphaFraction(0.6)
                : color.withAlphaFraction(0.3),
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 6),
            Text(
              count.toString(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: color.withAlphaFraction(0.9),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard({
    required String label,
    required int count,
    required IconData icon,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected
              ? color.withAlphaFraction(0.2)
              : color.withAlphaFraction(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? color.withAlphaFraction(0.6)
                : color.withAlphaFraction(0.3),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(
              count.toString(),
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: color.withAlphaFraction(0.8),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              selected ? "Showing" : "Tap to view",
              style: TextStyle(
                fontSize: 11,
                color: selected
                    ? color.withAlphaFraction(0.9)
                    : color.withAlphaFraction(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, int count) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(width: 8),
        Chip(
          label: Text(count.toString()),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
      ],
    );
  }

  Widget _buildBatchDeleteButton(String label, VoidCallback onPressed) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.auto_awesome),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF7F7FD5),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildDuplicateGroupTile(
    BuildContext context,
    SmartCleanController controller,
    List<AssetEntity> duplicates,
    String hash,
  ) {
    final color = Colors.primaries[hash.hashCode % Colors.primaries.length];
    final firstAsset = duplicates.first;

    return FutureBuilder<Uint8List?>(
      future: firstAsset.thumbnailDataWithSize(const ThumbnailSize(300, 300)),
      builder: (context, snapshot) {
        return _buildGroupTile(
          thumbnail: snapshot.data,
          title: "Duplicate Group",
          subtitle:
              "${duplicates.length} duplicate${duplicates.length > 1 ? 's' : ''} found",
          icon: Icons.copy,
          color: color,
          onTap: () => _openCarousel(
            context,
            controller,
            duplicates,
            "Duplicates",
          ),
        );
      },
    );
  }

  Widget _buildBlurryPhotoTile(
    BuildContext context,
    SmartCleanController controller,
    AssetEntity asset,
    double blurScore,
  ) {
    final color = Colors.primaries[asset.id.hashCode % Colors.primaries.length];

    return FutureBuilder<Uint8List?>(
      future: asset.thumbnailDataWithSize(const ThumbnailSize(300, 300)),
      builder: (context, snapshot) {
        return _buildGroupTile(
          thumbnail: snapshot.data,
          title: "Blurry Photo",
          subtitle:
              "Blur score: ${blurScore.toStringAsFixed(1)} (${blurScore < 30 ? 'Very blurry' : blurScore < 50 ? 'Blurry' : 'Slightly blurry'})",
          icon: Icons.blur_on,
          color: color,
          onTap: () => _openCarousel(
            context,
            controller,
            [asset],
            "Blurry Photos",
          ),
        );
      },
    );
  }

  Widget _buildSimilarGroupTile(
    BuildContext context,
    SmartCleanController controller,
    List<AssetEntity> similarPhotos,
    int index,
  ) {
    final color = Colors.primaries[index % Colors.primaries.length];
    final firstAsset = similarPhotos.first;

    return FutureBuilder<Uint8List?>(
      future: firstAsset.thumbnailDataWithSize(const ThumbnailSize(300, 300)),
      builder: (context, snapshot) {
        return _buildGroupTile(
          thumbnail: snapshot.data,
          title: "Similar Photos",
          subtitle:
              "${similarPhotos.length} similar photo${similarPhotos.length > 1 ? 's' : ''} found",
          icon: Icons.photo_library,
          color: color,
          onTap: () => _openCarousel(
            context,
            controller,
            similarPhotos,
            "Similar Photos",
          ),
        );
      },
    );
  }

  Widget _buildBadPhotoTile(
    BuildContext context,
    SmartCleanController controller,
    BadPhotoInfo info,
  ) {
    final color =
        Colors.primaries[info.asset.id.hashCode % Colors.primaries.length];
    final issues = <String>[];
    if (info.isBlurry) {
      issues.add('Blurry');
    } else {
      // For non-blurry bad photos, show the type based on score
      if (info.badScore <= 30) {
        if (info.badScore <= 15) {
          issues.add('Very poor quality');
        } else {
          issues.add('Low quality');
        }
      }
    }

    return FutureBuilder<Uint8List?>(
      future: info.asset.thumbnailDataWithSize(const ThumbnailSize(300, 300)),
      builder: (context, snapshot) {
        return _buildGroupTile(
          thumbnail: snapshot.data,
          title: "Bad Photo",
          subtitle: issues.join(', '),
          icon: Icons.thumb_down,
          color: color,
          onTap: () => _openCarousel(
            context,
            controller,
            [info.asset],
            "Bad Photos",
          ),
        );
      },
    );
  }

  Widget _buildTimeProximityGroupTile(
    BuildContext context,
    SmartCleanController controller,
    TimeProximityGroup group,
    int index,
  ) {
    final color = Colors.primaries[index % Colors.primaries.length];
    final firstAsset = group.photos.first;
    final timeSpan = group.timeSpan;
    final timeSpanText = timeSpan.inSeconds < 60
        ? "${timeSpan.inSeconds}s"
        : "${timeSpan.inMinutes}m ${timeSpan.inSeconds % 60}s";

    return FutureBuilder<Uint8List?>(
      future: firstAsset.thumbnailDataWithSize(const ThumbnailSize(300, 300)),
      builder: (context, snapshot) {
        return _buildGroupTile(
          thumbnail: snapshot.data,
          title: "Taken Close Together",
          subtitle:
              "${group.count} photo${group.count > 1 ? 's' : ''} taken within $timeSpanText",
          icon: Icons.access_time,
          color: color,
          onTap: () => _openComparisonModeImproved(
            context,
            controller,
            group.photos,
            "Photos Taken Close Together",
          ),
        );
      },
    );
  }

  Widget _buildGroupTile({
    Uint8List? thumbnail,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: Colors.white,
            border: Border.all(color: color.withAlphaFraction(0.2)),
            boxShadow: [
              BoxShadow(
                color: color.withAlphaFraction(0.15),
                blurRadius: 18,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 70,
                height: 70,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: color.withAlphaFraction(0.2),
                ),
                child: thumbnail != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.memory(
                          thumbnail,
                          fit: BoxFit.cover,
                        ),
                      )
                    : const Center(
                        child: Icon(Icons.image, color: Colors.grey),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: 18, color: color),
                        const SizedBox(width: 6),
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey[900],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openCarousel(
    BuildContext context,
    SmartCleanController controller,
    List<AssetEntity> photos,
    String categoryName,
  ) async {
    // Determine category from categoryName
    String category = 'duplicate';
    if (categoryName.toLowerCase().contains('similar')) {
      category = 'similar';
    } else if (categoryName.toLowerCase().contains('blurry')) {
      category = 'blurry';
    } else if (categoryName.toLowerCase().contains('bad')) {
      category = 'bad';
    } else if (categoryName.toLowerCase().contains('time') || 
               categoryName.toLowerCase().contains('close')) {
      category = 'timeProximity';
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClusterComparisonScreen(
          photos: photos,
          groupTitle: categoryName,
          category: category,
        ),
      ),
    );

    if (result == true) {
      await controller.filterTrashFromResults();
    }
  }

  Future<void> _openCompareDelete(
    BuildContext context,
    SmartCleanController controller,
    List<AssetEntity> photos,
    String categoryName,
  ) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClusterComparisonScreen(
          photos: photos,
          groupTitle: categoryName,
          category: 'duplicate', // Default category
        ),
      ),
    );

    if (result == true) {
      await controller.filterTrashFromResults();
    }
  }

  Future<void> _openComparisonMode(
    BuildContext context,
    SmartCleanController controller,
    List<AssetEntity> photos,
    String categoryName,
  ) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ComparisonModeScreen(
          images: photos,
          clusterTitle: categoryName,
          onConfirmDelete: (itemsToDelete) async {
            // Handle deletion through existing services
            // This will be called when user confirms deletion
            if (itemsToDelete.isNotEmpty) {
              // The deletion is handled by the screen itself
              // We just need to refresh the results
              await controller.filterTrashFromResults();
            }
          },
        ),
      ),
    );

    // If items were deleted, refresh results
    if (result != null && result is List && result.isNotEmpty) {
      await controller.filterTrashFromResults();
    }
  }

  Future<void> _openComparisonModeImproved(
    BuildContext context,
    SmartCleanController controller,
    List<AssetEntity> photos,
    String categoryName,
  ) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ComparisonModeScreenImproved(
          images: photos,
          clusterTitle: categoryName,
          onConfirmDelete: (itemsToDelete) async {
            if (itemsToDelete.isNotEmpty) {
              await controller.filterTrashFromResults();
            }
          },
        ),
      ),
    );

    if (result != null && result is List && result.isNotEmpty) {
      await controller.filterTrashFromResults();
    }
  }
}
