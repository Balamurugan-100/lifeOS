import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_finance/lifeos_finance.dart';

import '../app.dart';
import '../theme/theme_controller.dart';
import '../time/time_format.dart';

enum InsightPeriod {
  today('Today'),
  week('Weekly'),
  month('Monthly');

  const InsightPeriod(this.label);
  final String label;
}

class AllDomainInsights {
  const AllDomainInsights({
    required this.focusSeconds,
    required this.pomodoroSessions,
    required this.totalSessions,
    required this.topFocusedTasks,
    required this.tasksCompleted,
    required this.tasksOpen,
    required this.habitCheckIns,
    required this.habitCount,
    required this.income,
    required this.expense,
    required this.currencySymbol,
  });

  final int focusSeconds;
  final int pomodoroSessions;
  final int totalSessions;
  final List<({String title, int seconds})> topFocusedTasks;
  final int tasksCompleted;
  final int tasksOpen;
  final int habitCheckIns;
  final int habitCount;
  final double income;
  final double expense;
  final String currencySymbol;

  double get netSavings => income - expense;
}

final insightPeriodProvider =
    StateProvider<InsightPeriod>((ref) => InsightPeriod.today);

final insightsExpandedProvider = StateProvider<bool>((ref) => true);

DateTime _periodStartLocal(InsightPeriod period) {
  final today = todayLocal();
  return switch (period) {
    InsightPeriod.today => DateTime(today.year, today.month, today.day),
    InsightPeriod.week =>
      DateTime(today.year, today.month, today.day).subtract(const Duration(days: 6)),
    InsightPeriod.month => DateTime(today.year, today.month, 1),
  };
}

final allDomainInsightsProvider =
    FutureProvider.family<AllDomainInsights, InsightPeriod>((ref, period) async {
  final start = _periodStartLocal(period);
  final now = DateTime.now();

  final taskRepo = await ref.watch(taskRepositoryProvider.future);
  final timeRepo = await ref.watch(timeRepositoryProvider.future);
  final habitRepo = await ref.watch(habitRepositoryProvider.future);
  final financeRepo = await ref.watch(financeRepositoryProvider.future);

  final tasks = await taskRepo.all();
  final sessions = await timeRepo.allTimeSessions();
  final habits = await habitRepo.all();
  final habitEntries = await habitRepo.allEntries();
  final accounts = await financeRepo.getAccounts();
  final transactions = await financeRepo.getTransactions(limit: 10000);

  // Focus insights
  final taskTitles = {for (final t in tasks) t.id: t.title};
  final byTask = <String, int>{};
  int focusSeconds = 0;
  int pomodoroSessions = 0;
  int totalSessions = 0;

  for (final s in sessions) {
    final localStart = s.startedAt.toLocal();
    if (localStart.isBefore(start)) continue;
    totalSessions++;
    if (s.isPomodoro) pomodoroSessions++;
    final secs = s.isRunning
        ? now.difference(localStart).inSeconds.clamp(0, 86400)
        : s.durationSeconds;
    focusSeconds += secs;
    byTask[s.taskId] = (byTask[s.taskId] ?? 0) + secs;
  }

  final topTasks = byTask.entries
      .where((e) => e.value > 0)
      .map((e) => (title: taskTitles[e.key] ?? 'Task', seconds: e.value))
      .toList()
    ..sort((a, b) => b.seconds.compareTo(a.seconds));

  // Task insights
  int tasksCompleted = 0;
  int tasksOpen = 0;
  for (final t in tasks) {
    if (t.deletedAt != null) continue;
    if (t.isCompleted) {
      if (!t.updatedAt.toLocal().isBefore(start)) {
        tasksCompleted++;
      }
    } else {
      tasksOpen++;
    }
  }

  // Habit insights
  int habitCheckIns = 0;
  for (final e in habitEntries) {
    if (!e.date.isBefore(start)) {
      habitCheckIns++;
    }
  }

  // Finance insights
  double income = 0;
  double expense = 0;
  for (final tx in transactions) {
    final localDate = tx.date.toLocal();
    if (localDate.isBefore(start)) continue;
    if (tx.type == TransactionType.income) {
      income += tx.amount;
    } else if (tx.type == TransactionType.expense) {
      expense += tx.amount;
    }
  }

  final currency = accounts.isNotEmpty ? accounts.first.currencySymbol : '₹';

  return AllDomainInsights(
    focusSeconds: focusSeconds,
    pomodoroSessions: pomodoroSessions,
    totalSessions: totalSessions,
    topFocusedTasks: topTasks.take(3).toList(),
    tasksCompleted: tasksCompleted,
    tasksOpen: tasksOpen,
    habitCheckIns: habitCheckIns,
    habitCount: habits.length,
    income: income,
    expense: expense,
    currencySymbol: currency,
  );
});

