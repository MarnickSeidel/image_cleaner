import 'dart:convert';

enum TrashMode { autoDestruct, manualConfirm }

class CleanerPreferences {
  final bool completedOnboarding;
  final String displayName;
  final String vibe;
  final TrashMode trashMode;
  final int autoDestructSeconds;
  final int totalCleanedItems;
  final double totalSavedBytes;
  final bool swipeLeftToDelete; // true = left delete, false = right delete

  const CleanerPreferences({
    required this.completedOnboarding,
    required this.displayName,
    required this.vibe,
    required this.trashMode,
    required this.autoDestructSeconds,
    required this.totalCleanedItems,
    required this.totalSavedBytes,
    this.swipeLeftToDelete = true, // default: left = delete
  });

  factory CleanerPreferences.defaults() {
    return const CleanerPreferences(
      completedOnboarding: false,
      displayName: "Space Hero",
      vibe: "Speed Runner",
      trashMode: TrashMode.autoDestruct,
      autoDestructSeconds: 30,
      totalCleanedItems: 0,
      totalSavedBytes: 0.0,
      swipeLeftToDelete: true,
    );
  }

  CleanerPreferences copyWith({
    bool? completedOnboarding,
    String? displayName,
    String? vibe,
    TrashMode? trashMode,
    int? autoDestructSeconds,
    int? totalCleanedItems,
    double? totalSavedBytes,
    bool? swipeLeftToDelete,
  }) {
    return CleanerPreferences(
      completedOnboarding: completedOnboarding ?? this.completedOnboarding,
      displayName: displayName ?? this.displayName,
      vibe: vibe ?? this.vibe,
      trashMode: trashMode ?? this.trashMode,
      autoDestructSeconds: autoDestructSeconds ?? this.autoDestructSeconds,
      totalCleanedItems: totalCleanedItems ?? this.totalCleanedItems,
      totalSavedBytes: totalSavedBytes ?? this.totalSavedBytes,
      swipeLeftToDelete: swipeLeftToDelete ?? this.swipeLeftToDelete,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      "completedOnboarding": completedOnboarding,
      "displayName": displayName,
      "vibe": vibe,
      "trashMode": trashMode.name,
      "autoDestructSeconds": autoDestructSeconds,
      "totalCleanedItems": totalCleanedItems,
      "totalSavedBytes": totalSavedBytes,
      "swipeLeftToDelete": swipeLeftToDelete,
    };
  }

  static CleanerPreferences fromMap(Map<String, dynamic> map) {
    // Handle totalSavedBytes with better type safety for backward compatibility
    double totalSavedBytes = 0.0;
    final savedBytesValue = map["totalSavedBytes"];
    if (savedBytesValue != null) {
      if (savedBytesValue is num) {
        totalSavedBytes = savedBytesValue.toDouble();
      } else if (savedBytesValue is String) {
        totalSavedBytes = double.tryParse(savedBytesValue) ?? 0.0;
      }
    }

    // Handle swipeLeftToDelete with backward compatibility
    bool swipeLeftToDelete = true;
    try {
      if (map.containsKey("swipeLeftToDelete")) {
        final swipeLeftToDeleteValue = map["swipeLeftToDelete"];
        if (swipeLeftToDeleteValue != null) {
          if (swipeLeftToDeleteValue is bool) {
            swipeLeftToDelete = swipeLeftToDeleteValue;
          } else if (swipeLeftToDeleteValue is String) {
            swipeLeftToDelete = swipeLeftToDeleteValue.toLowerCase() == 'true';
          } else if (swipeLeftToDeleteValue is int) {
            swipeLeftToDelete = swipeLeftToDeleteValue != 0;
          }
        }
      }
    } catch (e) {
      // If anything goes wrong, default to true
      swipeLeftToDelete = true;
    }

    return CleanerPreferences(
      completedOnboarding: map["completedOnboarding"] as bool? ?? false,
      displayName: map["displayName"] as String? ?? "Space Hero",
      vibe: map["vibe"] as String? ?? "Speed Runner",
      trashMode: _parseTrashMode(map["trashMode"] as String?),
      autoDestructSeconds: map["autoDestructSeconds"] as int? ?? 30,
      totalCleanedItems: map["totalCleanedItems"] as int? ?? 0,
      totalSavedBytes: totalSavedBytes,
      swipeLeftToDelete: swipeLeftToDelete,
    );
  }

  String toJson() => jsonEncode(toMap());

  static CleanerPreferences fromJson(String source) {
    return fromMap(jsonDecode(source) as Map<String, dynamic>);
  }

  static TrashMode _parseTrashMode(String? value) {
    if (value == null) return TrashMode.autoDestruct;
    if (value == TrashMode.manualConfirm.name || value == "manualBlitz") {
      return TrashMode.manualConfirm;
    }
    return TrashMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => TrashMode.autoDestruct,
    );
  }
}
