import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import 'aio_entrance.dart';
import 'aio_ui.dart';
import 'expense.dart';
import 'tily_account.dart';
import 'tily_theme.dart';

class ExpenseCategories extends StatefulWidget {
  const ExpenseCategories({
    super.key,
    required this.initial,
    required this.client,
    required this.onChanged,
  });

  final List<ExpenseCategory> initial;
  final TiLyAccountClient client;
  final ValueChanged<List<ExpenseCategory>> onChanged;

  @override
  State<ExpenseCategories> createState() => _ExpenseCategoriesState();
}

class _ExpenseCategoriesState extends State<ExpenseCategories> {
  late var _categories = widget.initial;

  Future<void> _edit([ExpenseCategory? category]) async {
    final saved = await showDialog<ExpenseCategory>(
      context: context,
      builder: (_) =>
          _CategoryDialog(client: widget.client, category: category),
    );
    if (mounted && saved != null) {
      setState(() {
        _categories = ExpenseCategory.merge([
          ..._categories.where((item) => item != saved),
          saved,
        ]);
      });
      widget.onChanged(_categories);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Danh mục chi tiêu')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
          padding: AioStyle.content,
          children: [
            FilledButton.icon(
              onPressed: _edit,
              icon: const Icon(Icons.add),
              label: const Text('Tạo danh mục'),
            ),
            const SizedBox(height: 16),
            for (final item in _categories)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: AioIcon(item.icon, color: item.color),
                  title: Text(item.label),
                  subtitle: item.archived
                      ? const Text('Đã ẩn khi thêm khoản chi')
                      : null,
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _edit(item),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({required this.client, this.category});
  final TiLyAccountClient client;
  final ExpenseCategory? category;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final _key = widget.category?.name ?? 'custom_${const Uuid().v4()}';
  late final _name = TextEditingController(text: widget.category?.label ?? '');
  late final _color = TextEditingController(
    text: colorHex(widget.category?.color ?? tilyDefaultAccent),
  );
  late bool _archived = widget.category?.archived ?? false;
  late String? _iconKey =
      widget.category?.iconKey ?? (widget.category == null ? 'label' : null);
  bool _busy = false;
  String? _error;

  Color? get _chosenColor {
    final hex = _color.text.trim().replaceFirst('#', '');
    final value = hex.length == 6 ? int.tryParse(hex, radix: 16) : null;
    return value == null || value < 0 ? null : Color(0xff000000 | value);
  }

  @override
  void dispose() {
    _name.dispose();
    _color.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final color = _chosenColor;
    if (_busy) return;
    if (name.isEmpty || color == null) {
      setState(() => _error = 'Nhập tên danh mục và mã màu hợp lệ.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final category = ExpenseCategory(
        _key,
        name,
        ExpenseCategory.iconChoices[_iconKey]?.$2 ??
            widget.category?.icon ??
            Icons.label_outline,
        color,
        archived: _archived,
        iconKey: _iconKey,
      );
      final saved = await widget.client.saveCategory(category);
      if (mounted) Navigator.pop(context, saved);
    } catch (_) {
      if (mounted) setState(() => _error = 'Chưa lưu được danh mục.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(widget.category == null ? 'Tạo danh mục' : 'Sửa danh mục'),
      scrollable: true,
      content: AioEntrance(
        child: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                enabled: !_busy,
                maxLength: 40,
                decoration: const InputDecoration(labelText: 'Tên danh mục'),
              ),
              const Text('Biểu tượng'),
              Wrap(
                children: [
                  for (final choice in ExpenseCategory.iconChoices.entries)
                    IconButton(
                      tooltip: choice.value.$1,
                      isSelected: _iconKey == choice.key,
                      icon: Icon(choice.value.$2),
                      selectedIcon: Icon(
                        choice.value.$2,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      onPressed: _busy
                          ? null
                          : () => setState(() => _iconKey = choice.key),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TiLySwatches(
                selected: _chosenColor ?? Colors.transparent,
                onSelect: (color) {
                  if (!_busy) setState(() => _color.text = colorHex(color));
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _color,
                enabled: !_busy,
                onChanged: (_) => setState(() {}),
                maxLength: 7,
                decoration: const InputDecoration(
                  labelText: 'Mã màu HEX',
                  counterText: '',
                ),
              ),
              if (widget.category != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ẩn khi thêm khoản chi'),
                  value: _archived,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _archived = value),
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Lưu')),
      ],
    ),
  );
}
