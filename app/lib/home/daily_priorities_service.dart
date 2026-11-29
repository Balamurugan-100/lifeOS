import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart' show isoDate, todayLocal;
import 'package:shared_preferences/shared_preferences.dart';

final dailyPrioritiesProvider =
    StateNotifierProvider<DailyPrioritiesNotifier, List<String>>((ref) {
  return DailyPrioritiesNotifier();
});

/// Persists up to 3 "Focus Today" task IDs for the current calendar day.
class DailyPrioritiesNotifier extends StateNotifier<List<String>> {
  DailyPrioritiesNotifier() : super(const []) {
    _load();
  }

  static const int maxPriorities = 3;
  static const _kPrefKey = 'home.daily_priorities_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kPrefKey);
    if (raw == null) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      if (map['date'] == isoDate(todayLocal())) {
        state = (map['ids'] as List?)?.cast<String>() ?? const [];
      } else {
        await prefs.remove(_kPrefKey);
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kPrefKey,
      jsonEncode({
        'date': isoDate(todayLocal()),
        'ids': state,
      }),
    );
  }

  /// Toggles [taskId]. Returns `false` if the 3-task limit is already reached.
  Future<bool> toggle(String taskId) async {
    if (state.contains(taskId)) {
      state = state.where((id) => id != taskId).toList();
      await _save();
      return true;
    }
    if (state.length >= maxPriorities) {
      return false;
    }
    state = [...state, taskId];
    await _save();
    return true;
  }

  Future<void> remove(String taskId) async {
    if (!state.contains(taskId)) return;
    state = state.where((id) => id != taskId).toList();
    await _save();
  }
}
