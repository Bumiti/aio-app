import 'package:material_ui/material_ui.dart';

import 'app_preferences.dart';
import 'expense.dart';
import 'expense_calendar.dart';
import 'expense_form.dart';
import 'expense_settings.dart';
import 'expense_store.dart';
import 'tily_account.dart';

enum _View { all, shared, personal }

enum _Page {
  expenses('Chi tiêu', Icons.receipt_long_outlined),
  calendar('Lịch', Icons.calendar_month_outlined),
  settings('Cài đặt', Icons.settings_outlined);

  const _Page(this.label, this.icon);
  final String label;
  final IconData icon;
}

class ExpenseHome extends StatefulWidget {
  const ExpenseHome({
    super.key,
    required this.store,
    this.preview = false,
    this.preferences,
    this.onSignOut,
    this.onProfileSaved,
    this.account,
  });

  final ExpenseStore store;
  final bool preview;
  final AppPreferences? preferences;
  final Future<void> Function()? onSignOut;
  final ValueChanged<TiLyUser>? onProfileSaved;
  final TiLySession? account;

  @override
  State<ExpenseHome> createState() => _ExpenseHomeState();
}

class _ExpenseHomeState extends State<ExpenseHome> {
  List<Expense> _expenses = [];
  List<ExpenseCategory> _categories = ExpenseCategory.values;
  ExpenseCategory? _category;

  ExpenseCategory _labelFor(ExpenseCategory category) => _categories.firstWhere(
    (item) => item == category,
    orElse: () => category,
  );

  Future<void> _reloadCategories() async {
    final account = widget.account;
    if (account == null) return;
    try {
      final changes = await account.client.categories();
      if (mounted) _setCategories(ExpenseCategory.merge(changes));
    } catch (_) {
      // Core expenses are still readable when the catalogue request fails.
    }
  }

  void _setCategories(List<ExpenseCategory> categories) => setState(() {
    _categories = categories;
    if (_category != null && !categories.contains(_category)) _category = null;
  });

