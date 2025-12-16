import 'package:photo_manager/photo_manager.dart';

import '../screens/cleaner_screen.dart' show PendingDeletion;
import 'pending_deletions_service.dart';

class TrashService {
  TrashService({
    PendingDeletionsService? storage,
  }) : _storage = storage ?? PendingDeletionsService();

  final PendingDeletionsService _storage;

  Future<List<PendingDeletion>> loadPendingTrash() async {
    final pendingIds = await _storage.loadPendingDeletions();
    if (pendingIds.isEmpty) {
      return [];
    }

    final albums = await PhotoManager.getAssetPathList(onlyAll: true);
    if (albums.isEmpty) {
      throw const TrashException('Unable to access your media library.');
    }

    final allAssetsAlbum = albums.first;
    final pendingIdsSet = pendingIds.toSet();
    final Map<String, AssetEntity> matchedAssets = {};

    int start = 0;
    const int batchSize = 200;

    while (pendingIdsSet.isNotEmpty) {
      final assets = await allAssetsAlbum.getAssetListRange(
        start: start,
        end: start + batchSize,
      );

      if (assets.isEmpty) break;

      for (final asset in assets) {
        if (pendingIdsSet.remove(asset.id)) {
          matchedAssets[asset.id] = asset;
          if (pendingIdsSet.isEmpty) break;
        }
      }

      start += batchSize;
    }

    if (matchedAssets.isEmpty) {
      return [];
    }

    return pendingIds
        .map(
          (id) => matchedAssets[id],
        )
        .whereType<AssetEntity>()
        .map(
          (asset) => PendingDeletion(
            image: asset,
            manualReview: true,
          ),
        )
        .toList();
  }

  Future<void> deleteAll(List<PendingDeletion> items) async {
    if (items.isEmpty) return;

    final pendingIds = items.map((p) => p.image.id).toList();
    final permission = await PhotoManager.requestPermissionExtend();
    if (permission != PermissionState.authorized &&
        permission != PermissionState.limited) {
      throw const TrashException(
        'Permission denied. Items remain in trash.',
      );
    }

    await PhotoManager.editor.deleteWithIds(pendingIds);
    await _storage.clearPendingDeletions();
  }

  Future<void> undo(PendingDeletion pending) async {
    await _storage.removePendingDeletion(pending.image.id.toString());
  }
}

class TrashException implements Exception {
  const TrashException(this.message);
  final String message;

  @override
  String toString() => 'TrashException: $message';
}

