// Example usage of ComparisonModeScreen
// 
// This file demonstrates how to use the ComparisonModeScreen
// in your app. You can delete this file after reviewing.

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'comparison_mode_screen.dart';

// Example 1: Open comparison mode from a list of duplicate photos
void openComparisonModeExample(BuildContext context, List<AssetEntity> photos) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ComparisonModeScreen(
        images: photos,
        clusterTitle: "Duplicate Photos",
        onConfirmDelete: (itemsToDelete) {
          // Handle deletion callback
          // Items are already added to trash by the screen
          // You can refresh your UI here if needed
          print("Deleted ${itemsToDelete.length} photos");
        },
      ),
    ),
  );
}

// Example 2: Open comparison mode from Smart Clean results
void openFromSmartCleanExample(
  BuildContext context,
  List<AssetEntity> similarPhotos,
) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ComparisonModeScreen(
        images: similarPhotos,
        clusterTitle: "Similar Photos",
      ),
    ),
  ).then((result) {
    // Result is the list of deleted items, or null if cancelled
    if (result != null && result is List && result.isNotEmpty) {
      // Refresh your data here
      print("User deleted ${result.length} photos");
    }
  });
}

// Example 3: Open comparison mode for time proximity group
void openTimeProximityExample(
  BuildContext context,
  List<AssetEntity> photos,
  Duration timeSpan,
) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ComparisonModeScreen(
        images: photos,
        clusterTitle: "Photos taken within ${timeSpan.inSeconds}s",
      ),
    ),
  );
}

