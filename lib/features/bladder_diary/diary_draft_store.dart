import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device storage for a diary, scoped to the patient and the current session.
class DiaryDraftStore {
  DiaryDraftStore(this.userId) : _generation = _sessionGeneration;

  static const _prefix = 'bladder_diary_draft';
  static int _sessionGeneration = 0;
  static Future<void>? _writes;

  final String userId;
  final int _generation;
  String get _key => '$_prefix.$userId';
  bool get isCurrent => _generation == _sessionGeneration;

  Future<void> save(Map<String, dynamic> draft) {
    return _enqueue((prefs) async {
      if (isCurrent) await prefs.setString(_key, jsonEncode(draft));
    });
  }

  Future<Map<String, dynamic>?> load() async {
    try {
      final pending = _writes;
      if (pending != null) await pending;
      final prefs = await SharedPreferences.getInstance();
      // An unowned draft from an older release cannot be attributed safely.
      if (prefs.containsKey(_prefix)) await prefs.remove(_prefix);
      if (!isCurrent) return null;
      final raw = prefs.getString(_key);
      return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('diary draft restore failed: $e');
      return null;
    }
  }

  static Future<void> clear() {
    // Invalidate existing screens immediately, then clear after queued writes.
    _sessionGeneration++;
    return _enqueue((prefs) async {
      for (final key in prefs.getKeys()) {
        if (key == _prefix || key.startsWith('$_prefix.')) {
          await prefs.remove(key);
        }
      }
    });
  }

  static Future<void> _enqueue(
    Future<void> Function(SharedPreferences) operation,
  ) {
    final previous = _writes;
    late final Future<void> write;
    write = () async {
      try {
        if (previous != null) await previous;
        await operation(await SharedPreferences.getInstance());
      } catch (e) {
        debugPrint('diary draft storage failed: $e');
      } finally {
        if (identical(_writes, write)) _writes = null;
      }
    }();
    _writes = write;
    return write;
  }
}
