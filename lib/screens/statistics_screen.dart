import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/preferences_controller.dart';
import '../models/cleaner_preferences.dart';
import '../utils/color_extensions.dart';

class StatisticsScreen extends StatelessWidget {
  const StatisticsScreen({super.key});

  String _formatBytes(double bytes) {
    if (bytes < 1024) {
      return "${bytes.toStringAsFixed(2)} B";
    } else if (bytes < 1024 * 1024) {
      return "${(bytes / 1024).toStringAsFixed(2)} KB";
    } else if (bytes < 1024 * 1024 * 1024) {
      return "${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB";
    } else {
      return "${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB";
    }
  }

  String _formatMode(TrashMode mode, int seconds) {
    if (mode == TrashMode.autoDestruct) {
      return "Auto ${seconds}s";
    }
    return "Manual review";
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PreferencesController>();
    final prefs = controller.preferences;

    final totalSavedMB = prefs.totalSavedBytes / (1024 * 1024);
    final filesDeleted = prefs.totalCleanedItems;
    final avgFileSize = filesDeleted > 0
        ? prefs.totalSavedBytes / filesDeleted
        : 0.0;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text("Statistics"),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hero card with total saved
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
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withAlphaFraction(0.15),
                    ),
                    child: const Icon(
                      Icons.savings,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _formatBytes(prefs.totalSavedBytes),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Total storage reclaimed",
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            // Stats grid
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    icon: Icons.delete_outline,
                    label: "Files deleted",
                    value: filesDeleted.toString(),
                    color: const Color(0xFFFF5F6D),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _StatCard(
                    icon: Icons.photo_library,
                    label: "Avg file size",
                    value: _formatBytes(avgFileSize),
                    color: const Color(0xFF45AAF2),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Additional info cards
            _InfoCard(
              icon: Icons.verified,
              title: "Total wins",
              value: filesDeleted.toString(),
              subtitle: "Items marked for deletion",
            ),
            const SizedBox(height: 12),
            _InfoCard(
              icon: Icons.bolt,
              title: "Current mode",
              value: _formatMode(prefs.trashMode, prefs.autoDestructSeconds),
              subtitle: "Your cleanup style",
            ),
            const SizedBox(height: 12),
            _InfoCard(
              icon: Icons.person,
              title: "Profile",
              value: prefs.displayName,
              subtitle: "Your vibe: ${prefs.vibe}",
            ),
            if (filesDeleted > 0) ...[
              const SizedBox(height: 12),
              _InfoCard(
                icon: Icons.trending_up,
                title: "Efficiency",
                value: "${(totalSavedMB / filesDeleted).toStringAsFixed(2)} MB/file",
                subtitle: "Average storage per deleted file",
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white,
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withAlphaFraction(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String subtitle;

  const _InfoCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white,
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: Colors.grey[700]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Colors.grey[500],
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

