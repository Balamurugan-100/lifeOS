import 'package:flutter/material.dart';
import 'package:lifeos_core/lifeos_core.dart' show newId, todayLocal;

import 'mutual_funds_service.dart';

class MutualFundsTab extends StatefulWidget {
  const MutualFundsTab({super.key, this.currencySymbol = '₹'});

  final String currencySymbol;

  @override
  State<MutualFundsTab> createState() => _MutualFundsTabState();
}

class _MutualFundsTabState extends State<MutualFundsTab> {
  final MutualFundsService _service = MutualFundsService();
  List<MutualFundHolding> _holdings = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await _service.loadAll();
    if (mounted) {
      setState(() {
        _holdings = items;
        _loading = false;
      });
    }
  }

  Future<void> _addOrEdit([MutualFundHolding? existing]) async {
    final result = await showDialog<MutualFundHolding>(
      context: context,
      builder: (_) => _MutualFundDialog(
        existing: existing,
        currencySymbol: widget.currencySymbol,
      ),
    );
    if (result == null) return;
    await _service.upsert(result);
    await _load();
  }

  Future<void> _logSip(MutualFundHolding h) async {
    await _service.logMonthlySip(h, todayLocal());
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Logged ${widget.currencySymbol}${h.monthlySip.toStringAsFixed(0)} SIP for ${h.name}',
          ),
        ),
      );
    }
  }

  Future<void> _manualLog(MutualFundHolding h) async {
    final ctrl = TextEditingController();
    final amount = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Log Investment · ${h.name}'),
        content: TextField(
          key: const Key('mfManualAmountField'),
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Amount (${widget.currencySymbol})',
            hintText: 'e.g. 5000',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirmMfManualBtn'),
            onPressed: () {
              final val = double.tryParse(ctrl.text.trim());
              if (val != null && val > 0) {
                Navigator.pop(ctx, val);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (amount == null) return;
    await _service.addManualInvestment(h, amount);
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added ${widget.currencySymbol}${amount.toStringAsFixed(0)} to ${h.name}',
          ),
        ),
      );
    }
  }

  Future<void> _delete(MutualFundHolding h) async {
    await _service.delete(h.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final sym = widget.currencySymbol;
    final totalInvested = _holdings.fold<double>(0, (s, h) => s + h.investedAmount);
    final totalCurrent = _holdings.fold<double>(0, (s, h) => s + h.currentValue);
    final totalSip = _holdings.fold<double>(0, (s, h) => s + h.monthlySip);
    final totalGain = totalCurrent - totalInvested;
    final gainPct = totalInvested > 0 ? (totalGain / totalInvested) * 100 : 0.0;
    final now = todayLocal();
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          key: const Key('mf-portfolio-summary'),
          elevation: 0,
          color: theme.colorScheme.primaryContainer.withValues(alpha: 0.28),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: theme.colorScheme.primary.withValues(alpha: 0.2),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Mutual Funds Portfolio',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('addMutualFundBtn'),
                      onPressed: () => _addOrEdit(),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add Fund'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '$sym${totalCurrent.toStringAsFixed(0)}',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Invested: $sym${totalInvested.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      'Returns: ${totalGain >= 0 ? '+' : '-'}$sym${totalGain.abs().toStringAsFixed(0)} (${gainPct.toStringAsFixed(1)}%)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: totalGain >= 0
                            ? Colors.green.shade700
                            : Colors.red.shade700,
                      ),
                    ),
                    Text(
                      'Monthly SIP: $sym${totalSip.toStringAsFixed(0)}/mo',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (_holdings.isEmpty)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(Icons.trending_up_rounded, size: 36, color: Colors.grey),
                  const SizedBox(height: 8),
                  const Text('Track your monthly mutual fund SIPs here.'),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => _addOrEdit(),
                    icon: const Icon(Icons.add),
                    label: const Text('Add First Mutual Fund'),
                  ),
                ],
              ),
            ),
          )
        else
          ..._holdings.map((h) {
            final logged = h.isSipLoggedFor(now);
            final gain = h.gain;
            return Card(
              key: Key('mf-card-${h.id}'),
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _addOrEdit(h),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  h.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${h.category} · SIP Day ${h.sipDay} · $sym${h.monthlySip.toStringAsFixed(0)}/mo',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Delete fund',
                            icon: const Icon(Icons.delete_outline, size: 18),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _delete(h),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Current: $sym${h.currentValue.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                'Invested: $sym${h.investedAmount.toStringAsFixed(0)} (${gain >= 0 ? '+' : '-'}$sym${gain.abs().toStringAsFixed(0)})',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: gain >= 0
                                      ? Colors.green.shade700
                                      : Colors.red.shade700,
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              OutlinedButton(
                                key: Key('manual-mf-${h.id}'),
                                onPressed: () => _manualLog(h),
                                child: const Text('+ Log'),
                              ),
                              if (h.monthlySip > 0)
                                logged
                                    ? Chip(
                                        avatar: const Icon(
                                          Icons.check_circle,
                                          size: 16,
                                          color: Colors.green,
                                        ),
                                        label: const Text(
                                          'SIP Logged',
                                          style: TextStyle(fontSize: 11.5),
                                        ),
                                      )
                                    : FilledButton.tonal(
                                        key: Key('log-sip-${h.id}'),
                                        onPressed: () => _logSip(h),
                                        child: Text(
                                          'Log $sym${h.monthlySip.toStringAsFixed(0)} SIP',
                                        ),
                                      ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _MutualFundDialog extends StatefulWidget {
  const _MutualFundDialog({this.existing, required this.currencySymbol});

  final MutualFundHolding? existing;
  final String currencySymbol;

  @override
  State<_MutualFundDialog> createState() => _MutualFundDialogState();
}

class _MutualFundDialogState extends State<_MutualFundDialog> {
  late final TextEditingController _name;
  late final TextEditingController _sip;
  late final TextEditingController _invested;
  late final TextEditingController _current;
  late String _category;
  late int _sipDay;
  String? _error;

  static const _categories = ['Index', 'Equity', 'Flexi Cap', 'ELSS', 'Debt', 'Hybrid'];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _sip = TextEditingController(
      text: e != null && e.monthlySip > 0 ? e.monthlySip.toStringAsFixed(0) : '',
    );
    _invested = TextEditingController(
      text: e != null ? e.investedAmount.toStringAsFixed(0) : '0',
    );
    _current = TextEditingController(
      text: e != null ? e.currentValue.toStringAsFixed(0) : '0',
    );
    _category = e?.category ?? 'Index';
    _sipDay = e?.sipDay ?? 5;
  }

  @override
  void dispose() {
    _name.dispose();
    _sip.dispose();
    _invested.dispose();
    _current.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a fund name');
      return;
    }
    final sip = double.tryParse(_sip.text.trim()) ?? 0;
    final invested = double.tryParse(_invested.text.trim()) ?? 0;
    final current = double.tryParse(_current.text.trim()) ?? invested;
    if (sip < 0 || invested < 0 || current < 0) {
      setState(() => _error = 'Amounts cannot be negative');
      return;
    }
    Navigator.of(context).pop(
      MutualFundHolding(
        id: widget.existing?.id ?? newId(),
        name: name,
        category: _category,
        monthlySip: sip,
        investedAmount: invested,
        currentValue: current,
        sipDay: _sipDay,
        lastSipMonth: widget.existing?.lastSipMonth,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sym = widget.currencySymbol;
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Mutual Fund' : 'Edit Mutual Fund'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('mfNameField'),
              controller: _name,
              decoration: InputDecoration(
                labelText: 'Fund Name',
                hintText: 'e.g. Nifty 50 Index Fund',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _categories.contains(_category)
                        ? _category
                        : _categories.first,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      for (final c in _categories)
                        DropdownMenuItem(value: c, child: Text(c)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _category = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _sipDay,
                    decoration: const InputDecoration(labelText: 'SIP Day'),
                    items: [
                      for (int d = 1; d <= 28; d++)
                        DropdownMenuItem(value: d, child: Text('Day $d')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _sipDay = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('mfSipField'),
              controller: _sip,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Monthly SIP ($sym)'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('mfInvestedField'),
                    controller: _invested,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'Invested ($sym)'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('mfCurrentField'),
                    controller: _current,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'Current ($sym)'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('saveMfBtn'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
