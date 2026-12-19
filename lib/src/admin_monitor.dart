import 'package:material_ui/material_ui.dart';

import 'activity_view.dart';
import 'aio_ui.dart';
import 'app_preferences.dart';
import 'tily_account.dart';
import 'tily_admin.dart';
import 'tily_theme.dart';

const _labels = {
  'home': 'Home',
  'expenses': 'Chi tiêu',
  'calendar': 'Lịch',
  'categories': 'Danh mục',
  'music': 'Nhạc và video',
  'files': 'Tệp và ảnh',
  'vault': 'Kho mật khẩu',
  'connections': 'Liên kết',
  'weather': 'Thời tiết',
  'clock': 'Đồng hồ',
  'water': 'Uống nước',
  'notes': 'Ghi chú',
  'tasks': 'Việc cần làm',
  'qr': 'Mã QR',
  'addExpense': 'Thêm khoản chi',
  'notices': 'Thông báo',
  'settings': 'Cài đặt',
  'profile': 'Cá nhân',
  'search': 'Tìm kiếm',
};
String _time(dynamic value) {
  final d = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (d == null) return 'Chưa có lượt mở';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)} · ${two(d.hour)}:${two(d.minute)}';
}

String _period(int days) => days == 1 ? '24 giờ' : '$days ngày';
typedef _Row = Map<String, dynamic>;

class AdminMonitor extends StatefulWidget {
  const AdminMonitor({
    super.key,
    required this.session,
    required this.preferences,
    required this.onSignOut,
  });
  final TiLySession session;
  final AppPreferences preferences;
  final Future<void> Function() onSignOut;
  @override
  State<AdminMonitor> createState() => _AdminMonitorState();
}

class _AdminMonitorState extends State<AdminMonitor> {
  int days = 7;
  bool people = true;
  String query = '';
  final _filter = TextEditingController();
  late Future<_Row> report = widget.session.client.usageSummary(days);
  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  void refresh() => setState(() {
    report = widget.session.client.usageSummary(days);
  });

