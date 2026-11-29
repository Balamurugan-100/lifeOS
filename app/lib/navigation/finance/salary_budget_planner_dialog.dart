import 'package:flutter/material.dart';
import 'package:lifeos_finance/lifeos_finance.dart';

import '../../theme/theme_controller.dart';
import 'category_icon_helper.dart';

/// Guided Day-1 Salary Budget & Savings Planner.
///
/// Lets the user enter their monthly salary, set aside a savings target first,
/// and allocate the remaining spendable amount across expense categories.
class SalaryBudgetPlannerDialog extends StatefulWidget {
  const SalaryBudgetPlannerDialog({
    super.key,
    required this.categories,
    required this.existingBudgets,
    this.initialSalary,
    this.initialSavings,
    this.currencySymbol = '₹',
  });

  final List<FinanceCategory> categories;
  final List<CategoryBudget> existingBudgets;
  final double? initialSalary;
  final double? initialSavings;
  final String currencySymbol;

  @override
  State<SalaryBudgetPlannerDialog> createState() =>
      _SalaryBudgetPlannerDialogState();
}

class _SalaryBudgetPlannerDialogState extends State<SalaryBudgetPlannerDialog> {
  late final TextEditingController _salaryController;
  late final TextEditingController _savingsController;
  late final Map<String, TextEditingController> _catControllers;
  late final List<FinanceCategory> _expenseCategories;

  @override
  void initState() {
    super.initState();
    _expenseCategories = widget.categories
        .where((c) => c.type == CategoryType.expense)
        .toList();
    final existingMap = {
      for (final b in widget.existingBudgets) b.categoryId: b.monthlyLimit,
    };

    _salaryController = TextEditingController(
      text: widget.initialSalary != null && widget.initialSalary! > 0
          ? widget.initialSalary!.toStringAsFixed(0)
          : '',
    );
    _savingsController = TextEditingController(
      text: widget.initialSavings != null && widget.initialSavings! > 0
          ? widget.initialSavings!.toStringAsFixed(0)
          : '',
    );
    _catControllers = {
      for (final c in _expenseCategories)
        c.id: TextEditingController(
          text: existingMap[c.id] != null
              ? existingMap[c.id]!.toStringAsFixed(0)
              : '',
        ),
    };
  }

  @override
  void dispose() {
    _salaryController.dispose();
    _savingsController.dispose();
    for (final c in _catControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  double get _salary => double.tryParse(_salaryController.text.trim()) ?? 0;
  double get _savings => double.tryParse(_savingsController.text.trim()) ?? 0;
  double get _spendable => (_salary - _savings).clamp(0, double.infinity);

  double get _allocated {
    double sum = 0;
    for (final c in _catControllers.values) {
      sum += double.tryParse(c.text.trim()) ?? 0;
    }
    return sum;
  }

  void _save() {
    final budgets = <String, double>{};
    for (final entry in _catControllers.entries) {
      final val = double.tryParse(entry.value.text.trim()) ?? 0;
      if (val > 0) {
        budgets[entry.key] = val;
      }
    }
    Navigator.of(context).pop((
      salary: _salary,
      savings: _savings,
      budgets: budgets,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _spendable - _allocated;
    final sym = widget.currencySymbol;

    return AlertDialog(
      title: const Text('Salary Day Budget Plan'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Plan your savings first, then allocate the rest across categories.',
                style: TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('salaryIncomeField'),
                      controller: _salaryController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Monthly Salary ($sym)',
                        hintText: '50000',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const Key('salarySavingsField'),
                      controller: _savingsController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Savings Goal ($sym)',
                        hintText: '15000',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: LifeOSPalette.teal.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Spendable: $sym${_spendable.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    Text(
                      'Unallocated: $sym${remaining.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: remaining < 0
                            ? LifeOSPalette.rust
                            : LifeOSPalette.teal,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Category Budgets',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 8),
              for (final cat in _expenseCategories)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        CategoryIconHelper.getIcon(cat.iconName),
                        size: 18,
                        color: CategoryIconHelper.getColor(cat.colorHex),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          cat.name,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: _catControllers[cat.id],
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            isDense: true,
                            prefixText: sym,
                            hintText: '0',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('saveSalaryPlanBtn'),
          onPressed: _save,
          child: const Text('Save Plan'),
        ),
      ],
    );
  }
}
