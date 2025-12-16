import 'package:flutter/foundation.dart';

import '../../screens/cleaner_screen.dart' show PendingDeletion;
import '../../services/trash_service.dart';

class TrashController extends ChangeNotifier {
  TrashController({TrashService? service})
      : _service = service ?? TrashService();

  final TrashService _service;

  List<PendingDeletion> _items = [];
  bool _isLoading = false;
  bool _isDeleting = false;
  String? _error;

  List<PendingDeletion> get items => _items;
  bool get isLoading => _isLoading;
  bool get isDeleting => _isDeleting;
  String? get error => _error;
  bool get isEmpty => _items.isEmpty;

  Future<void> loadTrash() async {
    _setLoading(true);
    try {
      _items = await _service.loadPendingTrash();
      _error = null;
    } catch (e) {
      _error = e is Exception ? e.toString() : 'Unknown error';
      _items = [];
    } finally {
      _setLoading(false);
    }
  }

  Future<void> refresh() => loadTrash();

  Future<String?> deleteAll() async {
    if (_isDeleting) return null;
    _isDeleting = true;
    notifyListeners();
    try {
      await _service.deleteAll(_items);
      _items = [];
      return null;
    } catch (e) {
      return e is Exception ? e.toString() : 'Failed to delete items';
    } finally {
      _isDeleting = false;
      notifyListeners();
    }
  }

  Future<void> undo(PendingDeletion pending) async {
    await _service.undo(pending);
    _items = List.from(_items)..remove(pending);
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}

