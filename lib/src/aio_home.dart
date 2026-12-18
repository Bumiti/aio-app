import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'aio_entrance.dart';
import 'aio_ui.dart';
import 'app_preferences.dart';
import 'circle_space.dart';
import 'connections.dart';
import 'day_tools.dart';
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
  clock('Đồng hồ', Icons.alarm_outlined, Color(0xff4560a3)),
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

class _AioHomeState extends State<AioHome> {
  late DayState _day = _newDay();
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
    _day.dispose();
    _feed.dispose();
    _searchText.dispose();
    super.dispose();
  }

  Future<void> _refresh() => _feed.refresh();

  Future<void> _editExpense([Expense? expense]) async {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final date = await Navigator.of(context).push<DateTime>(
      MaterialPageRoute(
        builder: (_) => ExpenseForm(
          expense: expense,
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
      await _open(Connections(widget.account, inviting: true, recipient: user));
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
    _Tool.clock => DayTools(_day),
    _Tool.connections => Connections(widget.account),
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
              _SocialNotices(widget.account)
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
                      onTap: widget.onSignOut,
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

  Widget _dashboard(BuildContext context) {
    final theme = Theme.of(context);
    final user = widget.account.user;
    final now = DateTime.now();
    final entries = _feed.entries;
    final monthly = entries?.where((e) => DateUtils.isSameMonth(e.date, now));
    final tools = _tools
        .where((t) => !widget.account.user.isGuest || t != _Tool.clock)
        .toList();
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
              if (_social)
                IconButton(
                  tooltip: 'Thêm liên kết',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () =>
                      _open(Connections(widget.account, inviting: true)),
                ),
              IconButton(
                tooltip: 'Thông báo',
                onPressed: _notifications,
                icon: Icon(
                  _failed
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_none_rounded,
                ),
              ),
              IconButton(
                tooltip: 'Cài đặt',
                onPressed: _settings,
                icon: const Icon(Icons.settings_outlined),
              ),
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
          AioSection(
            'Tiện ích',
            action: IconButton(
              tooltip: 'Đồng hồ, thời tiết và báo thức',
              onPressed: () => _openTool(_Tool.clock),
              icon: const Icon(Icons.access_time_rounded),
            ),
          ),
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
          if (!widget.account.user.isGuest)
            DayCard(_day, () => _openTool(_Tool.clock)),
          if (entries != null && entries.isNotEmpty && !_hidden) ...[
            AioSection(
              'Chi gần đây',
              action: TextButton(
                onPressed: () => _openTool(_Tool.expenses),
                child: const Text('Xem tất cả'),
              ),
            ),
            Card(
              child: Column(
                children: [
                  for (final expense in entries.take(3)) _recent(expense),
                ],
              ),
            ),
          ],
          if (widget.account.user.isGuest)
            DayCard(_day, () => _openTool(_Tool.clock)),
        ],
      ),
    );
  }

  Widget _recent(Expense entry) {
    final category = _categories.firstWhere(
      (c) => c == entry.category,
      orElse: () => entry.category,
    );
    final theme = Theme.of(context);
    final amount = Text(
      vnd(entry.amountVnd),
      style: theme.textTheme.titleSmall,
    );
    final stacked =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(14) > 17;
    return ListTile(
      onTap: _failed ? null : () => _editExpense(entry),
      leading: AioIcon(category.icon, color: category.color),
      title: Text(entry.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(dateLabel(entry.date)), if (stacked) amount],
      ),
      trailing: stacked
          ? null
          : ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .34,
              ),
              child: FittedBox(fit: BoxFit.scaleDown, child: amount),
            ),
    );
  }

  Widget _search() {
    final matches = _tools.where(
      (tool) => searchText(
        tool == _Tool.clock ? 'Đồng hồ thời tiết báo thức' : tool.label,
      ).contains(_query),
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
  const _SocialNotices(this.account);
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
                          ? CircleSpace(widget.account, c, inbox: true)
                          : Connections(widget.account),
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
