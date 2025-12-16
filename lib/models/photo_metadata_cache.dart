import 'package:hive/hive.dart';

/// Cached metadata for a photo to avoid recomputation
class PhotoMetadataCache extends HiveObject {
  final String assetId;
  final int? fileSize;
  final int? width;
  final int? height;
  final int? modifiedTimestamp; // File modification time in milliseconds
  final String? duplicateHash; // MD5 hash for exact duplicates
  final int? dHash; // Difference hash for similar photos
  final double? blurScore;
  final double? badScore;
  final int? computedTimestamp; // When this cache was computed
  final Map<String, dynamic>? exifData; // Cached EXIF data

  PhotoMetadataCache({
    required this.assetId,
    this.fileSize,
    this.width,
    this.height,
    this.modifiedTimestamp,
    this.duplicateHash,
    this.dHash,
    this.blurScore,
    this.badScore,
    this.computedTimestamp,
    this.exifData,
  });

  /// Check if cache is still valid (file hasn't changed)
  bool isValid(int? currentFileSize, int? currentModifiedTimestamp) {
    if (fileSize == null || currentFileSize == null) return false;
    if (modifiedTimestamp == null || currentModifiedTimestamp == null) {
      return false;
    }
    return fileSize == currentFileSize &&
        modifiedTimestamp == currentModifiedTimestamp;
  }

  /// Check if cache is stale (older than max age)
  bool isStale({int maxAgeDays = 30}) {
    if (computedTimestamp == null) return true;
    final age = DateTime.now().millisecondsSinceEpoch - computedTimestamp!;
    final maxAge = maxAgeDays * 24 * 60 * 60 * 1000;
    return age > maxAge;
  }

  Map<String, dynamic> toMap() {
    return {
      'assetId': assetId,
      'fileSize': fileSize,
      'width': width,
      'height': height,
      'modifiedTimestamp': modifiedTimestamp,
      'duplicateHash': duplicateHash,
      'dHash': dHash,
      'blurScore': blurScore,
      'badScore': badScore,
      'computedTimestamp': computedTimestamp,
      'exifData': exifData,
    };
  }

  factory PhotoMetadataCache.fromMap(Map<String, dynamic> map) {
    return PhotoMetadataCache(
      assetId: map['assetId'] as String,
      fileSize: map['fileSize'] as int?,
      width: map['width'] as int?,
      height: map['height'] as int?,
      modifiedTimestamp: map['modifiedTimestamp'] as int?,
      duplicateHash: map['duplicateHash'] as String?,
      dHash: map['dHash'] as int?,
      blurScore: map['blurScore'] as double?,
      badScore: map['badScore'] as double?,
      computedTimestamp: map['computedTimestamp'] as int?,
      exifData: map['exifData'] as Map<String, dynamic>?,
    );
  }
}

