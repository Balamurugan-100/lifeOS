import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app.dart';
import '../navigation/finance/mutual_funds_service.dart';
import '../theme/theme_controller.dart';

class WeeklyReviewScreen extends ConsumerStatefulWidget {
  const WeeklyReviewScreen({super.key});

  static const prefKey = 'home.weekly_reviews_v1';

  @override
  ConsumerState<WeeklyReviewScreen> createState() => _WeeklyReviewScreenState();
}

class _WeeklyReviewScreenState extends ConsumerState<WeeklyReviewScreen> {
  final TextEditingController _intentionController = TextEditingController();
  bool _clearedTasks = false;
  bool _reviewedHabits = false;
  bool _reviewedFinance = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _intentionController.dispose();
    super.dispose();
  }

  String _weekKey(DateTime date) {
    final monday = date.subtract(Duration(days: date.weekday - 1));
    return isoDate(monday);
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(WeeklyReviewScreen.prefKey);
    if (raw != null) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final entry = map[_weekKey(todayLocal())] as Map<String, dynamic>?;
        if (entry != null) {
          _clearedTasks = entry['clearedTasks'] as bool? ?? false;
          _reviewedHabits = entry['reviewedHabits'] as bool? ?? false;
          _reviewedFinance = entry['reviewedFinance'] as bool? ?? false;
          _intentionController.text = entry['intention'] as String? ?? '';
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic> all = {};
    final raw = prefs.getString(WeeklyReviewScreen.prefKey);
    if (raw != null) {
      try {
        all = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }
    all[_weekKey(todayLocal())] = {
      'clearedTasks': _clearedTasks,
      'reviewedHabits': _reviewedHabits,
      'reviewedFinance': _reviewedFinance,
      'intention': _intentionController.text.trim(),
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    };
    await prefs.setString(WeeklyReviewScreen.prefKey, jsonEncode(all));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Weekly review saved')),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly Review')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : FutureBuilder<({int overdue, int habits, int pendingSips})>(
              future: () async {
                final today = todayLocal();
                final tasks = await (await ref.read(taskRepositoryProvider.future)).all();
                final overdue = tasks.where((t) => t.isOverdue(today)).length;
                final habits = await (await ref.read(habitRepositoryProvider.future)).all();
                final mfs = await MutualFundsService().loadAll();
                final pendingSips = mfs
                    .where((m) => m.monthlySip > 0 && !m.isSipLoggedFor(today))
                    .length;
                return (
                  overdue: overdue,
                  habits: habits.length,
                  pendingSips: pendingSips,
                );
              }(),
              builder: (context, snap) {
                final stats = snap.data;
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const Text(
                      '5-Minute Reset',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Close out the week cleanly and pick one focus for next week.',
                      style: TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    CheckboxListTile(
                      value: _clearedTasks,
                      activeColor: LifeOSPalette.teal,
                      onChanged: (v) => setState(() => _clearedTasks = v ?? false),
                      title: const Text('1. Clear or reschedule overdue tasks'),
                      subtitle: Text(
                        stats == null
                            ? 'Loading...'
                            : '${stats.overdue} overdue task(s) right now',
                      ),
                    ),
                    CheckboxListTile(
                      value: _reviewedHabits,
                      activeColor: LifeOSPalette.teal,
                      onChanged: (v) => setState(() => _reviewedHabits = v ?? false),
                      title: const Text('2. Review habit consistency'),
                      subtitle: Text(
                        stats == null
                            ? 'Loading...'
                            : '${stats.habits} active habit(s) tracked',
                      ),
                    ),
                    CheckboxListTile(
                      value: _reviewedFinance,
                      activeColor: LifeOSPalette.teal,
                      onChanged: (v) => setState(() => _reviewedFinance = v ?? false),
                      title: const Text('3. Check budgets & monthly SIPs'),
                      subtitle: Text(
                        stats == null
                            ? 'Loading...'
                            : '${stats.pendingSips} SIP(s) pending this month',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('weeklyIntentionField'),
                      controller: _intentionController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: '4. Main focus for next week',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      key: const Key('saveWeeklyReviewBtn'),
                      onPressed: _save,
                      child: const Text('Complete Weekly Review'),
                    ),
                  ],
                );
              },
            ),
    );
  }
}
