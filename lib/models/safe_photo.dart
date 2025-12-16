/// Model for storing safe photos in Hive
class SafePhoto {
  final String photoId; // AssetEntity.id
  final DateTime dateMarkedSafe;
  final String? groupId; // Optional, for duplicate groups
  final String? photoPath; // Optional, for reference

  SafePhoto({
    required this.photoId,
    required this.dateMarkedSafe,
    this.groupId,
    this.photoPath,
  });

  Map<String, dynamic> toMap() {
    return {
      'photoId': photoId,
      'dateMarkedSafe': dateMarkedSafe.toIso8601String(),
      'groupId': groupId,
      'photoPath': photoPath,
    };
  }

  factory SafePhoto.fromMap(Map<String, dynamic> map) {
    return SafePhoto(
      photoId: map['photoId'] as String,
      dateMarkedSafe: DateTime.parse(map['dateMarkedSafe'] as String),
      groupId: map['groupId'] as String?,
      photoPath: map['photoPath'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SafePhoto &&
          runtimeType == other.runtimeType &&
          photoId == other.photoId;

  @override
  int get hashCode => photoId.hashCode;
}

