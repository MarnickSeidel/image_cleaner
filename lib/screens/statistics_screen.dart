import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../controllers/preferences_controller.dart';
import '../utils/color_extensions.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  StorageBreakdown? _storageBreakdown;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    // Load in background without blocking UI
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadStorageBreakdown();
    });
  }

  Future<void> _loadStorageBreakdown() async {
    setState(() => _isLoading = true);
    
    try {
      final breakdown = await _calculateStorageBreakdown();
      if (mounted) {
        setState(() {
          _storageBreakdown = breakdown;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading storage breakdown: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<StorageBreakdown> _calculateStorageBreakdown() async {
    double photosSize = 0;
    double videosSize = 0;
    double screenshotsSize = 0;
    double filesSize = 0;
    double instagramSize = 0;
    double whatsappSize = 0;
    double downloadsSize = 0;

    try {
      // Get all albums
      final allAlbums = await PhotoManager.getAssetPathList(onlyAll: true);
      if (allAlbums.isEmpty) {
        return StorageBreakdown(
          photosSize: 0,
          videosSize: 0,
          screenshotsSize: 0,
          filesSize: 0,
          instagramSize: 0,
          whatsappSize: 0,
          downloadsSize: 0,
        );
      }

      final allAssetsAlbum = allAlbums.first;
      
      // Reduced sample size for faster loading - lazy load approach
      // Sample fewer assets initially, then calculate
      const sampleSize = 100; // Reduced from 500 for faster initial load
      
      // Load in batches with yields to keep UI responsive
      final assets = await allAssetsAlbum.getAssetListRange(start: 0, end: sampleSize);
      
      // Process in smaller chunks to avoid blocking
      const chunkSize = 20;
      
      // Count by type in sample
      int photosCount = 0;
      int videosCount = 0;
      int screenshotsCount = 0;
      int filesCount = 0;
      int instagramCount = 0;
      int whatsappCount = 0;
      int downloadsCount = 0;
      
      double photosSampleSize = 0;
      double videosSampleSize = 0;
      double screenshotsSampleSize = 0;
      double filesSampleSize = 0;
      double instagramSampleSize = 0;
      double whatsappSampleSize = 0;
      double downloadsSampleSize = 0;

      // Process assets in chunks with periodic yields to keep UI responsive
      for (int i = 0; i < assets.length; i++) {
        // Yield every chunkSize items to keep UI responsive
        if (i > 0 && i % chunkSize == 0) {
          await Future.delayed(const Duration(milliseconds: 10));
          if (!mounted) break;
        }
        
        final asset = assets[i];
        
        // Try to get file size quickly, skip if unavailable
        try {
          final file = await asset.file.timeout(
            const Duration(seconds: 2),
            onTimeout: () => null,
          );
          if (file == null) continue;
          
          final size = file.lengthSync().toDouble();
          final path = asset.relativePath?.toLowerCase() ?? '';
          final title = asset.title?.toLowerCase() ?? '';
          
          // Check for app-specific folders
          if (path.contains('instagram') || title.contains('instagram')) {
            instagramCount++;
            instagramSampleSize += size;
          } else if (path.contains('whatsapp') || title.contains('whatsapp')) {
            whatsappCount++;
            whatsappSampleSize += size;
          } else if (path.contains('download') || title.contains('download')) {
            downloadsCount++;
            downloadsSampleSize += size;
          } else if (path.contains('screenshot') || title.contains('screenshot')) {
            screenshotsCount++;
            screenshotsSampleSize += size;
          } else if (asset.type == AssetType.video) {
            videosCount++;
            videosSampleSize += size;
          } else if (asset.type == AssetType.other || asset.type == AssetType.audio) {
            filesCount++;
            filesSampleSize += size;
          } else if (asset.type == AssetType.image) {
            photosCount++;
            photosSampleSize += size;
          }
        } catch (e) {
          // Skip assets that can't be processed quickly
          debugPrint('Skipping asset due to error: $e');
          continue;
        }
      }

      // Get total counts
      final totalCount = await allAssetsAlbum.assetCountAsync;
      
      if (assets.isNotEmpty && totalCount > 0) {
        // Calculate average sizes and extrapolate
        final scaleFactor = totalCount / assets.length;
        
        if (photosCount > 0) {
          photosSize = (photosSampleSize / photosCount) * (photosCount * scaleFactor);
        }
        if (videosCount > 0) {
          videosSize = (videosSampleSize / videosCount) * (videosCount * scaleFactor);
        }
        if (screenshotsCount > 0) {
          screenshotsSize = (screenshotsSampleSize / screenshotsCount) * (screenshotsCount * scaleFactor);
        }
        if (filesCount > 0) {
          filesSize = (filesSampleSize / filesCount) * (filesCount * scaleFactor);
        }
        if (instagramCount > 0) {
          instagramSize = (instagramSampleSize / instagramCount) * (instagramCount * scaleFactor);
        }
        if (whatsappCount > 0) {
          whatsappSize = (whatsappSampleSize / whatsappCount) * (whatsappCount * scaleFactor);
        }
        if (downloadsCount > 0) {
          downloadsSize = (downloadsSampleSize / downloadsCount) * (downloadsCount * scaleFactor);
        }
      }
    } catch (e) {
      debugPrint('Error calculating storage breakdown: $e');
    }

    return StorageBreakdown(
      photosSize: photosSize,
      videosSize: videosSize,
      screenshotsSize: screenshotsSize,
      filesSize: filesSize,
      instagramSize: instagramSize,
      whatsappSize: whatsappSize,
      downloadsSize: downloadsSize,
    );
  }

  String _formatBytes(double bytes) {
    if (bytes < 1024) {
      return "${bytes.toStringAsFixed(0)} B";
    } else if (bytes < 1024 * 1024) {
      return "${(bytes / 1024).toStringAsFixed(1)} KB";
    } else if (bytes < 1024 * 1024 * 1024) {
      return "${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB";
    } else {
      return "${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB";
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PreferencesController>();
    final prefs = controller.preferences;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text("Storage Heatmap"),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _storageBreakdown == null
              ? const Center(child: Text("Unable to load storage data"))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Hero card with "Hi name"
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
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
                          children: [
                            Text(
                              "Hi ${prefs.displayName} 👋",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _isLoading 
                                  ? "Analyzing storage..."
                                  : "Where your storage went",
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Storage breakdown with pie chart
                      if (_storageBreakdown != null) ...[
                        _buildStorageHeatmap(_storageBreakdown!),
                        const SizedBox(height: 24),
                        // Storage items list
                        _buildStorageList(_storageBreakdown!),
                      ] else
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(48),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withAlphaFraction(0.05),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Column(
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 16),
                              Text(
                                "Loading storage breakdown...",
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildStorageHeatmap(StorageBreakdown breakdown) {
    final totalSize = breakdown.totalSize;
    if (totalSize == 0) {
      return const Center(child: Text("No storage data available"));
    }

    final items = breakdown.items
      ..removeWhere((item) => item.size == 0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlphaFraction(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Circular pie chart visualization
          SizedBox(
            width: 200,
            height: 200,
            child: CustomPaint(
              painter: StoragePieChartPainter(items),
            ),
          ),
          const SizedBox(height: 24),
          // Legend
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: items.map((item) {
              final percentage = (item.size / totalSize * 100);
              return _buildLegendItem(item, percentage);
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(StorageItem item, double percentage) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: item.color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          "${item.label}: ${_formatBytes(item.size)} (${percentage.toStringAsFixed(1)}%)",
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildStorageList(StorageBreakdown breakdown) {
    final items = breakdown.items
      ..sort((a, b) => b.size.compareTo(a.size))
      ..removeWhere((item) => item.size == 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Storage Breakdown",
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        ...items.map((item) => _StorageItemCard(item: item, formatBytes: _formatBytes)),
      ],
    );
  }
}

class StorageBreakdown {
  final double photosSize;
  final double videosSize;
  final double screenshotsSize;
  final double filesSize;
  final double instagramSize;
  final double whatsappSize;
  final double downloadsSize;

  StorageBreakdown({
    required this.photosSize,
    required this.videosSize,
    required this.screenshotsSize,
    required this.filesSize,
    required this.instagramSize,
    required this.whatsappSize,
    required this.downloadsSize,
  });

  double get totalSize =>
      photosSize + videosSize + screenshotsSize + filesSize + instagramSize + whatsappSize + downloadsSize;

  List<StorageItem> get items => [
        StorageItem(
          label: "Photos",
          size: photosSize,
          color: const Color(0xFF4CAF50),
          icon: Icons.photo,
        ),
        StorageItem(
          label: "Videos",
          size: videosSize,
          color: const Color(0xFF2196F3),
          icon: Icons.videocam,
        ),
        StorageItem(
          label: "Screenshots",
          size: screenshotsSize,
          color: const Color(0xFFFF9800),
          icon: Icons.screenshot,
        ),
        StorageItem(
          label: "Files",
          size: filesSize,
          color: const Color(0xFF9C27B0),
          icon: Icons.description,
        ),
        StorageItem(
          label: "Instagram",
          size: instagramSize,
          color: const Color(0xFFE91E63),
          icon: Icons.camera_alt,
        ),
        StorageItem(
          label: "WhatsApp",
          size: whatsappSize,
          color: const Color(0xFF25D366),
          icon: Icons.chat,
        ),
        StorageItem(
          label: "Downloads",
          size: downloadsSize,
          color: const Color(0xFF607D8B),
          icon: Icons.download,
        ),
      ];
}

class StorageItem {
  final String label;
  final double size;
  final Color color;
  final IconData icon;

  StorageItem({
    required this.label,
    required this.size,
    required this.color,
    required this.icon,
  });
}

class StoragePieChartPainter extends CustomPainter {
  final List<StorageItem> items;
  final double totalSize;

  StoragePieChartPainter(this.items)
      : totalSize = items.fold(0.0, (sum, item) => sum + item.size);

  @override
  void paint(Canvas canvas, Size size) {
    if (totalSize == 0 || items.isEmpty) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 20;

    double startAngle = -1.5708; // Start from top (-90 degrees)

    for (final item in items) {
      if (item.size == 0) continue;
      
      final sweepAngle = (item.size / totalSize) * 6.28318; // 2 * PI

      final paint = Paint()
        ..color = item.color
        ..style = PaintingStyle.fill;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        true,
        paint,
      );

      // Draw border
      final borderPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        true,
        borderPaint,
      );

      startAngle += sweepAngle; // Update for next item
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _StorageItemCard extends StatelessWidget {
  final StorageItem item;
  final String Function(double) formatBytes;

  const _StorageItemCard({
    required this.item,
    required this.formatBytes,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white,
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: item.color.withAlphaFraction(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(item.icon, color: item.color, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatBytes(item.size),
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[600],
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: item.color,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}
