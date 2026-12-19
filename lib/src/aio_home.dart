import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'aio_entrance.dart';
import 'aio_ui.dart';
import 'app_preferences.dart';
import 'circle_space.dart';
import 'connections.dart';
import 'day_tools.dart';
import 'daily_page.dart';
import 'water_reminders.dart';
import 'expense.dart';
import 'friend_qr.dart';
import 'expense_categories.dart';
import 'expense_feed.dart';
import 'expense_form.dart';
import 'expense_home.dart';
import 'expense_settings.dart';
import 'expense_store.dart';
import 'search_text.dart';
import 'tily_account.dart';
import 'usage_sharing.dart';
import 'tily_files.dart';
import 'tily_music.dart';
import 'tily_profile.dart';
import 'tily_theme.dart';
import 'tily_update_ui.dart';
import 'tily_vault.dart';

part 'home_shortcuts.dart';

enum _Tool {
  expenses('Chi tiêu', Icons.receipt_long_outlined, Color(0xff17785b)),
  calendar('Lịch', Icons.calendar_month_outlined, Color(0xff345bb2)),
  categories('Danh mục', Icons.category_outlined, Color(0xff985322)),
  music('Nhạc và video', Icons.library_music_outlined, Color(0xff8b459a)),
  files('Tệp và ảnh', Icons.folder_copy_outlined, Color(0xff1c6d90)),
  vault('Kho mật khẩu', Icons.lock_outline, Color(0xffa64463)),
  connections('Liên kết', Icons.people_outline, Color(0xff236b68)),
  weather('Thời tiết', Icons.wb_sunny_outlined, Color(0xffa66105)),
  clock('Đồng hồ', Icons.schedule_rounded, Color(0xff4560a3)),
  water('Uống nước', Icons.water_drop_outlined, Color(0xff127699)),
  notes('Ghi chú', Icons.sticky_note_2_outlined, Color(0xff995810)),
  tasks('Việc cần làm', Icons.task_alt_rounded, Color(0xff17785b));

