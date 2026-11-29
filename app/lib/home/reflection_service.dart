import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lifeos_core/lifeos_core.dart' show isoDate, todayLocal;
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/theme_controller.dart';

class DailyReflection {
  const DailyReflection({
    required this.dateKey,
    required this.energy,
    required this.win,
    required this.tomorrowFocus,
  });

  final String dateKey;
  final int energy;
  final String win;
  final String tomorrowFocus;

  Map<String, dynamic> toJson() => {
        'dateKey': dateKey,
        'energy': energy,
        'win': win,
        'tomorrowFocus': tomorrowFocus,
      };

  factory DailyReflection.fromJson(Map<String, dynamic> json) => DailyReflection(
        dateKey: json['dateKey'] as String? ?? '',
        energy: (json['energy'] as int?)?.clamp(1, 5) ?? 3,
        win: json['win'] as String? ?? '',
        tomorrowFocus: json['tomorrowFocus'] as String? ?? '',
      );
}

class ReflectionService {
  static const prefKey = 'home.reflections_v1';

  Future<List<DailyReflection>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefKey);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => DailyReflection.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<DailyReflection?> forToday() async {
    final key = isoDate(todayLocal());
    final all = await loadAll();
    for (final r in all) {
      if (r.dateKey == key) return r;
    }
    return null;
  }

  Future<void> save(DailyReflection reflection) async {
    final all = [...await loadAll()];
    final idx = all.indexWhere((r) => r.dateKey == reflection.dateKey);
    if (idx >= 0) {
      all[idx] = reflection;
    } else {
      all.insert(0, reflection);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      prefKey,
      jsonEncode(all.take(90).map((e) => e.toJson()).toList()),
    );
  }
}

class ReflectionSheet extends StatefulWidget {
  const ReflectionSheet({super.key, this.existing});

  final DailyReflection? existing;

  @override
  State<ReflectionSheet> createState() => _ReflectionSheetState();
}

class _ReflectionSheetState extends State<ReflectionSheet> {
  late int _energy;
  late final TextEditingController _win;
  late final TextEditingController _tomorrow;

  @override
  void initState() {
    super.initState();
    _energy = widget.existing?.energy ?? 3;
    _win = TextEditingController(text: widget.existing?.win ?? '');
    _tomorrow = TextEditingController(text: widget.existing?.tomorrowFocus ?? '');
  }

  @override
  void dispose() {
    _win.dispose();
    _tomorrow.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final entry = DailyReflection(
      dateKey: isoDate(todayLocal()),
      energy: _energy,
      win: _win.text.trim(),
      tomorrowFocus: _tomorrow.text.trim(),
    );
    await ReflectionService().save(entry);
    if (mounted) Navigator.of(context).pop(entry);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '60-Second Evening Reflection',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          const Text(
            'Energy today',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (int i = 1; i <= 5; i++)
                ChoiceChip(
                  label: Text('$i'),
                  selected: _energy == i,
                  selectedColor: LifeOSPalette.teal.withValues(alpha: 0.25),
                  onSelected: (_) => setState(() => _energy = i),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('reflectionWinField'),
            controller: _win,
            decoration: const InputDecoration(
              labelText: 'One win from today',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('reflectionTomorrowField'),
            controller: _tomorrow,
            decoration: const InputDecoration(
              labelText: 'Top focus for tomorrow',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('saveReflectionBtn'),
              onPressed: _save,
              child: const Text('Save Reflection'),
            ),
          ),
        ],
      ),
    );
  }
}