  late DateTime _month;
  late DateTime _day;
  late _Page _page;
  _View _view = _View.all;
  ExpenseBook? _book;
  bool get _personalBook => widget.account?.user.isGuest == true;
  bool _loading = true;
  bool _failed = false;
  bool _mutating = false;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _day = DateUtils.dateOnly(DateTime.now());
    _month = DateTime(_day.year, _day.month);
    _page = widget.preferences?.openCalendar == true
        ? _Page.calendar
        : _Page.expenses;
    _reload();
  }

  Future<void> _reload({DateTime? selectedDate}) async {
    if (_refreshing) return;
    _refreshing = true;
    final catalog = _reloadCategories();
    try {
      final expenses = await widget.store.load();
      await catalog;
      // Keep server order for same-day entries. Local entries use newest ID first.
      final byDate = <DateTime, List<Expense>>{};
      for (final item in expenses) {
        (byDate[item.date] ??= []).add(item);
      }
      final days = byDate.keys.toList()..sort((a, b) => b.compareTo(a));
      for (final items in byDate.values) {
        if (items.first.id != null) {
          items.sort((a, b) => b.id!.compareTo(a.id!));
        }
      }
      final sorted = <Expense>[for (final day in days) ...byDate[day]!];
      if (!mounted) return;
      setState(() {
        _expenses = sorted;
        _loading = false;
        _failed = false;
        if (selectedDate != null) {
          _setDay(selectedDate);
          _view = _View.all;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    } finally {
      _refreshing = false;
    }
  }

  void _setDay(DateTime date) {
    _day = DateUtils.dateOnly(date);
    _month = DateTime(_day.year, _day.month);
  }

  void _stepMonth(int offset) {
    final next = DateTime(_month.year, _month.month + offset);
    if (next.year < 2000 || next.year > 2100) return;
    setState(() => _setDay(next));
  }

  Future<void> _pickMonth() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _page == _Page.calendar ? _day : _month,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: _page == _Page.calendar
          ? 'Chọn ngày muốn xem'
          : 'Chọn ngày trong tháng muốn xem',
    );
    if (mounted && date != null) setState(() => _setDay(date));
  }

  Future<void> _openForm([Expense? expense]) async {
    if (_mutating || _refreshing) return;
    setState(() => _mutating = true);
    try {
      final date = await Navigator.of(context).push<DateTime>(
        MaterialPageRoute(
          builder: (_) => ExpenseForm(
            expense: expense,
            initialDate: _page == _Page.calendar ? _day : null,
            initialBook: _book ?? ExpenseBook.bumiti,
            personalBook: _personalBook,
            categories: _categories,
            onSave: widget.store.save,
          ),
        ),
      );
      if (date == null || !mounted) return;
      await _reload(selectedDate: date);
      if (mounted) {
        _message(
          _failed ? 'Đã lưu. Kéo để tải lại danh sách.' : 'Đã lưu khoản chi',
        );
      }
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
    if (_mutating || _refreshing) return;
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
        await widget.store.remove(expense);
      }
      await _reload();
      if (mounted) {
        _message(allSamples ? 'Đã xóa dữ liệu mẫu' : 'Đã xóa khoản chi');
      }
    } catch (_) {
      if (mounted) _message('Chưa xóa được. Bạn thử lại nhé.');
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  void _selectPage(_Page page) {
    if (_page != page) setState(() => _page = page);
  }

  Widget _drawer() => Drawer(
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          ListTile(
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text(
              'All in one',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            subtitle: Text(widget.account?.user.name ?? 'Sổ trên thiết bị'),
          ),
          const Divider(),
          for (final page in _Page.values)
            ListTile(
              selected: page == _page,
              leading: Icon(page.icon),
              title: Text(page.label),
              onTap: () {
                Navigator.pop(context);
                _selectPage(page);
              },
            ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Text(
              'Sổ chi tiêu',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          if (_personalBook)
            const ListTile(
              leading: Icon(Icons.person_outline),
              title: Text('Sổ cá nhân'),
            ),
          for (final book
              in _personalBook
                  ? <ExpenseBook?>[]
                  : [null, ...ExpenseBook.values])
            ListTile(
              selected: book == _book,
              leading: Icon(
                book == ExpenseBook.baby
                    ? Icons.child_care
                    : Icons.book_outlined,
              ),
              title: Text(book?.label ?? 'Tất cả sổ'),
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _book = book;
                  if (_page == _Page.settings) _page = _Page.expenses;
                });
              },
            ),
        ],
      ),
    ),
  );

  Widget _content(bool canWrite) {
    final monthly = _expenses
        .where(
          (expense) =>
              expense.date.year == _month.year &&
              expense.date.month == _month.month &&
              (_book == null || expense.book == _book),
        )
        .toList();
    final calendar = _page == _Page.calendar;
    final dayTotals = <DateTime, int>{};
    for (final expense in monthly) {
      dayTotals.update(
        expense.date,
        (amount) => amount + expense.amountVnd,
        ifAbsent: () => expense.amountVnd,
      );
    }
    final current = calendar
        ? monthly.where((e) => DateUtils.isSameDay(e.date, _day)).toList()
        : monthly;
    final visible = current
        .where(
          (e) =>
              (_category == null || e.category == _category) &&
              (switch (_view) {
                _View.all => true,
                _View.shared => e.shared,
                _View.personal => !e.shared,
              }),
        )
        .toList();
    final byDate = <DateTime, List<Expense>>{};
    for (final expense in visible) {
      (byDate[expense.date] ??= []).add(expense);
    }
    return RefreshIndicator(
      onRefresh: () => _reload(),
      child: ListView(
        key: ValueKey(_page),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          if (widget.preview)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Bản xem thử • Thay đổi chỉ giữ trong phiên này'),
            ),
          if (calendar)
            ExpenseCalendar(
              month: _month,
              selected: _day,
              totals: dayTotals,
              onSelect: (date) => setState(() => _setDay(date)),
              onMonth: _stepMonth,
              onToday: () => setState(() => _setDay(DateTime.now())),
              onChooseMonth: _pickMonth,
            )
          else
            _MonthSummary(
              month: _month,
              expenses: monthly,
              showShared:
                  !_personalBook &&
                  (widget.preferences?.showSharedTotal ?? true),
              onPrevious: _month.year == 2000 && _month.month == 1
                  ? null
                  : () => _stepMonth(-1),
              onNext: _month.year == 2100 && _month.month == 12
                  ? null
                  : () => _stepMonth(1),
              onChoose: _pickMonth,
            ),
          const SizedBox(height: 14),
          if (!_personalBook)
            Wrap(
              spacing: 8,
              children: [
                for (final book in [null, ...ExpenseBook.values])
                  ChoiceChip(
                    label: Text(book?.label ?? 'Tất cả sổ'),
                    selected: _book == book,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _book = book),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          Text(
            calendar
                ? '${weekdayLabel(_day)} · ${dateLabel(_day)}'
                : _personalBook
                ? 'Sổ cá nhân'
                : 'Khoản chi',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (calendar)
            Text('${current.length} khoản · ${vnd(dayTotals[_day] ?? 0)}'),
          const SizedBox(height: 8),
          if (!_personalBook)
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
            _EmptyState(
              monthHasEntries: current.isNotEmpty,
              calendar: calendar,
            ),
          for (final day in byDate.entries) ...[
            if (!calendar)
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: Text(
                  '${weekdayLabel(day.key)} · ${dateLabel(day.key)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            for (final expense in day.value)
              _ExpenseTile(
                expense: expense,
                category: _labelFor(expense.category),
                personalBook: _personalBook,
                onEdit: canWrite ? () => _openForm(expense) : null,
                onRemove: canWrite
                    ? () => _confirmRemove(expense: expense)
                    : null,
              ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canWrite = !_loading && !_failed && !_mutating;
    final isSettings = _page == _Page.settings;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final Widget page;
    if (isSettings) {
      page = ExpenseSettings(
        preferences: widget.preferences,
        onSignOut: widget.onSignOut,
        onProfileSaved: widget.onProfileSaved,
        categories: _categories,
        onCategoriesChanged: _setCategories,
        account: widget.account,
        onRemoveSamples: canWrite && _expenses.any((item) => item.isSample)
            ? () => _confirmRemove()
            : null,
      );
    } else if (_loading) {
      page = const Center(child: CircularProgressIndicator());
    } else if (_failed) {
      page = Center(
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
      );
    } else {
      page = _content(canWrite);
    }
    return Scaffold(
      drawer: _drawer(),
      appBar: AppBar(
        title: Text(
          _page == _Page.expenses ? 'All in one' : _page.label,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (!isSettings)
            PopupMenuButton<String>(
              icon: Badge(
                isLabelVisible: _category != null,
                child: const Icon(Icons.filter_list),
              ),
              tooltip: _category == null
                  ? 'Lọc theo danh mục'
                  : _labelFor(_category!).label,
              initialValue: _category?.name ?? 'all',
              onSelected: (key) => setState(() {
                _category = key == 'all' ? null : ExpenseCategory.byName(key);
              }),
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'all',
                  child: Text('Tất cả danh mục'),
                ),
                for (final category in _categories)
                  PopupMenuItem(
                    value: category.name,
                    child: Text(category.label),
                  ),
              ],
            ),
          if (!isSettings && widget.account != null)
            IconButton(
              tooltip: 'Tải lại sổ chi tiêu',
              onPressed: canWrite ? () => _reload() : null,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: page,
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isSettings && canWrite)
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 12 : 20,
                6,
                compact ? 12 : 20,
                6,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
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
          NavigationBar(
            height: compact ? 64 : null,
            selectedIndex: _page.index,
            onDestinationSelected: (index) => _selectPage(_Page.values[index]),
            destinations: [
              for (final page in _Page.values)
                NavigationDestination(icon: Icon(page.icon), label: page.label),
            ],
          ),
        ],
      ),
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
    required this.showShared,
    required this.onPrevious,
    required this.onNext,
    required this.onChoose,
  });

  final DateTime month;
  final List<Expense> expenses;
  final bool showShared;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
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
        gradient: LinearGradient(
          colors: [
            Color.alphaBlend(
              colors.primary.withValues(alpha: 0.25),
              const Color(0xff132522),
            ),
            Color.alphaBlend(
              colors.primary.withValues(alpha: 0.45),
              const Color(0xff162a27),
            ),
          ],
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
                if (showShared)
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
    required this.category,
    required this.personalBook,
    required this.onEdit,
    required this.onRemove,
  });

  final Expense expense;
  final ExpenseCategory category;
  final bool personalBook;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(15),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: colors.surfaceContainerLowest,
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
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final detail = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            expense.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            personalBook
                                ? category.label
                                : '${category.label} · ${expense.book.label}',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          if (expense.note.isNotEmpty)
                            Text(
                              expense.note,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      );
                      final wide =
                          constraints.maxWidth >= 220 &&
                          MediaQuery.textScalerOf(context).scale(14) <= 17;
                      final amount = Column(
                        crossAxisAlignment: wide
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: [
                          Text(
                            vnd(expense.amountVnd),
                            textAlign: wide ? TextAlign.end : TextAlign.start,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          if (expense.shared)
                            Text(
                              'Chi chung',
                              style: TextStyle(
                                color: colors.primary,
                                fontSize: 11,
                              ),
                            ),
                        ],
                      );
                      return wide
                          ? Row(
                              children: [
                                Expanded(flex: 3, child: detail),
                                const SizedBox(width: 8),
                                Expanded(flex: 2, child: amount),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                detail,
                                const SizedBox(height: 3),
                                amount,
                              ],
                            );
                    },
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
  const _EmptyState({required this.monthHasEntries, required this.calendar});

  final bool monthHasEntries;
  final bool calendar;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 26),
    child: Column(
      children: [
        Icon(
          Icons.receipt_long_outlined,
          size: 36,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 10),
        Text(
          monthHasEntries
              ? 'Không có khoản chi phù hợp'
              : calendar
              ? 'Ngày này chưa có khoản chi'
              : 'Tháng này chưa có khoản chi',
        ),
      ],
    ),
  );
}
