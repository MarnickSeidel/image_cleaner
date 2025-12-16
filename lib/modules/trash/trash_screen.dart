import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../../screens/cleaner_screen.dart' show PendingDeletion;
import 'trash_controller.dart';

class TrashScreen extends StatelessWidget {
  const TrashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => TrashController()..loadTrash(),
      child: const _TrashView(),
    );
  }
}

class _TrashView extends StatelessWidget {
  const _TrashView();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TrashController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trash'),
        automaticallyImplyLeading: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: controller.isLoading ? null : controller.refresh,
          ),
        ],
      ),
      body: _buildBody(context, controller),
    );
  }

  Widget _buildBody(BuildContext context, TrashController controller) {
    if (controller.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (controller.error != null) {
      return _ErrorState(
        message: controller.error!,
        onRetry: controller.refresh,
      );
    }

    if (controller.isEmpty) {
      return const _EmptyState();
    }

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            itemCount: controller.items.length,
            itemBuilder: (context, index) {
              final pending = controller.items[index];
              return _TrashListTile(
                pending: pending,
                onUndo: () => _handleUndo(context, controller, pending),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: controller.isDeleting
                    ? null
                    : () => _handleDeleteAll(context, controller),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF5F6D),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: controller.isDeleting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : Text(
                        'Delete All (${controller.items.length})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _handleDeleteAll(
      BuildContext context, TrashController controller) async {
    final error = await controller.deleteAll();
    if (error != null) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Deleted items sent to trash'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _handleUndo(
    BuildContext context,
    TrashController controller,
    PendingDeletion pending,
  ) async {
    await controller.undo(pending);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Item kept in trash'),
        duration: Duration(seconds: 2),
      ),
    );
  }
}

class _TrashListTile extends StatelessWidget {
  const _TrashListTile({
    required this.pending,
    required this.onUndo,
  });

  final PendingDeletion pending;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: FutureBuilder<Uint8List?>(
        future: pending.image.thumbnailDataWithSize(
          const ThumbnailSize(100, 100),
        ),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const SizedBox(
              width: 50,
              height: 50,
              child: CircularProgressIndicator(strokeWidth: 2),
            );
          }
          return Image.memory(
            snapshot.data!,
            width: 50,
            height: 50,
            fit: BoxFit.cover,
          );
        },
      ),
      title: Text(
        pending.image.title ?? 'Untitled',
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        pending.manualReview ? 'Manual review' : 'Auto deletion',
      ),
      trailing: IconButton(
        icon: const Icon(Icons.undo, color: Colors.orange),
        onPressed: onUndo,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.inbox_outlined,
            size: 72,
            color: Colors.grey,
          ),
          const SizedBox(height: 12),
          const Text(
            'Trash is empty',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Go back'),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.redAccent),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              message,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: onRetry,
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

