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
import 'tily_admin.dart';
import 'tily_files.dart';
import 'tily_music.dart';
import 'tily_profile.dart';
import 'tily_theme.dart';
import 'tily_update_ui.dart';
import 'tily_vault.dart';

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
  tasks('Việc cần làm', Icons.task_alt_rounded, Color(0xff17785b)),
  admin('Quản trị', Icons.admin_panel_settings_outlined, Color(0xff545eb2));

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
    if (state == AppLifecycleState.resumed) _water.newDay();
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
    _water.dispose();
    _day.dispose();
    _feed.dispose();
    _searchText.dispose();
    super.dispose();
  }

  Future<void> _refresh() => _feed.refresh();

  Future<void> _editExpense() async {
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
    _day = _newDay();
    _water = _newWater();
    _startFeed();
  }

  void _startFeed() {
    _feed = ExpenseFeed(widget.store, widget.account)..addListener(_changed);
    _feed.ensureLoaded();
  }

  @override
  void didUpdateWidget(AioHome oldWidget) {
    super.didUpdateWidget(oldWidget);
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
        (tool != _Tool.admin || widget.account.user.isAdmin) &&
        (tool != _Tool.vault || !kIsWeb),
  );

  bool get _social =>
      widget.account.user.personalLedger && !widget.account.user.isGuest;
  Future<void> _qr({bool scan = false}) async {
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

  void _openTool(_Tool tool) => _open(switch (tool) {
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
    _Tool.admin => TiLyAdmin(session: widget.account),
  });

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
                          onTap: _settings,
                        ),
                        if (user.isAdmin)
                          ListTile(
                            leading: const Icon(
                              Icons.admin_panel_settings_outlined,
                            ),
                            title: const Text('Quản trị'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _openTool(_Tool.admin),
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
        selectedIndex: _tab,
        onDestinationSelected: (tab) {
          if (tab == 3) {
            _qr(scan: true);
            return;
          }
          setState(() {
            FocusManager.instance.primaryFocus?.unfocus();
            _searchText.clear();
            _tab = tab;
            _query = '';
          });
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.search_rounded),
            label: 'Tìm kiếm',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Cá nhân',
          ),
          if (_social)
            const NavigationDestination(
              icon: Icon(Icons.qr_code_scanner),
              label: 'Quét QR',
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

  Widget _quickActions(ColorScheme colors) {
    Widget action(
      String label,
      IconData glyph,
      VoidCallback run, {
      bool exit = false,
    }) {
      return SizedBox.square(
        dimension: 48,
        child: IconButton(
          tooltip: label,
          onPressed: run,
          style: IconButton.styleFrom(
            shape: const CircleBorder(),
            backgroundColor: exit
                ? colors.errorContainer.withValues(alpha: .52)
                : colors.surfaceContainer,
            foregroundColor: exit ? colors.onErrorContainer : colors.primary,
          ),
          icon: Icon(glyph, size: 22),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_social)
              action(
                'Thêm liên kết',
                Icons.person_add_alt_1_outlined,
                () => _open(
                  Connections(
                    widget.account,
                    inviting: true,
                    reminders: _water,
                  ),
                ),
              )
            else
              action('Làm mới', Icons.refresh_rounded, _refresh),
            const SizedBox(width: 6),
            action(
              'Thông báo',
              _failed
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_none_rounded,
              _notifications,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            action('Cài đặt', Icons.settings_outlined, _settings),
            const SizedBox(width: 6),
            action(
              'Đăng xuất',
              Icons.logout_rounded,
              _confirmSignOut,
              exit: true,
            ),
          ],
        ),
      ],
    );
  }

  Widget _dashboard(BuildContext context) {
    final theme = Theme.of(context);
    final user = widget.account.user;
    final now = DateTime.now();
    final entries = _feed.entries;
    final monthly = entries?.where((e) => DateUtils.isSameMonth(e.date, now));
    final tools = _tools.where((tool) => tool != _Tool.admin).toList();
    final large = MediaQuery.textScalerOf(context).scale(14) > 17;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AioStyle.content,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Mở hồ sơ',
                padding: EdgeInsets.zero,
                onPressed: () => setState(() => _tab = 2),
                icon: CircleAvatar(
                  radius: 23,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  foregroundColor: theme.colorScheme.onPrimaryContainer,
                  child: Text(
                    user.name.characters.first.toUpperCase(),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Xin chào', style: theme.textTheme.bodySmall),
                    Text(
                      user.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: large && MediaQuery.sizeOf(context).width < 380
                          ? theme.textTheme.titleSmall
                          : theme.textTheme.titleLarge,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _quickActions(theme.colorScheme),
            ],
          ),
          const SizedBox(height: 20),
          if (!widget.account.user.personalLedger)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Máy chủ cũ đang dùng sổ gia đình. Tách sổ, liên kết và lặp khoản chi cần máy chủ 2.0.1.',
                ),
              ),
            ),
          if (_failed && entries == null)
            Card(
              child: AioStateView('Chưa tải được chi tiêu', onRetry: _refresh),
            )
          else
            AioEntrance(
              child: AioSummary(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text('Đã chi tháng ${monthLabel(now)}'),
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
                        ],
                      ),
                      if (monthly == null)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: LinearProgressIndicator(),
                        )
                      else
                        AioTotal(
                          _hidden
                              ? '••••••'
                              : vnd(
                                  monthly.fold<int>(
                                    0,
                                    (sum, e) => sum + e.amountVnd,
                                  ),
                                ),
                        ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xffffd18b),
                          foregroundColor: const Color(0xff282013),
                        ),
                        onPressed: _editExpense,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Thêm khoản chi'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_failed && entries != null)
            ListTile(
              title: const Text('Đang hiển thị dữ liệu cũ'),
              trailing: const Icon(Icons.refresh),
              onTap: _refresh,
            ),
          const AioSection('Tiện ích'),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: LayoutBuilder(
                builder: (context, box) {
                  final columns = large && box.maxWidth < 480 ? 2 : 3;
                  return Wrap(
                    children: [
                      for (final tool in tools)
                        SizedBox(
                          width: box.maxWidth / columns,
                          child: InkWell(
                            borderRadius: AioStyle.card,
                            onTap: () => _openTool(tool),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 2,
                              ),
                              child: Column(
                                children: [
                                  AioIcon(
                                    tool.icon,
                                    color: tool.color,
                                    size: 48,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    tool.label,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (user.isAdmin) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const AioIcon(Icons.admin_panel_settings_outlined),
                title: const Text('Quản trị'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openTool(_Tool.admin),
              ),
            ),
          ],
        ],
      ),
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
