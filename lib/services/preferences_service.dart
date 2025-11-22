import 'package:shared_preferences/shared_preferences.dart';

import '../models/cleaner_preferences.dart';

class PreferencesService {
  static const _storageKey = "cleaner_preferences";

  Future<CleanerPreferences> loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = prefs.getString(_storageKey);
    if (payload == null) {
      return CleanerPreferences.defaults();
    }

    try {
      return CleanerPreferences.fromJson(payload);
    } catch (_) {
      return CleanerPreferences.defaults();
    }
  }

  Future<void> savePreferences(CleanerPreferences preferences) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, preferences.toJson());
  }
}

