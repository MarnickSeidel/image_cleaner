import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../controllers/preferences_controller.dart';
import '../services/pending_deletions_service.dart';
import '../services/safe_photos_service.dart';
import '../utils/color_extensions.dart';

class CarouselBatchDeleteScreen extends StatefulWidget {
  final List<AssetEntity> photos;
  final String categoryName; // "Duplicates", "Blurry", "Similar", etc.

  const CarouselBatchDeleteScreen({
    super.key,
    required this.photos,
    required this.categoryName,
  });

  @override
  State<CarouselBatchDeleteScreen> createState() =>
      _CarouselBatchDeleteScreenState();
}

class _CarouselBatchDeleteScreenState extends State<CarouselBatchDeleteScreen>
    with TickerProviderStateMixin {
  late PageController _pageController;
  late AnimationController _autoAdvanceController;
  late AnimationController _swipeAnimationController;
  late AnimationController _photoAnimationController;

  int _currentIndex = 0;
  final Set<int> _savedIndices = {}; // Indices of photos saved by user
  final Map<int, Uint8List?> _thumbnails = {};
  bool _isAutoAdvancing = true;
  bool _isDeleting = false;
  bool _isFinished = false;
  Timer? _autoAdvanceTimer;
  Offset _swipeOffset = Offset.zero;
  double _swipeProgress = 0.0; // 0.0 = delete, 1.0 = save

  final PendingDeletionsService _deletionsService = PendingDeletionsService();
  final SafePhotosService _safePhotosService = SafePhotosService();

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _autoAdvanceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _swipeAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _photoAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _loadThumbnails();
    _startAutoAdvance();
  }

  @override
  void dispose() {
    _autoAdvanceTimer?.cancel();
    _pageController.dispose();
    _autoAdvanceController.dispose();
    _swipeAnimationController.dispose();
    _photoAnimationController.dispose();
    super.dispose();
  }

  Future<void> _loadThumbnails() async {
    // Load thumbnails for all photos
    for (int i = 0; i < widget.photos.length; i++) {
      final photo = widget.photos[i];
      try {
        final thumbnail = await photo.thumbnailDataWithSize(
          const ThumbnailSize(800, 800),
          quality: 100,
        );
        if (mounted) {
          setState(() {
            _thumbnails[i] = thumbnail;
          });
        }
      } catch (e) {
        debugPrint('Error loading thumbnail for index $i: $e');
      }
    }
  }

  void _startAutoAdvance() {
    if (!_isAutoAdvancing || _isFinished) return;

    _autoAdvanceTimer?.cancel();
    _autoAdvanceTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted || !_isAutoAdvancing || _isFinished) return;

      if (_currentIndex < widget.photos.length - 1) {
        _goToNextPhoto();
      } else {
        _finishCarousel();
      }
    });
  }

  void _goToNextPhoto() {
    if (_currentIndex >= widget.photos.length - 1) {
      _finishCarousel();
      return;
    }

    setState(() {
      _currentIndex++;
      _swipeOffset = Offset.zero;
      _swipeProgress = 0.0;
    });

    _pageController.nextPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );

    _startAutoAdvance();
  }

  void _handleSwipeUp() {
    if (_isFinished || _isDeleting) return;

    final currentPhoto = widget.photos[_currentIndex];
    
    // Mark photo as safe in persistent storage
    _safePhotosService.markPhotoAsSafe(
      photoId: currentPhoto.id,
      groupId: widget.categoryName, // Use category name as group ID
    );

    // Save this photo
    setState(() {
      _savedIndices.add(_currentIndex);
    });

    // Animate save action (bounce up with checkmark)
    _swipeAnimationController.forward().then((_) {
      // Pause briefly to show the saved state
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) {
          _swipeAnimationController.reset();
          // Move to next photo
          _isAutoAdvancing = true;
          _goToNextPhoto();
        }
      });
    });

    // Pause auto-advance while animating
    _isAutoAdvancing = false;
  }

  void _finishCarousel() {
    if (_isFinished) return;

    setState(() {
      _isFinished = true;
      _isAutoAdvancing = false;
    });

    _autoAdvanceTimer?.cancel();

    // Calculate photos to delete (all except saved ones)
    final photosToDelete = <AssetEntity>[];
    for (int i = 0; i < widget.photos.length; i++) {
      if (!_savedIndices.contains(i)) {
        photosToDelete.add(widget.photos[i]);
      }
    }

    if (photosToDelete.isEmpty) {
      // All photos were saved
      _showCompletionMessage(
        deleted: 0,
        saved: widget.photos.length,
      );
      return;
    }

    // Batch delete photos
    _batchDeletePhotos(photosToDelete);
  }

  Future<void> _batchDeletePhotos(List<AssetEntity> photosToDelete) async {
    setState(() => _isDeleting = true);

    try {
      double totalSavedBytes = 0;
      final controller = context.read<PreferencesController>();

      // Calculate total saved bytes
      for (final photo in photosToDelete) {
        try {
          final file = await photo.file;
          if (file != null) {
            totalSavedBytes += file.lengthSync().toDouble();
          }
        } catch (e) {
          debugPrint('Error getting file size: $e');
        }
      }

      // Save to persistent storage (deferred deletion)
      for (final photo in photosToDelete) {
        await _deletionsService.addPendingDeletion(photo.id.toString());
      }

      // Update statistics
      await controller.addSavedBytes(totalSavedBytes);
      for (int i = 0; i < photosToDelete.length; i++) {
        await controller.incrementCleanedItems();
      }

      final savedCount = _savedIndices.length;
      final deletedCount = photosToDelete.length;

      if (mounted) {
        _showCompletionMessage(
          deleted: deletedCount,
          saved: savedCount,
        );
      }
    } catch (e, stackTrace) {
      debugPrint('Error in batch deletion: $e');
      debugPrint('Stack trace: $stackTrace');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error deleting photos: $e"),
            duration: const Duration(seconds: 3),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isDeleting = false);
      }
    }
  }

  void _showCompletionMessage({required int deleted, required int saved}) {
    final message = StringBuffer();
    if (deleted > 0) {
      message.write("$deleted photo${deleted > 1 ? 's' : ''} sent to trash");
    }
    if (saved > 0) {
      if (message.isNotEmpty) message.write(" • ");
      message.write("$saved photo${saved > 1 ? 's' : ''} saved");
    }
    if (message.isEmpty) {
      message.write("All photos saved!");
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Icon(
          Icons.check_circle,
          color: Colors.green,
          size: 64,
        ),
        content: Text(
          message.toString(),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              Navigator.pop(context, true); // Return to previous screen
            },
            child: const Text("Done"),
          ),
        ],
      ),
    );
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_isFinished || _isDeleting) return;

    // Only allow upward swipes
    if (details.delta.dy < 0) {
      setState(() {
        _swipeOffset += details.delta;
        // Calculate progress: -200px = 0.0, 0px = 1.0
        _swipeProgress = (-_swipeOffset.dy / 200).clamp(0.0, 1.0);
      });

      // Pause auto-advance while swiping
      _isAutoAdvancing = false;
      _autoAdvanceTimer?.cancel();
    }
  }

  void _onPanEnd(DragEndDetails details) {
    if (_isFinished || _isDeleting) return;

    // If swiped up enough (100px), save the photo
    if (_swipeOffset.dy < -100) {
      _handleSwipeUp();
    } else {
      // Snap back
      setState(() {
        _swipeOffset = Offset.zero;
        _swipeProgress = 0.0;
      });
      // Resume auto-advance
      _isAutoAdvancing = true;
      _startAutoAdvance();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.photos.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.categoryName)),
        body: const Center(
          child: Text("No photos found"),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: GestureDetector(
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          child: Stack(
            children: [
              // Photo carousel
              PageView.builder(
                controller: _pageController,
                physics:
                    const NeverScrollableScrollPhysics(), // Disable manual swiping, only auto-advance
                itemCount: widget.photos.length,
                onPageChanged: (index) {
                  setState(() {
                    _currentIndex = index;
                    _swipeOffset = Offset.zero;
                    _swipeProgress = 0.0;
                  });
                  if (_isAutoAdvancing && !_isFinished) {
                    _startAutoAdvance();
                  }
                },
                itemBuilder: (context, index) {
                  return _buildPhotoPage(index);
                },
              ),

              // Top overlay - progress and category name
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withAlphaFraction(0.7),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        widget.categoryName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "${_currentIndex + 1} / ${widget.photos.length}",
                        style: TextStyle(
                          color: Colors.white.withAlphaFraction(0.8),
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (_currentIndex + 1) / widget.photos.length,
                          backgroundColor: Colors.white.withAlphaFraction(0.2),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFF5EFCE8),
                          ),
                          minHeight: 4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom overlay - instructions
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withAlphaFraction(0.8),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Swipe hint
                      if (_swipeProgress > 0.1)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 100),
                          padding: EdgeInsets.only(
                            bottom: 100 * (1 - _swipeProgress),
                          ),
                          child: Opacity(
                            opacity: _swipeProgress,
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.green.withAlphaFraction(0.9),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.check_circle, color: Colors.white),
                                  SizedBox(width: 8),
                                  Text(
                                    "Swipe up to save",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      // Instructions
                      if (_swipeProgress < 0.1)
                        Text(
                          _savedIndices.contains(_currentIndex)
                              ? "✓ Saved! Next photo..."
                              : "Swipe up to save • Wait to delete",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withAlphaFraction(0.9),
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // Loading/Deleting overlay
              if (_isDeleting)
                Container(
                  color: Colors.black.withAlphaFraction(0.8),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Color(0xFF5EFCE8),
                          ),
                        ),
                        SizedBox(height: 16),
                        Text(
                          "Deleting photos...",
                          style: TextStyle(color: Colors.white, fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoPage(int index) {
    final thumbnail = _thumbnails[index];
    final isSaved = _savedIndices.contains(index);
    final isCurrentPhoto = index == _currentIndex;

    return AnimatedBuilder(
      animation: Listenable.merge([
        _swipeAnimationController,
        _photoAnimationController,
      ]),
      builder: (context, child) {
        // Animate swipe up gesture (only for current photo)
        double translateY = 0.0;
        double scale = 1.0;
        double opacity = 1.0;

        if (isCurrentPhoto) {
          // Apply swipe animation to current photo
          translateY = _swipeOffset.dy;

          // If saved, animate up and fade
          if (isSaved && _swipeAnimationController.value > 0) {
            translateY = -200 * _swipeAnimationController.value;
            scale = 1.0 + (0.2 * _swipeAnimationController.value);
            opacity = 1.0 - (_swipeAnimationController.value * 0.5);
          }
        } else if (!isSaved && index < _currentIndex) {
          // Photos that were passed without saving (behind current) - already deleted
          // They stay as is, no animation needed
        }

        return Transform.translate(
          offset: Offset(0, translateY),
          child: Transform.scale(
            scale: scale,
            child: Opacity(
              opacity: opacity,
              child: Container(
                color: Colors.black,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Photo
                    thumbnail != null
                        ? Image.memory(
                            thumbnail,
                            fit: BoxFit.contain,
                          )
                        : Container(
                            color: Colors.grey[900],
                            child: const Center(
                              child: CircularProgressIndicator(),
                            ),
                          ),

                    // Save indicator (green overlay with checkmark)
                    if (isSaved)
                      Positioned.fill(
                        child: Container(
                          color: Colors.green.withAlphaFraction(0.4),
                          child: const Center(
                            child: Icon(
                              Icons.check_circle,
                              color: Colors.green,
                              size: 80,
                            ),
                          ),
                        ),
                      ),

                    // Swipe up hint overlay (only for current photo)
                    if (isCurrentPhoto && _swipeProgress > 0.1 && !isSaved)
                      Positioned.fill(
                        child: Container(
                          color: Colors.green
                              .withAlphaFraction(0.2 * _swipeProgress),
                          child: Center(
                            child: Transform.translate(
                              offset:
                                  Offset(0, _swipeOffset.dy.clamp(-200.0, 0.0)),
                              child: Icon(
                                Icons.arrow_upward,
                                color: Colors.white
                                    .withAlphaFraction(_swipeProgress),
                                size: 60,
                              ),
                            ),
                          ),
                        ),
                      ),

                    // Trash indicator for photos that will be deleted
                    if (isCurrentPhoto &&
                        !isSaved &&
                        _swipeProgress < 0.1 &&
                        !_isAutoAdvancing)
                      Positioned(
                        bottom: 50,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Opacity(
                            opacity: 0.5,
                            child: Icon(
                              Icons.delete_outline,
                              color: Colors.red,
                              size: 40,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
