import 'dart:convert';

import 'package:lifeos_core/lifeos_core.dart' show newId;
import 'package:shared_preferences/shared_preferences.dart';

class MutualFundHolding {
  const MutualFundHolding({
    required this.id,
    required this.name,
    required this.category,
    required this.monthlySip,
    required this.investedAmount,
    required this.currentValue,
    this.sipDay = 5,
    this.lastSipMonth,
  });

  final String id;
  final String name;
  final String category;
  final double monthlySip;
  final double investedAmount;
  final double currentValue;
  final int sipDay;
  final String? lastSipMonth;

  double get gain => currentValue - investedAmount;
  double get gainPercent =>
      investedAmount > 0 ? (gain / investedAmount) * 100 : 0.0;

  static String monthKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';

  bool isSipLoggedFor(DateTime date) => lastSipMonth == monthKey(date);

  MutualFundHolding copyWith({
    String? name,
    String? category,
    double? monthlySip,
    double? investedAmount,
    double? currentValue,
    int? sipDay,
    String? lastSipMonth,
  }) {
    return MutualFundHolding(
      id: id,
      name: name ?? this.name,
      category: category ?? this.category,
      monthlySip: monthlySip ?? this.monthlySip,
      investedAmount: investedAmount ?? this.investedAmount,
      currentValue: currentValue ?? this.currentValue,
      sipDay: sipDay ?? this.sipDay,
      lastSipMonth: lastSipMonth ?? this.lastSipMonth,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'monthlySip': monthlySip,
        'investedAmount': investedAmount,
        'currentValue': currentValue,
        'sipDay': sipDay,
        'lastSipMonth': lastSipMonth,
      };

  factory MutualFundHolding.fromJson(Map<String, dynamic> json) {
    return MutualFundHolding(
      id: json['id'] as String? ?? newId(),
      name: json['name'] as String? ?? 'Mutual Fund',
      category: json['category'] as String? ?? 'Equity',
      monthlySip: (json['monthlySip'] as num?)?.toDouble() ?? 0.0,
      investedAmount: (json['investedAmount'] as num?)?.toDouble() ?? 0.0,
      currentValue: (json['currentValue'] as num?)?.toDouble() ?? 0.0,
      sipDay: (json['sipDay'] as int?)?.clamp(1, 31) ?? 5,
      lastSipMonth: json['lastSipMonth'] as String?,
    );
  }
}

class MutualFundsService {
  static const _kHoldingsKey = 'finance.mutual_funds_v1';

  Future<List<MutualFundHolding>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kHoldingsKey);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => MutualFundHolding.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveAll(List<MutualFundHolding> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kHoldingsKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> upsert(MutualFundHolding holding) async {
    final items = [...await loadAll()];
    final idx = items.indexWhere((e) => e.id == holding.id);
    if (idx >= 0) {
      items[idx] = holding;
    } else {
      items.add(holding);
    }
    await _saveAll(items);
  }

  Future<void> delete(String id) async {
    final items = (await loadAll()).where((e) => e.id != id).toList();
    await _saveAll(items);
  }

  /// Logs this month's SIP contribution for [holding], adding [monthlySip]
  /// to both investedAmount and currentValue. Idempotent per month.
  Future<MutualFundHolding> logMonthlySip(
    MutualFundHolding holding,
    DateTime now,
  ) async {
    if (holding.isSipLoggedFor(now) || holding.monthlySip <= 0) {
      return holding;
    }
    final updated = holding.copyWith(
      investedAmount: holding.investedAmount + holding.monthlySip,
      currentValue: holding.currentValue + holding.monthlySip,
      lastSipMonth: MutualFundHolding.monthKey(now),
    );
    await upsert(updated);
    return updated;
  }

  /// Manually logs a lump-sum or extra investment amount for [holding].
  Future<MutualFundHolding> addManualInvestment(
    MutualFundHolding holding,
    double amount,
  ) async {
    if (amount <= 0) return holding;
    final updated = holding.copyWith(
      investedAmount: holding.investedAmount + amount,
      currentValue: holding.currentValue + amount,
    );
    await upsert(updated);
    return updated;
  }
}
