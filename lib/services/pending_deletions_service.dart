import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PendingDeletionsService {
  static const String _key = 'pending_deletions';

  Future<List<String>> loadPendingDeletions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_key);
      if (jsonString == null) return [];
      
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList.map((e) => e.toString()).toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> savePendingDeletions(List<String> assetIds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(assetIds));
      debugPrint('Saved ${assetIds.length} pending deletions to storage');
    } catch (e) {
      debugPrint('Error saving pending deletions: $e');
      rethrow;
    }
  }

  Future<void> addPendingDeletion(String assetId) async {
    try {
      final current = await loadPendingDeletions();
      if (!current.contains(assetId)) {
        current.add(assetId);
        await savePendingDeletions(current);
        debugPrint('Added asset $assetId to pending deletions. Total: ${current.length}');
      } else {
        debugPrint('Asset $assetId already in pending deletions');
      }
    } catch (e) {
      debugPrint('Error in addPendingDeletion: $e');
      rethrow;
    }
  }

  Future<void> removePendingDeletion(String assetId) async {
    final current = await loadPendingDeletions();
    current.remove(assetId);
    await savePendingDeletions(current);
  }

  Future<void> clearPendingDeletions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (e) {
      // Ignore errors
    }
  }
}

