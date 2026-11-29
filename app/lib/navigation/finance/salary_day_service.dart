import 'package:shared_preferences/shared_preferences.dart';

/// Tracks the user's configured Salary Day (day of month, 1..31) and whether
/// they have planned their monthly budget & savings for the current month.
class SalaryDayService {
  static const _kSalaryDayKey = 'finance.salary_day';
  static const _kLastPlannedMonthKey = 'finance.salary_last_planned_month';
  static const _kLastIncomeKey = 'finance.salary_last_income';
  static const _kLastSavingsKey = 'finance.salary_last_savings';

  static String monthKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';

  Future<int> getSalaryDay() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_kSalaryDayKey) ?? 1;
  }

  Future<void> setSalaryDay(int day) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kSalaryDayKey, day.clamp(1, 31));
  }

  Future<double?> getLastIncome() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_kLastIncomeKey);
  }

  Future<double?> getLastSavings() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_kLastSavingsKey);
  }

  Future<void> savePlanTargets({
    required double income,
    required double savingsGoal,
    required DateTime now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kLastIncomeKey, income);
    await prefs.setDouble(_kLastSavingsKey, savingsGoal);
    await prefs.setString(_kLastPlannedMonthKey, monthKey(now));
  }

  Future<void> markPlannedForMonth(DateTime now) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastPlannedMonthKey, monthKey(now));
  }

  /// True when today is on or after the configured salary day and the user has
  /// not yet planned/dismissed this month's salary budget.
  /// Clamps salary day to the last day of the month (e.g. 31 -> 28 in Feb).
  Future<bool> shouldPromptToday(DateTime now) async {
    final prefs = await SharedPreferences.getInstance();
    final salaryDay = prefs.getInt(_kSalaryDayKey) ?? 1;
    final lastPlanned = prefs.getString(_kLastPlannedMonthKey);
    if (lastPlanned == monthKey(now)) return false;
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final effectiveDay = salaryDay > daysInMonth ? daysInMonth : salaryDay;
    return now.day >= effectiveDay;
  }
}
