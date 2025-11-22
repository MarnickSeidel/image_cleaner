import 'package:flutter/foundation.dart';

import '../models/cleaner_preferences.dart';
import '../services/preferences_service.dart';

class PreferencesController extends ChangeNotifier {
  PreferencesController(this._service);

  final PreferencesService _service;
  CleanerPreferences _preferences = CleanerPreferences.defaults();

  CleanerPreferences get preferences => _preferences;

  Future<void> load() async {
    _preferences = await _service.loadPreferences();
    notifyListeners();
  }

  Future<void> completeOnboarding({
    required String displayName,
    required String vibe,
    required TrashMode trashMode,
    required int autoDestructSeconds,
  }) async {
    _preferences = _preferences.copyWith(
      displayName: displayName,
      vibe: vibe,
      trashMode: trashMode,
      autoDestructSeconds: autoDestructSeconds,
      completedOnboarding: true,
    );
    await _persist();
  }

  Future<void> updateTrashMode(TrashMode mode) async {
    _preferences = _preferences.copyWith(trashMode: mode);
    await _persist();
  }

  Future<void> updateAutoDestructDelay(int seconds) async {
    _preferences = _preferences.copyWith(autoDestructSeconds: seconds);
    await _persist();
  }

  Future<void> incrementCleanedItems() async {
    _preferences = _preferences.copyWith(
      totalCleanedItems: _preferences.totalCleanedItems + 1,
    );
    await _persist();
  }

  Future<void> addSavedBytes(double bytes) async {
    _preferences = _preferences.copyWith(
      totalSavedBytes: _preferences.totalSavedBytes + bytes,
    );
    await _persist();
  }

  Future<void> updateSwipeDirection(bool swipeLeftToDelete) async {
    _preferences = _preferences.copyWith(swipeLeftToDelete: swipeLeftToDelete);
    await _persist();
  }

  Future<void> resetOnboarding() async {
    _preferences = CleanerPreferences.defaults();
    await _persist();
  }

  Future<void> _persist() async {
    await _service.savePreferences(_preferences);
    notifyListeners();
  }
}

