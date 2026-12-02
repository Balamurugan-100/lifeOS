import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_finance/lifeos_finance.dart';

import '../../app.dart';
import 'category_icon_helper.dart';

class AddEditCategoryDialog extends StatefulWidget {
  const AddEditCategoryDialog({
    super.key,
    this.existing,
    this.initialType = CategoryType.expense,
  });

  final FinanceCategory? existing;
  final CategoryType initialType;

  @override
  State<AddEditCategoryDialog> createState() => _AddEditCategoryDialogState();
}

class _AddEditCategoryDialogState extends State<AddEditCategoryDialog> {
  late final TextEditingController _nameCtrl;
  late CategoryType _type;
  late String _iconName;
  late String _colorHex;
  String? _error;

  static const _icons = [
    'restaurant',
    'shopping_cart',
    'shopping_bag',
    'directions_car',
    'home',
    'bolt',
    'medical_services',
    'movie',
    'school',
    'flight',
    'subscriptions',
    'spa',
    'work',
    'trending_up',
    'card_giftcard',
    'monetization_on',
    'category',
  ];

  static const _colors = [
    '#FF5722',
    '#4CAF50',
    '#2196F3',
    '#FFB300',
    '#E91E63',
    '#9C27B0',
    '#00BCD4',
    '#3F51B5',
    '#795548',
    '#607D8B',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _type = e?.type ?? widget.initialType;
    _iconName = e?.iconName ?? 'restaurant';
    _colorHex = e?.colorHex ?? _colors.first;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a category name');
      return;
    }
    Navigator.of(context).pop((
      name: name,
      type: _type,
      iconName: _iconName,
      colorHex: _colorHex,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    return AlertDialog(
      title: Text(isEditing ? 'Edit Category' : 'New Category'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('categoryNameField'),
              controller: _nameCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Category Name',
                hintText: 'e.g. Street Food, Coffee, Gym',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
            ),
            if (!isEditing) ...[
              const SizedBox(height: 12),
              SegmentedButton<CategoryType>(
                segments: const [
                  ButtonSegment(
                    value: CategoryType.expense,
                    label: Text('Expense'),
                  ),
                  ButtonSegment(
                    value: CategoryType.income,
                    label: Text('Income'),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
            ],
            const SizedBox(height: 14),
            const Text('Icon', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final ic in _icons)
                  InkWell(
                    onTap: () => setState(() => _iconName = ic),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _iconName == ic
                            ? CategoryIconHelper.getColor(_colorHex)
                                .withValues(alpha: 0.2)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _iconName == ic
                              ? CategoryIconHelper.getColor(_colorHex)
                              : Colors.grey.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Icon(
                        CategoryIconHelper.getIcon(ic),
                        size: 18,
                        color: _iconName == ic
                            ? CategoryIconHelper.getColor(_colorHex)
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text('Color', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final hex in _colors)
                  GestureDetector(
                    onTap: () => setState(() => _colorHex = hex),
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: CategoryIconHelper.getColor(hex),
                      child: _colorHex == hex
                          ? const Icon(Icons.check, size: 14, color: Colors.white)
                          : null,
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
          key: const Key('saveCategoryBtn'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class ManageCategoriesSheet extends ConsumerStatefulWidget {
  const ManageCategoriesSheet({super.key});

  @override
  ConsumerState<ManageCategoriesSheet> createState() =>
      _ManageCategoriesSheetState();
}

class _ManageCategoriesSheetState extends ConsumerState<ManageCategoriesSheet> {
  List<FinanceCategory> _categories = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = await ref.read(financeRepositoryProvider.future);
    final list = await repo.getCategories();
    if (mounted) {
      setState(() {
        _categories = list;
        _loading = false;
      });
    }
  }

  Future<void> _addOrEdit([FinanceCategory? existing]) async {
    final res = await showDialog<
        ({String name, CategoryType type, String iconName, String colorHex})>(
      context: context,
      builder: (_) => AddEditCategoryDialog(existing: existing),
    );
    if (res == null) return;
    try {
      final repo = await ref.read(financeRepositoryProvider.future);
      if (existing != null) {
        await repo.updateCategory(
          existing.id,
          name: res.name,
          iconName: res.iconName,
          colorHex: res.colorHex,
        );
      } else {
        await repo.addCategory(
          name: res.name,
          type: res.type,
          iconName: res.iconName,
          colorHex: res.colorHex,
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    }
  }

  Future<void> _delete(FinanceCategory cat) async {
    try {
      final repo = await ref.read(financeRepositoryProvider.future);
      await repo.deleteCategory(cat.id);
      await _load();
    } on CategoryInUseException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Cannot delete "${cat.name}": used by ${e.transactionCount} transaction(s).',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.9,
      builder: (context, scrollCtrl) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Finance Categories',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                FilledButton.icon(
                  key: const Key('addFinanceCategoryBtn'),
                  onPressed: () => _addOrEdit(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    controller: scrollCtrl,
                    itemCount: _categories.length,
                    itemBuilder: (context, i) {
                      final cat = _categories[i];
                      final color = CategoryIconHelper.getColor(cat.colorHex);
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.18),
                          child: Icon(
                            CategoryIconHelper.getIcon(cat.iconName),
                            color: color,
                            size: 18,
                          ),
                        ),
                        title: Text(cat.name),
                        subtitle: Text(cat.type.name.toUpperCase(),
                            style: const TextStyle(fontSize: 11)),
                        onTap: () => _addOrEdit(cat),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit category',
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => _addOrEdit(cat),
                            ),
                            if (!cat.isPredefined)
                              IconButton(
                                tooltip: 'Delete category',
                                icon: const Icon(Icons.delete_outline, size: 18),
                                onPressed: () => _delete(cat),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