  Future<void> showPage(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) refresh();
  }

  Future<void> signOut() async {
    final exit = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Đăng xuất Admin?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (mounted && exit == true) await widget.onSignOut();
  }

  void detail(_Row data, String label) {
    showPage(
      _History(
        client: widget.session.client,
        days: days,
        title: label,
        user: people ? data['id'] : null,
        feature: people ? null : data['feature'],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.session.user.isAdmin || !widget.session.user.active) {
      return const Scaffold(body: Center(child: Text('Cần quyền quản trị.')));
    }
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(fit: BoxFit.scaleDown, child: Text('Giám sát')),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'Quản trị',
            onSelected: (key) {
              if (key == 'accounts') {
                showPage(
                  TiLyAdmin(
                    session: widget.session,
                    preferences: widget.preferences,
                  ),
                );
              } else if (key == 'activity') {
                showPage(ActivityView(widget.session.client));
              } else if (key == 'logout') {
                signOut();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'accounts',
                child: Text('Quản trị tài khoản'),
              ),
              PopupMenuItem(
                value: 'activity',
                child: Text('Hoạt động và log API'),
              ),
              PopupMenuDivider(),
              PopupMenuItem(value: 'logout', child: Text('Đăng xuất')),
            ],
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: people ? 0 : 1,
        onDestinationSelected: (i) {
          if (i == 2) {
            showPage(ActivityView(widget.session.client, showLogs: true));
            return;
          }
          setState(() {
            people = i == 0;
            query = '';
            _filter.clear();
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            label: 'Người dùng',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            label: 'Tính năng',
          ),
          NavigationDestination(
            icon: Icon(Icons.monitor_heart_outlined),
            label: 'Log API',
          ),
        ],
      ),
      body: AioColumn(
        child: FutureBuilder<_Row>(
          future: report,
          builder: (context, snap) {
            if (snap.hasError) {
              return ListView(
                children: [
                  AioStateView('Chưa tải được thống kê', onRetry: refresh),
                ],
              );
            }
            if (snap.connectionState != ConnectionState.done) {
              return const AioLoading();
            }
            final users = (snap.data!['users'] as List).cast<_Row>();
            final shared = (snap.data!['features'] as List).cast<_Row>();
            final byName = {
              for (final row in shared) row['feature']: {...row},
            };
            final counters = snap.data!['counts'] as Map? ?? const {};
            for (final entry in counters.entries) {
              final row = byName.putIfAbsent(
                entry.key,
                () => {'feature': entry.key, 'visits': 0, 'unique': 0},
              );
              row['combined'] = entry.value as int;
              row['visits'] = (row['visits'] as int) + (entry.value as int);
            }
            final features = byName.values.toList()
              ..sort(
                (a, b) => (b['visits'] as int).compareTo(a['visits'] as int),
              );
            final active = users.where((u) => u['visits'] > 0).length;
            final list = people ? users : features;
            final total = list.fold<int>(
              0,
              (sum, f) => sum + (f['visits'] as int),
            );
            String label(_Row row) => people
                ? row['username']
                : _labels[row['feature']] ?? row['feature'];
            final filtered = list
                .where((e) => label(e).toLowerCase().contains(query))
                .toList();
            final theme = Theme.of(context);
            final max = list.fold<int>(
              1,
              (n, r) => r['visits'] > n ? r['visits'] : n,
            );
            return ListView.builder(
              key: ValueKey((days, people)),
              padding: AioStyle.content,
              itemCount: filtered.isEmpty ? 2 : filtered.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Tổng quan',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          DropdownButton<int>(
                            value: days,
                            items: [
                              for (final d in [1, 7, 30])
                                DropdownMenuItem(
                                  value: d,
                                  child: Text(_period(d)),
                                ),
                            ],
                            onChanged: (value) {
                              if (value != null && value != days) {
                                days = value;
                                refresh();
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AioSummary(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                people ? 'Người có lượt mở' : 'Tính năng đã mở',
                                style: const TextStyle(color: Colors.white),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                people
                                    ? '$active / ${users.length}'
                                    : '${features.length}',
                                style: theme.textTheme.headlineLarge?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '$total lượt mở · ${_period(days)} qua',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        people ? 'Chỉ tính tài khoản đã bật chia sẻ chi tiết.' : 'Tổng gồm lượt đếm theo giờ và lượt chia sẻ chi tiết. Chỉ lượt chi tiết có lịch sử theo người.',
                        style: theme.textTheme.bodySmall,
                      ),
                      AioSection(
                        people
                            ? 'Hoạt động gần nhất'
                            : 'Lượt mở theo tính năng',
                      ),
                      TextField(
                        controller: _filter,
                        decoration: InputDecoration(
                          hintText: people ? 'Tìm tài khoản' : 'Tìm tính năng',
                          prefixIcon: const Icon(Icons.search),
                        ),
                        onChanged: (value) =>
                            setState(() => query = value.toLowerCase().trim()),
                      ),
                      const SizedBox(height: 12),
                    ],
                  );
                }
                if (filtered.isEmpty) {
                  return AioStateView(
                    query.isEmpty
                        ? 'Chưa có lượt mở'
                        : 'Không tìm thấy kết quả',
                  );
                }
                final row = filtered[i - 1], title = label(row);
                final count = row['visits'] as int;
                final counted = row['combined'] as int? ?? 0;
                final hasDetails = count > counted;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: AioStyle.card,
                    onTap: hasDetails ? () => detail(row, title) : null,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              AioIcon(
                                people
                                    ? Icons.person_outline
                                    : Icons.bar_chart_rounded,
                                size: 38,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  title,
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              if (hasDetails) const Icon(Icons.chevron_right),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            people
                                ? '$count lượt · ${row['unique']} tính năng'
                                : counted == 0
                                ? '$count lượt mở'
                                : '$count lượt mở, $counted lượt không gắn tên',
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: count / max,
                            borderRadius: AioStyle.card,
                            minHeight: 6,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            people
                                ? _time(row['at'])
                                : hasDetails
                                ? '${row['unique']} người chia sẻ chi tiết · ${_time(row['at'])}'
                                : 'Không có lịch sử cá nhân',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _History extends StatefulWidget {
  const _History({
    required this.client,
    required this.days,
    required this.title,
    this.user,
    this.feature,
  });
  final TiLyAccountClient client;
  final String title;
  final String? user, feature;
  final int days;
  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  final rows = <_Row>[];
  bool more = true, busy = false, failed = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final result = await widget.client.usageHistory(
        widget.days,
        user: widget.user,
        feature: widget.feature,
        before: rows.isEmpty ? null : rows.last['id'],
      );
      if (mounted) {
        setState(() {
          rows.addAll((result['events'] as List).cast<_Row>());
          more = result['more'] == true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: AioColumn(
      child: ListView.builder(
        padding: AioStyle.content,
        itemCount: rows.length + 2,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Lịch sử · ${_period(widget.days)} qua',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Giờ địa phương. Tỉnh/thành do người dùng cung cấp. Mã quốc gia tùy thuộc vào mạng di động.',
                ),
                const SizedBox(height: 16),
              ],
            );
          }
          if (i > rows.length) {
            if (busy) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (failed) {
              return AioStateView('Chưa tải được lịch sử', onRetry: load);
            }
            if (rows.isEmpty) {
              return const AioStateView('Chưa có lịch sử được chia sẻ');
            }
            if (more) {
              return OutlinedButton(
                onPressed: load,
                child: const Text('Xem thêm'),
              );
            }
            return const SizedBox.shrink();
          }
          final e = rows[i - 1];
          final place = [
            e['region'],
            e['country'],
          ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _time(e['at']),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    widget.user == null
                        ? e['username']
                        : _labels[e['feature']] ?? e['feature'],
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Divider(height: 24),
                  Text(e['device']),
                  Text(place.isEmpty ? 'Chưa rõ khu vực' : place),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
