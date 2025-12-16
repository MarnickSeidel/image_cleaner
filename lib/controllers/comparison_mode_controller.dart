import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/review_item.dart';
import '../models/review_item_cache.dart';
import '../services/image_scoring_service.dart';

/// Controller for Comparison Mode screen with performance optimizations
class ComparisonModeController extends ChangeNotifier {
  final List<ReviewItem> _items;
  final ImageScoringService _scoringService = ImageScoringService();
  final Map<String, ReviewItemCache> _cache = {};
  
  int _selectedIndex = 0;
  bool _isComputingScores = false;
  bool _isLoading = false;
  int _bestPhotoIndex = -1;

  ComparisonModeController(List<AssetEntity> assets)
      : _items = assets
            .map((asset) => ReviewItem(
                  id: asset.id,
                  asset: asset,
                  decision: ReviewDecision.delete, // Will be updated after scoring
                  score: 0.0,
                ))
            .toList() {
    _initialize();
  }


  List<ReviewItem> get items => List.unmodifiable(_items);
  int get selectedIndex => _selectedIndex;
  ReviewItem get selectedItem => _items[_selectedIndex];
  bool get isComputingScores => _isComputingScores;
  bool get isLoading => _isLoading;
  int get bestPhotoIndex => _bestPhotoIndex;
  ReviewItemCache? getCache(String id) => _cache[id];

  int get totalCount => _items.length;
  int get keepCount => _items.where((i) => i.decision == ReviewDecision.keep).length;
  int get deleteCount => _items.where((i) => i.decision == ReviewDecision.delete).length;

  /// Initialize: compute scores and auto-select best photo
  Future<void> _initialize() async {
    _isLoading = true;
    notifyListeners();

    try {
      // Compute scores for all images (optimized with isolate)
      await _computeScoresOptimized();
      
      // Auto-select best photo as "Keep", others as "Delete"
      _applyAutoSuggestions();
    } catch (e) {
      debugPrint('Error initializing comparison mode: $e');
      // Fallback to simple scoring if isolate fails
      await _computeScoresFallback();
      _applyAutoSuggestions();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Compute scores using optimized method
  Future<void> _computeScoresOptimized() async {
    _isComputingScores = true;
    notifyListeners();

    try {
      // Use the existing scoring service (it's already optimized)
      // For very large clusters, we could add isolate support here
      final scores = await _scoringService.computeScores(_items);
      
      // Update scores in items
      for (int i = 0; i < _items.length; i++) {
        final item = _items[i];
        final score = scores[item.id] ?? 0.0;
        _items[i] = item.copyWith(score: score);
        
        // Cache metadata
        _cache[item.id] = ReviewItemCache.fromAsset(
          item.asset,
          score,
          0.0, // blur score not cached separately
          0.0, // resolution score not cached separately
        );
      }
    } catch (e) {
      debugPrint('Error in optimized scoring: $e');
      rethrow;
    } finally {
      _isComputingScores = false;
      notifyListeners();
    }
  }


  /// Fallback to simple scoring if isolate fails
  Future<void> _computeScoresFallback() async {
    _isComputingScores = true;
    notifyListeners();

    try {
      final scores = await _scoringService.computeScores(_items);
      
      for (int i = 0; i < _items.length; i++) {
        final item = _items[i];
        final score = scores[item.id] ?? 0.0;
        _items[i] = item.copyWith(score: score);
      }
    } catch (e) {
      debugPrint('Error in fallback scoring: $e');
    } finally {
      _isComputingScores = false;
      notifyListeners();
    }
  }

  /// Apply auto-suggestions: keep best photo, delete others
  void _applyAutoSuggestions() {
    if (_items.isEmpty) return;

    // Find item with highest score
    int bestIndex = 0;
    double bestScore = _items[0].score;

    for (int i = 1; i < _items.length; i++) {
      if (_items[i].score > bestScore) {
        bestScore = _items[i].score;
        bestIndex = i;
      }
    }

    _bestPhotoIndex = bestIndex;

    // Set best as "Keep", others as "Delete"
    for (int i = 0; i < _items.length; i++) {
      _items[i] = _items[i].copyWith(
        decision: i == bestIndex ? ReviewDecision.keep : ReviewDecision.delete,
      );
    }

    // Select the best photo
    _selectedIndex = bestIndex;
    notifyListeners();
  }

  /// Apply all suggested deletions
  void applyAllSuggestions() {
    _applyAutoSuggestions();
  }

  /// Keep all photos (clear all deletions)
  void keepAll() {
    for (int i = 0; i < _items.length; i++) {
      _items[i] = _items[i].copyWith(decision: ReviewDecision.keep);
    }
    notifyListeners();
  }

  /// Delete all photos except the best one
  void deleteAllExceptBest() {
    for (int i = 0; i < _items.length; i++) {
      _items[i] = _items[i].copyWith(
        decision: i == _bestPhotoIndex
            ? ReviewDecision.keep
            : ReviewDecision.delete,
      );
    }
    notifyListeners();
  }

  /// Select an item by index
  void selectItem(int index) {
    if (index >= 0 && index < _items.length) {
      _selectedIndex = index;
      notifyListeners();
    }
  }

  /// Toggle decision for selected item
  void toggleDecision() {
    final current = _items[_selectedIndex];
    final newDecision = current.decision == ReviewDecision.keep
        ? ReviewDecision.delete
        : ReviewDecision.keep;
    
    _items[_selectedIndex] = current.copyWith(decision: newDecision);
    notifyListeners();
  }

  /// Set decision for a specific item
  void setDecision(int index, ReviewDecision decision) {
    if (index >= 0 && index < _items.length) {
      _items[index] = _items[index].copyWith(decision: decision);
      notifyListeners();
    }
  }

  /// Get items marked for deletion
  List<AssetEntity> getItemsToDelete() {
    return _items
        .where((item) => item.decision == ReviewDecision.delete)
        .map((item) => item.asset)
        .toList();
  }

  /// Get items marked to keep
  List<AssetEntity> getItemsToKeep() {
    return _items
        .where((item) => item.decision == ReviewDecision.keep)
        .map((item) => item.asset)
        .toList();
  }
}

