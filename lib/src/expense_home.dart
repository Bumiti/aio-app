import 'package:material_ui/material_ui.dart';

import 'aio_ui.dart';
import 'app_preferences.dart';
import 'expense.dart';
import 'expense_calendar.dart';
import 'expense_feed.dart';
import 'expense_filter_sheet.dart';
import 'expense_form.dart';
import 'expense_ledger.dart';
import 'expense_settings.dart';
import 'expense_store.dart';
import 'tily_account.dart';
import 'tily_theme.dart';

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
    this.feed,
    this.preview = false,
    this.preferences,
    this.onSignOut,
    this.onProfileSaved,
    this.account,
    this.startInCalendar,
  });

  final ExpenseStore store;
  final ExpenseFeed? feed;
  final bool preview;
  final AppPreferences? preferences;
  final Future<void> Function()? onSignOut;
  final ValueChanged<TiLyUser>? onProfileSaved;
  final TiLySession? account;
  final bool? startInCalendar;

  @override
  State<ExpenseHome> createState() => _ExpenseHomeState();
}

class _ExpenseHomeState extends State<ExpenseHome> {
  late ExpenseFeed _feed;
  ExpenseFilter _criteria = const ExpenseFilter.empty();
  List<Expense> get _expenses => _feed.entries ?? const [];
  List<ExpenseCategory> get _categories => _feed.categories;
  ExpenseLedger get _ledger => _feed.ledger;
  bool get _loading => _feed.entries == null && !_feed.failed;
  bool get _failed => _feed.failed;

  void _changed() => setState(() {});

  void _attach() {
    final feed = widget.feed;
    _feed = feed != null && feed.belongsTo(widget.store, widget.account)
        ? feed
        : ExpenseFeed(widget.store, widget.account);
    _feed.addListener(_changed);
    _feed.ensureLoaded();
  }

  void _detach(ExpenseFeed? owner) {
    _feed.removeListener(_changed);
    if (!identical(owner, _feed)) _feed.dispose();
  }

  @override
  void dispose() {
    _detach(widget.feed);
    super.dispose();
  }

