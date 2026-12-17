import 'package:material_ui/material_ui.dart';

import 'aio_ui.dart';
import 'expense.dart';
import 'expense_ledger.dart';
import 'tily_theme.dart';

Future<ExpenseFilter?> showExpenseFilter(
  BuildContext context, {
  required ExpenseLedger ledger,
  required DateTime month,
  required ExpenseBook? book,
  required ExpenseScope scope,
  required ExpenseFilter initial,
}) => showModalBottomSheet<ExpenseFilter>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: AioStyle.maxWidth),
  builder: (_) => _FilterSheet(
    ledger: ledger,
    month: month,
    book: book,
    scope: scope,
    initial: initial,
  ),
);

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.ledger,
    required this.month,
    required this.book,
    required this.scope,
    required this.initial,
  });
  final ExpenseLedger ledger;
  final DateTime month;
  final ExpenseBook? book;
  final ExpenseScope scope;
  final ExpenseFilter initial;
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final _text = TextEditingController(text: widget.initial.query);
  late final _selected = widget.initial.categories.toSet();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final draft = ExpenseFilter(query: _text.text, categories: _selected);
    final result = widget.ledger.select(
      widget.month,
      book: widget.book,
      scope: widget.scope,
      filter: draft,
    );
    final visible =
        widget.ledger.categories
            .where((c) => result.facets.containsKey(c) || _selected.contains(c))
            .toList()
          ..sort((a, b) {
            final byAmount = (result.facets[b]?.amount ?? 0).compareTo(
              result.facets[a]?.amount ?? 0,
            );
            return byAmount != 0 ? byAmount : a.label.compareTo(b.label);
          });
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) {
            final tiny = box.maxHeight < 340;
            final action = FilledButton(
              onPressed: () => Navigator.pop(context, draft),
              child: const Text('Áp dụng'),
            );
            return ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * .94),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: AioStyle.content,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Tìm và lọc',
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Đóng bộ lọc',
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const ValueKey('expense-query'),
                          controller: _text,
                          textInputAction: TextInputAction.search,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search),
                            hintText: box.maxWidth < 360
                                ? 'Tìm khoản chi'
                                : 'Nội dung, ghi chú, danh mục',
                            hintMaxLines: 2,
                            suffixIcon: _text.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Xóa từ khóa',
                                    onPressed: () => setState(_text.clear),
                                    icon: const Icon(Icons.cancel_outlined),
                                  ),
                          ),
                        ),
                        AioSection(
                          'Danh mục',
                          action: TextButton(
                            onPressed: draft.active
                                ? () => setState(() {
                                    _text.clear();
                                    _selected.clear();
                                  })
                                : null,
                            child: const Text('Đặt lại'),
                          ),
                        ),
                        if (visible.isEmpty)
                          AioStateView(
                            draft.query.isEmpty
                                ? 'Tháng này chưa có khoản chi phù hợp'
                                : 'Không tìm thấy khoản chi',
                            icon: Icons.search_off,
                            detail: draft.query.isEmpty
                                ? null
                                : 'Thử từ khóa ngắn hơn hoặc không dấu.',
                          ),
                        for (final category in visible)
                          _categoryRow(context, category, result),
                        if (tiny) action,
                      ],
                    ),
                  ),
                  if (!tiny) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              'Tháng ${monthLabel(widget.month)} · ${result.count} khoản · ${vnd(result.total)}',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          const SizedBox(height: 12),
                          action,
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _categoryRow(
    BuildContext context,
    ExpenseCategory category,
    ExpenseResults result,
  ) {
    final theme = Theme.of(context);
    final info = result.facets[category];
    final amount = info?.amount ?? 0;
    final selected = _selected.contains(category);
    return ListTile(
      key: ValueKey('filter-${category.name}'),
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: AioIcon(category.icon, color: category.color, size: 40),
      title: Text(category.label),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          Text('${info?.count ?? 0} khoản · ${vnd(amount)}'),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: result.subtotal == 0 ? 0 : amount / result.subtotal,
              color: category.color,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              minHeight: 5,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ],
      ),
      selected: selected,
      trailing: Icon(
        selected ? Icons.check_circle : Icons.radio_button_unchecked,
        color: selected ? theme.colorScheme.primary : theme.colorScheme.outline,
      ),
      onTap: () => setState(() {
        if (!_selected.add(category)) {
          _selected.remove(category);
        }
      }),
    );
  }
}
