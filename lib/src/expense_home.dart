import 'package:material_ui/material_ui.dart';

import 'expense.dart';
import 'expense_form.dart';
import 'expense_store.dart';

enum _View { all, shared, personal }

class ExpenseHome extends StatefulWidget {
  const ExpenseHome({super.key, required this.store, this.preview = false});

  final ExpenseStore store;
  final bool preview;

  @override
  State<ExpenseHome> createState() => _ExpenseHomeState();
}

class _ExpenseHomeState extends State<ExpenseHome> {
  List<Expense> _expenses = [];
  late DateTime _month;
  _View _view = _View.all;
  bool _loading = true;
  bool _failed = false;
  bool _mutating = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _reload();
  }

  Future<void> _reload({DateTime? selectedDate}) async {
    try {
      final expenses = await widget.store.load();
      expenses.sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        return byDate == 0 ? b.id!.compareTo(a.id!) : byDate;
      });
      if (!mounted) return;
      setState(() {
        _expenses = expenses;
        _loading = false;
        _failed = false;
        if (selectedDate != null) {
          _month = DateTime(selectedDate.year, selectedDate.month);
          _view = _View.all;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _stepMonth(int offset) {
    final next = DateTime(_month.year, _month.month + offset);
    if (next.year < 2000 || next.year > 2100) return;
    setState(() => _month = next);
  }

  Future<void> _pickMonth() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _month,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Chọn ngày trong tháng muốn xem',
    );
    if (mounted && date != null) {
      setState(() => _month = DateTime(date.year, date.month));
    }
  }

  Future<void> _openForm([Expense? expense]) async {
    if (_mutating) return;
    setState(() => _mutating = true);
    try {
      final date = await Navigator.of(context).push<DateTime>(
        MaterialPageRoute(
          builder: (_) =>
              ExpenseForm(expense: expense, onSave: widget.store.save),
        ),
      );
      if (date == null || !mounted) return;
      await _reload(selectedDate: date);
      if (mounted && !_failed) _message('Đã lưu khoản chi');
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _confirmRemove({Expense? expense}) async {
    if (_mutating) return;
    final allSamples = expense == null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(allSamples ? 'Xóa dữ liệu mẫu?' : 'Xóa khoản chi?'),
        content: Text(
          allSamples
              ? 'Các khoản bạn tự thêm sẽ được giữ lại.'
              : 'Khoản “${expense.title}” sẽ bị xóa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _mutating = true);
    try {
      if (allSamples) {
        await widget.store.removeSamples();
      } else {
        await widget.store.remove(expense.id!);
      }
      await _reload();
      if (mounted && !_failed) {
        _message(allSamples ? 'Đã xóa dữ liệu mẫu' : 'Đã xóa khoản chi');
      }
    } catch (_) {
      if (mounted) _message('Chưa xóa được. Bạn thử lại nhé.');
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final monthExpenses = _expenses
        .where(
          (e) => e.date.year == _month.year && e.date.month == _month.month,
        )
        .toList();
    final visible = monthExpenses
        .where(
          (e) => switch (_view) {
            _View.all => true,
            _View.shared => e.shared,
            _View.personal => !e.shared,
          },
        )
        .toList();
    final byDate = <DateTime, List<Expense>>{};
    for (final expense in visible) {
      (byDate[expense.date] ??= []).add(expense);
    }
    final hasSamples = _expenses.any((e) => e.isSample);
    final canWrite = !_loading && !_failed && !_mutating;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 35,
              height: 35,
              decoration: BoxDecoration(
                color: const Color(0xffdceddf),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.account_balance_wallet_outlined,
                size: 20,
                color: Color(0xff146a52),
              ),
            ),
            const SizedBox(width: 10),
            const Text('Bumiti', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          if (hasSamples)
            PopupMenuButton<String>(
              tooltip: 'Tùy chọn',
              enabled: canWrite,
              onSelected: (_) => _confirmRemove(),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'removeSamples',
                  child: Text('Xóa dữ liệu mẫu'),
                ),
              ],
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Chưa đọc được dữ liệu chi tiêu.'),
                  TextButton(
                    onPressed: () => _reload(),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    if (widget.preview)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Bản xem thử • Thay đổi chỉ giữ trong phiên này',
                        ),
                      ),
                    _MonthSummary(
                      month: _month,
                      expenses: monthExpenses,
                      onPrevious: _month.year == 2000 && _month.month == 1
                          ? null
                          : () => _stepMonth(-1),
                      onNext: _month.year == 2100 && _month.month == 12
                          ? null
                          : () => _stepMonth(1),
                      onChoose: _pickMonth,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Khoản chi',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        _filter('Tất cả', _View.all),
                        _filter('Chi chung', _View.shared),
                        _filter('Chi riêng', _View.personal),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (visible.isEmpty)
                      _EmptyState(monthHasEntries: monthExpenses.isNotEmpty),
                    for (final day in byDate.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 8),
                        child: Text(
                          '${weekdayLabel(day.key)} · ${dateLabel(day.key)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Color(0xff4c635a),
                          ),
                        ),
                      ),
                      for (final expense in day.value)
                        _ExpenseTile(
                          expense: expense,
                          onEdit: canWrite ? () => _openForm(expense) : null,
                          onRemove: canWrite
                              ? () => _confirmRemove(expense: expense)
                              : null,
                        ),
                    ],
                  ],
                ),
              ),
            ),
      bottomNavigationBar: canWrite
          ? SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                        ),
                        onPressed: _openForm,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text(
                          'Thêm khoản chi',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _filter(String label, _View view) => ChoiceChip(
    label: Text(label),
    selected: _view == view,
    showCheckmark: false,
    onSelected: (_) => setState(() => _view = view),
  );
}

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({
    required this.month,
    required this.expenses,
    required this.onPrevious,
    required this.onNext,
    required this.onChoose,
  });

  final DateTime month;
  final List<Expense> expenses;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final total = expenses.fold<int>(
      0,
      (total, item) => total + item.amountVnd,
    );
    final shared = expenses
        .where((item) => item.shared)
        .fold<int>(0, (total, item) => total + item.amountVnd);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xff103c32), Color(0xff1b5846)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  color: Colors.white,
                  tooltip: 'Tháng trước',
                  onPressed: onPrevious,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Flexible(
                  child: TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: onChoose,
                    child: Text(
                      'Tháng ${monthLabel(month)}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                IconButton(
                  color: Colors.white,
                  tooltip: 'Tháng sau',
                  onPressed: onNext,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Đã chi tháng này',
              style: TextStyle(color: Color(0xffc1dfd0)),
            ),
            const SizedBox(height: 4),
            Text(
              vnd(total),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                Text(
                  '${expenses.length} khoản chi',
                  style: const TextStyle(color: Color(0xffc1dfd0)),
                ),
                Text(
                  'Chi chung ${vnd(shared)}',
                  style: const TextStyle(color: Color(0xffc1dfd0)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({
    required this.expense,
    required this.onEdit,
    required this.onRemove,
  });

  final Expense expense;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final category = expense.category;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(15),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 10, 2, 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: category.color.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(category.icon, color: category.color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        expense.title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        category.label,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xff53665f),
                        ),
                      ),
                      if (expense.note.isNotEmpty)
                        Text(
                          expense.note,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  flex: 2,
                  fit: FlexFit.tight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        vnd(expense.amountVnd),
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (expense.shared)
                        const Text(
                          'Chi chung',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: Color(0xff146a52),
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Tùy chọn khoản chi',
                  enabled: onEdit != null && onRemove != null,
                  icon: const Icon(Icons.more_vert, size: 19),
                  onSelected: (value) =>
                      value == 'edit' ? onEdit?.call() : onRemove?.call(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Sửa khoản chi')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Xóa khoản chi'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.monthHasEntries});

  final bool monthHasEntries;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 26),
    child: Column(
      children: [
        const Icon(
          Icons.receipt_long_outlined,
          size: 36,
          color: Color(0xff4c635a),
        ),
        const SizedBox(height: 10),
        Text(
          monthHasEntries
              ? 'Không có khoản chi phù hợp'
              : 'Tháng này chưa có khoản chi',
        ),
      ],
    ),
  );
}