  @override
  void didUpdateWidget(ExpenseHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.feed != widget.feed ||
        !_feed.belongsTo(widget.store, widget.account)) {
      _detach(oldWidget.feed);
      _criteria = const ExpenseFilter.empty();
      _book = null;
      _view = ExpenseScope.all;
      _attach();
    }
  }

  Future<void> _openFilter() async {
    final next = await showExpenseFilter(
      context,
      ledger: _ledger,
      month: _month,
      book: _book,
      scope: _view,
      initial: _criteria,
    );
    if (mounted && next != null) setState(() => _criteria = next);
  }

  void _resetFilters() => setState(() {
    _criteria = const ExpenseFilter.empty();
    _book = null;
    _view = ExpenseScope.all;
  });

  late DateTime _month;
  late DateTime _day;
  late _Page _page;
  ExpenseScope _view = ExpenseScope.all;
  ExpenseBook? _book;
  bool _weekly = false;
  bool _singleDay = false;
  bool get _personalBook =>
      widget.account?.user.personalLedger == true ||
      widget.account?.user.isGuest == true;
  bool _mutating = false;

  @override
  void initState() {
    super.initState();
    _day = DateUtils.dateOnly(DateTime.now());
    _month = DateTime(_day.year, _day.month);
    _page =
        (widget.startInCalendar ?? widget.preferences?.openCalendar ?? false)
        ? _Page.calendar
        : _Page.expenses;
    _attach();
  }

  Future<void> _reload() => _feed.refresh();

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
    if (mounted && date != null) {
      setState(() {
        _singleDay = true;
        _setDay(date);
      });
    }
  }

  Future<void> _openForm([Expense? expense]) async {
    if (_mutating) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() => _mutating = true);
    final store = widget.store;
    var savedBook = _book;
    try {
      final date = await Navigator.of(context).push<DateTime>(
        MaterialPageRoute(
          builder: (_) => ExpenseForm(
            expense: expense,
            initialDate: _page == _Page.calendar ? _day : null,
            initialBook: _book ?? ExpenseBook.bumiti,
            personalBook: _personalBook,
            canShare: _personalBook && widget.account?.user.isGuest == false,
            cloud: widget.account?.user.personalLedger == true,
            categories: _categories,
            onSave: (entry) async {
              await store.save(entry);
              savedBook = entry.book;
            },
          ),
        ),
      );
      if (date == null || !mounted || !identical(widget.store, store)) return;
      setState(() {
        _setDay(date);
        if (_book != null) _book = savedBook;
        _view = ExpenseScope.all;
        _criteria = const ExpenseFilter.empty();
      });
      await _feed.refresh(afterWrite: true);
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
        await widget.store.remove(expense);
      }
      await _feed.refresh(afterWrite: true);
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
    final calendar = _page == _Page.calendar;
    final matches = _ledger.select(
      _month,
      book: _book,
      scope: _view,
      filter: _criteria,
    );
    final fullWeek = calendar && _weekly && !_singleDay;
    final monday = DateTime(_day.year, _day.month, _day.day - _day.weekday + 1);
    final dates = List.generate(
      7,
      (i) => DateTime(monday.year, monday.month, monday.day + i),
    );
    final periods = [
      matches,
      if (calendar && _weekly)
        for (final offset in [-1, 1])
          if (dates.any(
            (day) =>
                day.month == DateTime(_month.year, _month.month + offset).month,
          ))
            _ledger.select(
              DateTime(_month.year, _month.month + offset),
              book: _book,
              scope: _view,
              filter: _criteria,
            ),
    ];
    final allDays = {for (final result in periods) ...result.byDay};
    final byDate = calendar
        ? <DateTime, List<Expense>>{
            for (final day in fullWeek ? dates : [_day])
              if (allDays.containsKey(day)) day: allDays[day]!,
          }
        : matches.byDay;
    final filtered = _criteria.active || _view != ExpenseScope.all;
    final dayCount = byDate.values.expand((v) => v).length;
    final periodSum = byDate.values
        .expand((v) => v)
        .fold<int>(0, (sum, e) => sum + e.amountVnd);
    return RefreshIndicator(
      onRefresh: () => _reload(),
      child: ListView(
        key: ValueKey(_page),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AioStyle.content,
        children: [
          SegmentedButton<_Page>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _Page.expenses, label: Text('Danh sách')),
              ButtonSegment(value: _Page.calendar, label: Text('Lịch')),
            ],
            selected: {_page},
            onSelectionChanged: (value) => _selectPage(value.first),
          ),
          const SizedBox(height: 12),
          if (_failed)
            ListTile(
              title: const Text('Đang hiển thị dữ liệu cũ'),
              subtitle: const Text('Chạm để tải lại trước khi chỉnh sửa.'),
              trailing: const Icon(Icons.refresh),
              onTap: () => _reload(),
            ),
          if (_criteria.active)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  if (_criteria.query.isNotEmpty)
                    InputChip(
                      avatar: const Icon(Icons.search, size: 18),
                      label: Text(
                        _criteria.query,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onDeleted: () => setState(
                        () => _criteria = ExpenseFilter(
                          query: '',
                          categories: _criteria.categories,
                        ),
                      ),
                    ),
                  for (final category in _criteria.categories)
                    InputChip(
                      label: Text(
                        _ledger.labelFor(category).label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onDeleted: () => setState(
                        () => _criteria = ExpenseFilter(
                          query: _criteria.query,
                          categories: {..._criteria.categories}
                            ..remove(category),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (widget.preview)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Bản xem thử • Thay đổi chỉ giữ trong phiên này'),
            ),
          if (calendar)
            ExpenseCalendar(
              month: _month,
              selected: _day,
              weekly: _weekly,
              onWeekly: (v) => setState(() {
                _weekly = v;
                _singleDay = false;
              }),
              onWeek: (v) => setState(() {
                _singleDay = false;
                _setDay(v);
              }),
              totals: {for (final result in periods) ...result.totals},
              onSelect: (date) => setState(() {
                _singleDay = !_singleDay || date != _day;
                _setDay(date);
              }),
              onMonth: _stepMonth,
              onToday: () => setState(() {
                _singleDay = true;
                _setDay(DateTime.now());
              }),
              onChooseMonth: _pickMonth,
            )
          else
            _MonthSummary(
              month: _month,
              results: matches,
              filtered: filtered,
              showShared:
                  widget.account?.user.isGuest != true &&
                  _view == ExpenseScope.all &&
                  (widget.preferences?.showSharedTotal ?? true),
              onPrevious: _month.year == 2000 && _month.month == 1
                  ? null
                  : () => _stepMonth(-1),
              onNext: _month.year == 2100 && _month.month == 12
                  ? null
                  : () => _stepMonth(1),
              onChoose: _pickMonth,
            ),
          const SizedBox(height: 12),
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
                ? fullWeek
                      ? 'Tuần ${dateLabel(monday)} – ${dateLabel(dates.last)}'
                      : '${weekdayLabel(_day)} · ${dateLabel(_day)}'
                : _personalBook
                ? 'Sổ cá nhân'
                : 'Khoản chi',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (calendar && _weekly && _singleDay)
            TextButton(
              onPressed: () => setState(() => _singleDay = false),
              child: const Text('Xem cả tuần'),
            ),
          if (calendar) Text('$dayCount khoản · ${vnd(periodSum)}'),
          const SizedBox(height: 8),
          if (widget.account?.user.isGuest != true)
            Wrap(
              spacing: 8,
              children: [
                _filter('Tất cả', ExpenseScope.all),
                _filter('Chi chung', ExpenseScope.shared),
                _filter('Chi riêng', ExpenseScope.personal),
              ],
            ),
          const SizedBox(height: 10),
          if (byDate.isEmpty) ...[
            _EmptyState(
              monthHasEntries: filtered || _book != null,
              calendar: calendar,
            ),
            if (filtered || _book != null)
              Center(
                child: TextButton.icon(
                  onPressed: _resetFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: const Text('Xóa bộ lọc'),
                ),
              ),
          ],
          for (final day in byDate.entries) ...[
            if (!calendar || fullWeek)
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
                category: _ledger.labelFor(expense.category),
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
    final Widget page;
    if (isSettings) {
      page = ListenableBuilder(
        listenable: widget.preferences ?? const AlwaysStoppedAnimation(0),
        builder: (_, _) => ExpenseSettings(
          preferences: widget.preferences,
          onSignOut: widget.onSignOut,
          onProfileSaved: widget.onProfileSaved,
          categories: _categories,
          onCategoriesChanged: _feed.setCategories,
          account: widget.account,
          onRemoveSamples: canWrite && _expenses.any((item) => item.isSample)
              ? () => _confirmRemove()
              : null,
        ),
      );
    } else if (_loading) {
      page = const AioLoading(label: 'Đang tải chi tiêu…');
    } else if (_failed && _expenses.isEmpty) {
      page = Center(
        child: SingleChildScrollView(
          child: AioStateView(
            'Chưa tải được chi tiêu',
            onRetry: () => _reload(),
          ),
        ),
      );
    } else {
      page = _content(canWrite);
    }
    return Scaffold(
      endDrawer: _drawer(),
      appBar: AppBar(
        title: Text(
          isSettings
              ? 'Cài đặt'
              : Navigator.canPop(context)
              ? 'Chi tiêu'
              : 'All in one',
        ),
        actions: [
          if (!isSettings)
            IconButton(
              tooltip: 'Tìm và lọc khoản chi',
              onPressed: _loading || _mutating ? null : _openFilter,
              icon: Badge.count(
                isLabelVisible: _criteria.active,
                count: _criteria.count,
                child: const Icon(Icons.manage_search_rounded),
              ),
            ),
          if (!isSettings &&
              widget.account != null &&
              MediaQuery.sizeOf(context).width >= 380 &&
              MediaQuery.textScalerOf(context).scale(14) < 18)
            IconButton(
              tooltip: 'Tải lại sổ chi tiêu',
              onPressed: _mutating ? null : () => _reload(),
              icon: const Icon(Icons.refresh),
            ),
          Builder(
            builder: (context) => IconButton(
              tooltip: 'Mở menu chi tiêu',
              onPressed: () => Scaffold.of(context).openEndDrawer(),
              icon: const Icon(Icons.menu_rounded),
            ),
          ),
        ],
      ),
      body: AioColumn(child: page),
      bottomNavigationBar: isSettings || !canWrite
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Align(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AioStyle.maxWidth - 32,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _openForm,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Thêm khoản chi'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _filter(String label, ExpenseScope view) => ChoiceChip(
    label: Text(label),
    selected: _view == view,
    showCheckmark: false,
    onSelected: (_) => setState(() => _view = view),
  );
}

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({
    required this.month,
    required this.results,
    required this.filtered,
    required this.showShared,
    required this.onPrevious,
    required this.onNext,
    required this.onChoose,
  });

  final DateTime month;
  final ExpenseResults results;
  final bool filtered;
  final bool showShared;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    return AioSummary(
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
            Text(
              filtered ? 'Tổng sau lọc' : 'Tổng chi',
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 4),
            AioTotal(vnd(results.total)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                Text(
                  '${results.count} khoản chi',
                  style: const TextStyle(color: Color(0xffe2eeea)),
                ),
                if (showShared)
                  Text(
                    'Chi chung ${vnd(results.shared)}',
                    style: const TextStyle(color: Color(0xffe2eeea)),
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
    const shape = RoundedRectangleBorder(borderRadius: AioStyle.card);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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
                AioIcon(category.icon, color: category.color, size: 40),
                const SizedBox(width: 12),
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
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (expense.recurrence != 'none')
                            Text('↻ ${repeatLabels[expense.recurrence]}'),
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
  Widget build(BuildContext context) => AioStateView(
    monthHasEntries
        ? 'Không có khoản chi phù hợp'
        : calendar
        ? 'Ngày này chưa có khoản chi'
        : 'Tháng này chưa có khoản chi',
    icon: Icons.receipt_long_outlined,
    detail: monthHasEntries ? 'Thử đổi bộ lọc hoặc chọn sổ khác.' : null,
  );
}