class InsightsSection extends ConsumerWidget {
  const InsightsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(insightPeriodProvider);
    final expanded = ref.watch(insightsExpandedProvider);
    final insightsAsync = ref.watch(allDomainInsightsProvider(period));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      key: const Key('insights-section'),
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? LifeOSPalette.surfaceCard : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? LifeOSPalette.borderDark.withValues(alpha: 0.7)
              : Colors.grey.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                key: const Key('insights-collapse-btn'),
                onTap: () => ref.read(insightsExpandedProvider.notifier).state =
                    !expanded,
                borderRadius: BorderRadius.circular(8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.insights_rounded, size: 18, color: LifeOSPalette.teal),
                    const SizedBox(width: 8),
                    const Text(
                      'Insights',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: isDark ? Colors.white54 : Colors.black45,
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (expanded)
                SegmentedButton<InsightPeriod>(
                key: const Key('insights-period-toggle'),
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
                segments: [
                  for (final p in InsightPeriod.values)
                    ButtonSegment<InsightPeriod>(
                      value: p,
                      label: Text(p.label),
                    ),
                ],
                selected: {period},
                onSelectionChanged: (sel) {
                  ref.read(insightPeriodProvider.notifier).state = sel.first;
                },
              ),
            ],
          ),
          if (expanded) ...[
            const SizedBox(height: 14),
            insightsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (err, _) => Text('Could not load insights: $err'),
            data: (data) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _InsightTile(
                        tileKey: const Key('insight-focus'),
                        icon: Icons.timer_rounded,
                        accent: LifeOSPalette.teal,
                        label: 'Focus',
                        value: data.focusSeconds == 0
                            ? '0m'
                            : formatTracked(Duration(seconds: data.focusSeconds)),
                        sub: '${data.pomodoroSessions} pomo · ${data.totalSessions} total',
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _InsightTile(
                        tileKey: const Key('insight-tasks'),
                        icon: Icons.check_circle_outline_rounded,
                        accent: LifeOSPalette.slate,
                        label: 'Tasks',
                        value: '${data.tasksCompleted} done',
                        sub: '${data.tasksOpen} remaining',
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _InsightTile(
                        tileKey: const Key('insight-habits'),
                        icon: Icons.local_fire_department_rounded,
                        accent: LifeOSPalette.sage,
                        label: 'Habits',
                        value: '${data.habitCheckIns} check-ins',
                        sub: '${data.habitCount} active habits',
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _InsightTile(
                        tileKey: const Key('insight-finance'),
                        icon: Icons.account_balance_wallet_rounded,
                        accent: LifeOSPalette.clay,
                        label: 'Finance',
                        value:
                            '${data.netSavings >= 0 ? '+' : '-'}${data.currencySymbol}${data.netSavings.abs().toStringAsFixed(0)}',
                        sub:
                            'In ${data.currencySymbol}${data.income.toStringAsFixed(0)} · Out ${data.currencySymbol}${data.expense.toStringAsFixed(0)}',
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
                if (data.topFocusedTasks.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Top focused',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final top in data.topFocusedTasks)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: LifeOSPalette.teal.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${top.title} · ${formatTracked(Duration(seconds: top.seconds))}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          ],
        ],
      ),
    );
  }
}

class _InsightTile extends StatelessWidget {
  const _InsightTile({
    required this.tileKey,
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    required this.sub,
    required this.isDark,
  });

  final Key tileKey;
  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final String sub;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: tileKey,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.10 : 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}
