import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../services/pending_deletions_service.dart';
import '../utils/color_extensions.dart';

class PendingDeletionsCheckScreen extends StatefulWidget {
  final VoidCallback onCompleted;

  const PendingDeletionsCheckScreen({
    super.key,
    required this.onCompleted,
  });

  @override
  State<PendingDeletionsCheckScreen> createState() =>
      _PendingDeletionsCheckScreenState();
}

class _PendingDeletionsCheckScreenState
    extends State<PendingDeletionsCheckScreen> {
  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  bool _isLoading = true;
  bool _hasPending = false;
  int _pendingCount = 0;

  @override
  void initState() {
    super.initState();
    _checkPendingDeletions();
  }

  Future<void> _checkPendingDeletions() async {
    final pendingIds = await _deletionsService.loadPendingDeletions();
    
    if (pendingIds.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasPending = false;
        });
        // No pending deletions, proceed immediately
        widget.onCompleted();
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        _hasPending = true;
        _pendingCount = pendingIds.length;
      });
    }
  }

  Future<void> _deletePendingItems() async {
    if (!mounted) return;
    
    setState(() {
      _isLoading = true;
    });

    try {
      final pendingIds = await _deletionsService.loadPendingDeletions();
      
      if (pendingIds.isEmpty) {
        if (mounted) {
          widget.onCompleted();
        }
        return;
      }

      // Request permission first
      final PermissionState ps = await PhotoManager.requestPermissionExtend();
      if (ps != PermissionState.authorized && ps != PermissionState.limited) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Permission denied. Items remain in trash."),
              duration: Duration(seconds: 3),
            ),
          );
          setState(() {
            _isLoading = false;
          });
        }
        return;
      }

      // Batch delete all pending items
      await PhotoManager.editor.deleteWithIds(pendingIds);

      // Clear persistent storage
      await _deletionsService.clearPendingDeletions();

      if (mounted) {
        // Show success notification
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Deleted $_pendingCount item(s)"),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
        
        // Wait a bit for user to see the notification
        await Future.delayed(const Duration(milliseconds: 500));
        
        widget.onCompleted();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error deleting items: $e"),
            duration: const Duration(seconds: 3),
          ),
        );
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _skipDeletion() async {
    // User chose to keep items in trash - don't delete them
    // Items remain in persistent storage for later
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("$_pendingCount item(s) kept in trash"),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
      
      // Wait a bit for user to see the notification
      await Future.delayed(const Duration(milliseconds: 500));
    }
    
    // Proceed without deleting - items stay in trash
    widget.onCompleted();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Colors.grey[50],
        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (!_hasPending) {
      return const SizedBox.shrink();
    }

    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlphaFraction(0.1),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.delete_outline,
                      size: 64,
                      color: Colors.orange[600],
                    ),
                    const SizedBox(height: 24),
                    Text(
                      "Pending Deletions",
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[800],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      "You have $_pendingCount item(s) in the trash.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Would you like to delete them now, or keep them in trash?",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[500],
                      ),
                    ),
                    const SizedBox(height: 32),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _deletePendingItems,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF5F6D),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          "Delete All",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _skipDeletion,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          "Keep in Trash",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey[700],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