  const _Tool(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

class AioHome extends StatefulWidget {
  const AioHome({
    super.key,
    required this.store,
    required this.account,
    required this.preferences,
    required this.onSignOut,
    required this.onProfileSaved,
  });

  final ExpenseStore store;
  final TiLySession account;
  final AppPreferences preferences;
  final Future<void> Function() onSignOut;
  final ValueChanged<TiLyUser> onProfileSaved;

  @override
  State<AioHome> createState() => _AioHomeState();
}

class _AioHomeState extends State<AioHome> with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _water.newDay();
      _feed.ensureLoaded();
    }
  }

  late DayState _day;
  late WaterReminders _water;
  WaterReminders _newWater() => WaterReminders(widget.account.user.id, () {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nghỉ một chút và uống nước nhé!')),
      );
    }
  })..restore();
  DayState _newDay() => DayState(widget.account.user.id, () {
    if (!mounted) return;
    SystemSound.play(SystemSoundType.alert);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.alarm),
        title: const Text('Đến giờ rồi!'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tắt báo thức'),
          ),
        ],
      ),
    );
  }, client: widget.account.client);
  late UsageSharing _usage;
  void _startSharing() {
    _usage = UsageSharing(widget.account)..start();
  }

  int _tab = 0;
  bool _hidden = false;
  late ExpenseFeed _feed;
  bool get _failed => _feed.failed;
  List<ExpenseCategory> get _categories => _feed.categories;
  void _setCategories(List<ExpenseCategory> items) =>
      _feed.setCategories(items);
  void _changed() => setState(() {});
  final _searchText = TextEditingController();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _usage.dispose();
    _water.dispose();
    _day.dispose();
    _feed.dispose();
    _searchText.dispose();
    super.dispose();
  }

  Future<void> _refresh() => _feed.refresh();

  Future<void> _editExpense() async {
    _usage.open('addExpense');
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final date = await Navigator.of(context).push<DateTime>(
      MaterialPageRoute(
        builder: (_) => ExpenseForm(
          personalBook:
              widget.account.user.personalLedger || widget.account.user.isGuest,
          canShare:
              widget.account.user.personalLedger &&
              !widget.account.user.isGuest,
          cloud: widget.account.user.personalLedger,
          categories: _categories,
          onSave: widget.store.save,
        ),
      ),
    );
    if (date == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã lưu khoản chi')));
    await _feed.refresh(afterWrite: true);
  }

  String _query = '';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startSharing();
    _day = _newDay();
    _water = _newWater();
    _loadOrder();
    _startFeed();
  }

  void _startFeed() {
    _feed = ExpenseFeed(widget.store, widget.account)..addListener(_changed);
    _feed.ensureLoaded();
  }

  @override
  void didUpdateWidget(AioHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account.user.id != widget.account.user.id ||
        oldWidget.account.client.url != widget.account.client.url ||
        oldWidget.preferences != widget.preferences) {
      _usage.dispose();
      _startSharing();
      _loadOrder();
      _tab = 0;
      _query = '';
      _hidden = false;
      _searchText.clear();
    }
    if (oldWidget.account.user.id != widget.account.user.id) {
      _day.dispose();
      _day = _newDay();
      _water.dispose();
      _water = _newWater();
    }
    if (!_feed.belongsTo(widget.store, widget.account)) {
      _feed.dispose();
      _startFeed();
    }
  }

  Iterable<_Tool> get _tools => _Tool.values.where(
    (tool) =>
        (tool != _Tool.connections ||
            (!widget.account.user.isGuest &&
                widget.account.user.personalLedger)) &&
        (tool != _Tool.vault || !kIsWeb),
  );

  bool get _social =>
      widget.account.user.personalLedger && !widget.account.user.isGuest;
  Future<void> _qr({bool scan = false}) async {
    _usage.open('qr');
    final user = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => FriendQr(widget.account.user.username, scan: scan),
      ),
    );
    if (mounted && user != null) {
      await _open(
        Connections(
          widget.account,
          inviting: true,
          recipient: user,
          reminders: _water,
        ),
      );
    }
  }

  Future<void> _open(Widget page) async {
    final scoped = withUpdateScope(context, page);
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => scoped));
  }

  void _openTool(_Tool tool) {
    _usage.open(tool.name);
    _open(switch (tool) {
      _Tool.expenses || _Tool.calendar => ExpenseHome(
        feed: _feed,
        store: widget.store,
        preferences: widget.preferences,
        account: widget.account,
        onSignOut: widget.onSignOut,
        onProfileSaved: widget.onProfileSaved,
        startInCalendar: tool == _Tool.calendar ? true : null,
      ),
      _Tool.categories => ExpenseCategories(
        initial: _categories,
        client: widget.account.client,
        onChanged: _setCategories,
      ),
      _Tool.music => TiLyMusic(session: widget.account),
      _Tool.files => TiLyFiles(user: widget.account.user),
      _Tool.vault => TiLyVault(session: widget.account),
      _Tool.clock => ClockPage(_day),
      _Tool.weather => WeatherPage(_day),
      _Tool.connections => Connections(widget.account, reminders: _water),
      _Tool.water => DailyPage(
        widget.account,
        DailyKind.water,
        reminders: _water,
      ),
      _Tool.notes => DailyPage(widget.account, DailyKind.notes),
      _Tool.tasks => DailyPage(widget.account, DailyKind.tasks),
    });
  }

  void _settings() => _open(
    Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: AioColumn(
        child: ListenableBuilder(
          listenable: widget.preferences,
          builder: (_, _) => ExpenseSettings(
            preferences: widget.preferences,
            account: widget.account,
            onSignOut: widget.onSignOut,
            onProfileSaved: widget.onProfileSaved,
            onRemoveSamples: null,
            categories: _categories,
            onCategoriesChanged: _setCategories,
            showTools: false,
          ),
        ),
      ),
    ),
  );

  void _notifications() => _open(
    Scaffold(
      appBar: AppBar(title: const Text('Thông báo')),
      body: AioColumn(
        child: ListView(
          padding: AioStyle.content,
          children: [
            if (!widget.account.user.personalLedger)
              const ListTile(
                title: Text('Máy chủ cũ đang dùng sổ gia đình.'),
                subtitle: Text(
                  'Tách sổ, liên kết và lặp khoản chi cần máy chủ 2.0.1.',
                ),
              ),
            if (_failed)
              AioStateView(
                'Chưa cập nhật được chi tiêu',
                onRetry: () {
                  Navigator.pop(context);
                  _refresh();
                },
              ),
            if (_social)
              _SocialNotices(widget.account, _water)
            else if (!_failed)
              const AioStateView(
                'Chưa có thông báo mới',
                icon: Icons.notifications_none_rounded,
              ),
            const Card(child: TiLyUpdateTile()),
          ],
        ),
      ),
    ),
  );

  void _editProfile() => _open(
    TiLyProfile(session: widget.account, onSaved: widget.onProfileSaved),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = widget.account.user;
    return Scaffold(
      resizeToAvoidBottomInset: _tab != 0,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AioStyle.maxWidth),
            child: switch (_tab) {
              1 => _search(),
              2 => ListView(
                padding: AioStyle.content,
                children: [
                  Text(
                    'Cá nhân',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Text(user.name.characters.first.toUpperCase()),
                      ),
                      title: Text(user.name),
                      subtitle: Text(user.roleLabel),
                    ),
                  ),
                  if (_social)
                    ListTile(
                      onTap: _qr,
                      leading: const Icon(Icons.qr_code),
                      title: const Text('Mã QR của tôi'),
                    ),
                  const AioSection('Tài khoản'),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          trailing: const Icon(Icons.chevron_right),
                          leading: const Icon(Icons.edit_outlined),
                          title: const Text('Chỉnh sửa hồ sơ'),
                          onTap: _editProfile,
                        ),
                        ListTile(
                          trailing: const Icon(Icons.chevron_right),
                          leading: const Icon(Icons.settings_outlined),
                          title: const Text('Cài đặt'),
                          onTap: () {
                            _usage.open('settings');
                            _settings();
                          },
                        ),
                        if (_usage.eligible)
                          ListTile(
                            leading: const Icon(Icons.privacy_tip_outlined),
                            title: const Text('Dữ liệu dùng thử'),
                            subtitle: const Text(
                              'Chính sách và lựa chọn chia sẻ',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _usage.settings(context),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: ListTile(
                      textColor: theme.colorScheme.error,
                      iconColor: theme.colorScheme.error,
                      leading: const Icon(Icons.logout),
                      title: const Text('Đăng xuất'),
                      onTap: _confirmSignOut,
                    ),
                  ),
                ],
              ),
              _ => _dashboard(context),
            },
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        height: MediaQuery.sizeOf(context).height < 500 ? 58 : null,
        selectedIndex: _tab,
        onDestinationSelected: (tab) {
          if (tab != _tab) _usage.open(['home', 'search', 'profile'][tab]);
          setState(() {
            FocusManager.instance.primaryFocus?.unfocus();
            _searchText.clear();
            _tab = tab;
            _query = '';
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_rounded),
            label: 'Tìm kiếm',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Cá nhân',
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        icon: const Icon(Icons.logout_rounded),
        title: const Text('Đăng xuất?'),
        content: Text(
          'Bạn sẽ đăng xuất tài khoản ${widget.account.user.name} trên thiết bị này.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (mounted && yes == true) await widget.onSignOut();
  }

  List<String> _order = const [];
  int _orderVersion = 0;
  String get _layoutOwner =>
      '${widget.account.client.url ?? 'web'}.${widget.account.user.id}';
  List<_Tool> get _shortcuts => _pinned(_tools, _order);

  Future<void> _loadOrder() async {
    final version = ++_orderVersion;
    _order = const [];
    try {
      final saved = await widget.preferences.homeOrder(_layoutOwner);
      if (mounted && version == _orderVersion) setState(() => _order = saved);
    } catch (_) {
      // The default grid is usable while local settings are unavailable.
    }
  }

  Future<void> _arrange() async {
    final owner = _layoutOwner;
    final prefs = widget.preferences;
    final result = await Navigator.push<List<_Tool>>(
      context,
      MaterialPageRoute(
        builder: (_) => _ShortcutEditor(
          initial: _shortcuts,
          available: _tools.toList(),
          save: (tools) =>
              prefs.saveHomeOrder(owner, [for (final t in tools) t.name]),
        ),
      ),
    );
    if (mounted && owner == _layoutOwner && result != null) {
      ++_orderVersion;
      setState(() => _order = result.map((t) => t.name).toList());
    }
  }

  Future<void> _linkMenu() async {
    if (!_social) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            Text('Thêm liên kết', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),
            for (final action in const [
              (
                'invite',
                'Mời bằng tên đăng nhập',
                Icons.person_add_alt_1_outlined,
              ),
              ('scan', 'Quét QR', Icons.qr_code_scanner),
              ('code', 'Mã QR của tôi', Icons.qr_code_rounded),
              ('manage', 'Quản lý liên kết', Icons.people_outline),
            ])
              ListTile(
                leading: AioIcon(action.$3),
                title: Text(action.$2),
                onTap: () => Navigator.pop(ctx, action.$1),
              ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null || !_social) return;
    if (choice == 'scan' || choice == 'code') {
      await _qr(scan: choice == 'scan');
    } else {
      _usage.open('connections');
      await _open(
        Connections(
          widget.account,
          inviting: choice == 'invite',
          reminders: _water,
        ),
      );
    }
  }

  Widget _greeting(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final user = widget.account.user;
    Widget action(String label, IconData glyph, VoidCallback run) =>
        SizedBox.square(
          dimension: 48,
          child: IconButton(
            tooltip: label,
            onPressed: run,
            style: IconButton.styleFrom(
              shape: const CircleBorder(),
              backgroundColor: colors.surfaceContainer,
              foregroundColor: colors.primary,
            ),
            icon: Icon(glyph, size: 22),
          ),
        );
    return Row(
      children: [
        IconButton(
          tooltip: 'Mở hồ sơ',
          padding: EdgeInsets.zero,
          onPressed: () {
            _usage.open('profile');
            setState(() => _tab = 2);
          },
          icon: CircleAvatar(
            radius: 23,
            backgroundColor: colors.primaryContainer,
            foregroundColor: colors.onPrimaryContainer,
            child: Text(
              user.name.characters.first.toUpperCase(),
              style: theme.textTheme.titleMedium,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Xin chào', style: theme.textTheme.bodySmall),
                ),
              ),
              Expanded(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    user.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: MediaQuery.sizeOf(context).width < 360
                          ? 17
                          : 21,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        if (_social) ...[
          action('Thêm liên kết', Icons.person_add_alt_1_outlined, _linkMenu),
          const SizedBox(width: 8),
        ],
        action(
          'Thông báo',
          _failed
              ? Icons.notifications_active_outlined
              : Icons.notifications_none_rounded,
          () {
            _usage.open('notices');
            _notifications();
          },
        ),
      ],
    );
  }

  Widget _summary(BuildContext context) {
    final now = DateTime.now();
    final entries = _feed.entries;
    final monthly = entries?.where((e) => DateUtils.isSameMonth(e.date, now));
    if (_failed && entries == null) {
      return Card(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Chưa tải được chi tiêu'),
              ),
            ),
            TextButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }
    return AioEntrance(
      child: AioSummary(
        child: LayoutBuilder(
          builder: (context, box) {
            final small = box.maxHeight < 158;
            final tiny = box.maxHeight < 127;
            final pad = small ? 12.0 : 20.0;
            final total = monthly == null
                ? const LinearProgressIndicator()
                : AioTotal(
                    _hidden
                        ? '••••••'
                        : vnd(
                            monthly.fold<int>(0, (sum, e) => sum + e.amountVnd),
                          ),
                  );
            final add = FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xffffd18b),
                foregroundColor: const Color(0xff282013),
                minimumSize: const Size(48, 48),
                padding: EdgeInsets.symmetric(
                  horizontal: small ? 12 : 16,
                  vertical: 6,
                ),
              ),
              onPressed: _editExpense,
              icon: const Icon(Icons.add_rounded),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Thêm khoản chi'),
              ),
            );
            return Padding(
              padding: EdgeInsets.fromLTRB(
                pad,
                small ? 0 : 6,
                8,
                small ? 6 : 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: _refresh,
                              child: Text(
                                _failed
                                    ? 'Đang hiển thị dữ liệu cũ'
                                    : 'Đã chi tháng ${monthLabel(now)}',
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: _hidden ? 'Hiện số tiền' : 'Ẩn số tiền',
                        color: Colors.white,
                        icon: Icon(
                          _hidden
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                        ),
                        onPressed: () => setState(() => _hidden = !_hidden),
                      ),
                      IconButton(
                        tooltip: 'Làm mới chi tiêu',
                        color: Colors.white,
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                        onPressed: _refresh,
                      ),
                    ],
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: EdgeInsets.only(right: pad),
                              child: total,
                            ),
                          ),
                        ),
                        if (tiny)
                          IconButton.filled(
                            tooltip: 'Thêm khoản chi',
                            onPressed: _editExpense,
                            icon: const Icon(Icons.add_rounded),
                          ),
                      ],
                    ),
                  ),
                  if (!tiny) ...[
                    SizedBox(height: small ? 4 : 14),
                    Align(alignment: Alignment.centerLeft, child: add),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _dashboard(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final wide = bounds.maxHeight < 435 && bounds.maxWidth >= 480;
        final horizontal = bounds.maxWidth < 360 ? 12.0 : 16.0;
        final gap = bounds.maxHeight < 570 ? 6.0 : 14.0;
        final summaryHeight = (bounds.maxHeight * .27).clamp(128.0, 194.0);
        final headerHeight = bounds.maxHeight < 570 ? 50.0 : 58.0;
        final heading = Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Tiện ích', style: theme.textTheme.titleMedium),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _arrange,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Sắp xếp'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
          ],
        );
        final grid = _HomeGrid(_shortcuts, _openTool, _arrange);
        final header = SizedBox(
          height: headerHeight,
          child: _greeting(context),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(horizontal, gap, horizontal, gap),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        children: [
                          header,
                          SizedBox(height: gap),
                          Expanded(child: _summary(context)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 6,
                      child: Column(
                        children: [
                          heading,
                          Expanded(child: grid),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    SizedBox(height: gap),
                    SizedBox(height: summaryHeight, child: _summary(context)),
                    if (bounds.maxHeight > 610) const SizedBox(height: 8),
                    heading,
                    Expanded(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 410),
                          child: grid,
                        ),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _search() {
    final matches = _tools.where(
      (tool) => searchText(switch (tool) {
        _Tool.clock => 'Đồng hồ báo thức',
        _Tool.water => 'Uống nước nhắc uống nước nước uống',
        _Tool.notes => 'Ghi chú note sổ tay',
        _Tool.tasks => 'Việc cần làm checklist công việc',
        _Tool.weather => 'Thời tiết dự báo nhiệt độ',
        _Tool.music => 'Nhạc và video YouTube MP3 MP4',
        _ => tool.label,
      }).contains(_query),
    );
    return ListView(
      padding: AioStyle.content,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Text('Tìm tiện ích', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 16),
        TextField(
          controller: _searchText,
          onChanged: (value) => setState(() => _query = searchText(value)),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Tên tiện ích',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _searchText.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xóa từ khóa',
                    onPressed: () {
                      _searchText.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        if (matches.isEmpty)
          const AioStateView(
            'Không tìm thấy tiện ích',
            icon: Icons.search_off,
            detail: 'Thử nhập một từ ngắn hơn.',
          )
        else
          Card(
            child: Column(
              children: [
                for (final tool in matches)
                  ListTile(
                    leading: AioIcon(tool.icon, color: tool.color),
                    title: Text(tool.label),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openTool(tool),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SocialNotices extends StatefulWidget {
  const _SocialNotices(this.account, this.reminders);
  final WaterReminders reminders;
  final TiLySession account;
  @override
  State<_SocialNotices> createState() => _SocialNoticesState();
}

class _SocialNoticesState extends State<_SocialNotices> {
  late Future<List<dynamic>> _circles = widget.account.client.circles();
  void refresh() => setState(() {
    _circles = widget.account.client.circles();
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
    future: _circles,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const AioLoading();
      }
      if (snapshot.hasError) {
        return AioStateView('Chưa tải được lời mời và thư', onRetry: refresh);
      }
      final list = snapshot.requireData.where(
        (c) => c['accepted'] == false || (c['unread'] ?? 0) > 0,
      );
      if (list.isEmpty) {
        return const AioStateView(
          'Chưa có lời mời hay thư mới',
          icon: Icons.notifications_none_rounded,
        );
      }
      return Column(
        children: [
          for (final c in list)
            Card(
              child: ListTile(
                leading: AioIcon(
                  c['accepted']
                      ? Icons.mark_email_unread_outlined
                      : Icons.person_add_outlined,
                ),
                title: Text(c['name']),
                subtitle: Text(
                  c['accepted']
                      ? '${c["unread"]} thư chưa đọc'
                      : 'Lời mời từ ${c["creator"]}',
                ),
                onTap: () async {
                  await Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => c['accepted']
                          ? CircleSpace(
                              widget.account,
                              c,
                              inbox: true,
                              reminders: widget.reminders,
                            )
                          : Connections(
                              widget.account,
                              reminders: widget.reminders,
                            ),
                    ),
                  );
                  if (mounted) refresh();
                },
              ),
            ),
        ],
      );
    },
  );
}
