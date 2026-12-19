import 'package:material_ui/material_ui.dart';

import 'aio_ui.dart';
import 'expense.dart';
import 'friend_qr.dart';
import 'circle_space.dart';
import 'tily_account.dart';
import 'water_reminders.dart';

class Connections extends StatefulWidget {
  const Connections(
    this.session, {
    super.key,
    this.inviting = false,
    this.recipient,
    this.reminders,
  });
  final bool inviting;
  final WaterReminders? reminders;
  final String? recipient;
  final TiLySession session;
  @override
  State<Connections> createState() => _ConnectionsState();
}

class _ConnectionsState extends State<Connections> {
  TiLyAccountClient get client => widget.session.client;
  late Future<List<dynamic>> data = client.circles();
  bool saving = false;
  @override
  void initState() {
    super.initState();
    if (widget.inviting) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) invite();
      });
    }
  }

  Future<void> qr() async {
    final user = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => FriendQr(widget.session.user.username)),
    );
    if (user != null && mounted) await invite(null, user);
  }

  void refresh() => setState(() {
    data = client.circles();
  });
  Future<void> change(Future<void> Function() task) async {
    if (saving || !mounted) return;
    setState(() => saving = true);
    try {
      await task();
      if (mounted) refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is TiLyAccountError && e.status == 409
                  ? 'Kiểm tra tên tài khoản. Chỉ mời thành viên khác chưa có trong nhóm.'
                  : 'Chưa cập nhật được liên kết. Thử lại sau.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> invite([String? id, String? person]) async {
    String name = '',
        username = person ?? (id == null ? widget.recipient : null) ?? '',
        kind = 'couple';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: Text(id == null ? 'Tạo liên kết' : 'Mời thành viên'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (id == null) ...[
                Wrap(
                  spacing: 8,
                  children: [
                    for (final option in {
                      'couple': 'Người yêu',
                      'group': 'Nhóm bạn',
                    }.entries)
                      ChoiceChip(
                        label: Text(option.value),
                        showCheckmark: false,
                        selected: kind == option.key,
                        onSelected: (_) => update(() => kind = option.key),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  maxLength: 50,
                  onChanged: (v) => update(() => name = v.trim()),
                  decoration: const InputDecoration(labelText: 'Tên liên kết'),
                ),
              ],
              TextFormField(
                initialValue: username,
                maxLength: 32,
                onChanged: (v) => update(() => username = v.trim()),
                decoration: const InputDecoration(
                  labelText: 'Tên đăng nhập người nhận',
                ),
              ),
              const Text(
                'Hai bên tự chọn dữ liệu muốn chia sẻ sau khi kết nối.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: username.length < 3 || id == null && name.isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Gửi lời mời'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await change(
        () => client.invite({
          'name': name,
          'username': username,
          'kind': kind,
        }, id),
      );
    }
  }

  Future<void> remove(
    String id,
    String action, {
    String? member,
    required bool group,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('$action?'),
        content: Text(
          group
              ? 'Quyền xem dữ liệu qua liên kết này sẽ kết thúc. Sổ riêng vẫn được giữ lại. Thư của thành viên rời liên kết sẽ bị xóa. Giải tán sẽ xóa cả kế hoạch và chuyến đi.'
              : 'Cả hai sẽ mất ghi chú chung, việc cần làm, lịch hẹn và thư trong liên kết này. Chia sẻ nước sẽ dừng. Sổ riêng và nhật ký uống nước của mỗi người vẫn được giữ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok == true) await change(() => client.leave(id, member));
  }

  Widget circle(Map c) {
    final String id = c['id'];
    final bool group = c['kind'] == 'group',
        owner = c['owner'],
        accepted = c['accepted'],
        expenses = c['expenses'],
        notes = c['notes'],
        all = c['all'];
    Widget flag(String label, bool value, ValueChanged<bool> onChanged) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          value: value,
          onChanged: onChanged,
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              group
                  ? 'Nhóm bạn · ${c["creator"]}'
                  : 'Người yêu · ${c["creator"]}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Text(c['name'], style: Theme.of(context).textTheme.titleLarge),
            if (!accepted) ...[
              const Text('Bạn được mời tham gia. Chia sẻ mặc định tắt.'),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: () => change(() => client.share(id)),
                    child: const Text('Chấp nhận'),
                  ),
                  TextButton(
                    onPressed: () => change(() => client.leave(id)),
                    child: const Text('Từ chối'),
                  ),
                ],
              ),
            ] else ...[
              if ((c['unread'] ?? 0) > 0)
                TextButton.icon(
                  onPressed: () async {
                    await Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CircleSpace(
                          widget.session,
                          c,
                          inbox: true,
                          reminders: widget.reminders,
                        ),
                      ),
                    );
                    if (mounted) refresh();
                  },
                  icon: const Icon(Icons.mark_email_unread_outlined),
                  label: Text('${c["unread"]} thư chưa đọc'),
                ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () async {
                  await Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CircleSpace(
                        widget.session,
                        c,
                        reminders: widget.reminders,
                      ),
                    ),
                  );
                  if (mounted) refresh();
                },
                icon: Icon(
                  group ? Icons.luggage_outlined : Icons.favorite_outline,
                ),
                label: Text(group ? 'Chuyến đi và thư' : 'Hẹn hò và thư'),
              ),
              for (final m in c['members'])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m['name']),
                  subtitle: Text(
                    !m['accepted']
                        ? 'Đang chờ'
                        : m['sharing']
                        ? 'Đang chia sẻ'
                        : 'Riêng tư',
                  ),
                  trailing: owner && m['id'] != widget.session.user.id
                      ? IconButton(
                          tooltip: 'Xóa thành viên',
                          onPressed: () => remove(
                            id,
                            'Xóa ${m["name"]}',
                            member: m['id'],
                            group: group,
                          ),
                          icon: const Icon(Icons.person_remove_outlined),
                        )
                      : null,
                ),
              if (group && owner)
                TextButton.icon(
                  onPressed: () => invite(id),
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Mời thêm bạn'),
                ),
              const Divider(),
              flag(
                'Chia sẻ chi tiêu của tôi',
                expenses,
                (v) => change(() => client.share(id, expenses: v)),
              ),
              if (expenses) ...[
                Text(
                  all
                      ? 'Mọi thành viên được xem toàn bộ lịch sử và khoản mới của bạn.'
                      : 'Chỉ hiện khoản được đánh dấu “Chi chung” cho mọi thành viên trong liên kết.',
                ),
                flag(
                  'Chia sẻ cả khoản riêng',
                  all,
                  (v) => change(
                    () =>
                        client.share(id, expenses: true, notes: notes, all: v),
                  ),
                ),
                flag(
                  'Kèm ghi chú',
                  notes,
                  (v) => change(
                    () => client.share(id, expenses: true, notes: v, all: all),
                  ),
                ),
              ],
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _SharedLedger(client, id, c['name']),
                      ),
                    ),
                    child: const Text('Xem chi tiêu'),
                  ),
                  TextButton(
                    onPressed: () => remove(
                      id,
                      owner ? 'Giải tán liên kết' : 'Rời liên kết',
                      group: group,
                    ),
                    child: Text(owner ? 'Giải tán' : 'Rời liên kết'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Liên kết'),
      actions: [
        IconButton(
          tooltip: 'Mã QR của tôi',
          onPressed: qr,
          icon: const Icon(Icons.qr_code_rounded),
        ),
        IconButton(
          onPressed: refresh,
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: AioColumn(
      child: AbsorbPointer(
        absorbing: saving,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton.icon(
              onPressed: invite,
              icon: const Icon(Icons.add),
              label: const Text('Tạo liên kết'),
            ),
            const SizedBox(height: 12),
            if (saving) const LinearProgressIndicator(),
            FutureBuilder(
              future: data,
              builder: (context, s) {
                if (s.hasError) {
                  return AioStateView(
                    'Chưa tải được liên kết',
                    onRetry: refresh,
                  );
                }
                if (!s.hasData) return const AioLoading();
                if (s.data!.isEmpty) {
                  return const AioStateView(
                    'Chưa có liên kết',
                    icon: Icons.group_outlined,
                    detail: 'Mời người yêu hoặc nhóm bạn xem các khoản chi bạn chọn.',
                  );
                }
                return Column(children: [for (final c in s.data!) circle(c)]);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _SharedLedger extends StatefulWidget {
  const _SharedLedger(this.client, this.id, this.name);
  final TiLyAccountClient client;
  final String id, name;
  @override
  State<_SharedLedger> createState() => _SharedLedgerState();
}

class _SharedLedgerState extends State<_SharedLedger> {
  DateTime month = DateTime.now();
  late Future<List<dynamic>> rows = widget.client.sharedExpenses(
    widget.id,
    month,
  );
  void move(int n) => setState(() {
    month = DateTime(month.year, month.month + n);
    rows = widget.client.sharedExpenses(widget.id, month);
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.name),
      actions: [
        IconButton(
          onPressed: () => move(0),
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: AioColumn(
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => move(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(child: Center(child: Text(monthLabel(month)))),
              IconButton(
                onPressed: () => move(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Expanded(
            child: FutureBuilder(
              future: rows,
              builder: (context, s) {
                if (s.hasError) {
                  return AioStateView(
                    'Chưa tải được chi tiêu',
                    onRetry: () => move(0),
                  );
                }
                if (s.connectionState != ConnectionState.done) {
                  return const AioLoading();
                }
                final data = s.data!;
                if (data.isEmpty) {
                  return const AioStateView('Chưa có khoản được chia sẻ');
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: data.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return AioSummary(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: AioTotal(
                            vnd(
                              data.fold<int>(
                                0,
                                (sum, e) => sum + (e['amount'] as int),
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                    final e = data[i - 1];
                    return ListTile(
                      title: Text(e['title']),
                      subtitle: Text(
                        '${e["username"]} · ${dateLabel(DateTime.parse(e["date"]))}\n${vnd(e["amount"])}${e["note"] == "" ? "" : "\n${e["note"]}"}',
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
