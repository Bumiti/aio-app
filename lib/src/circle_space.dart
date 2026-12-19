import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import 'aio_ui.dart';
import 'expense.dart';
import 'tily_account.dart';
import 'trip_split.dart';
import 'daily_page.dart';
import 'water_reminders.dart';

class CircleSpace extends StatefulWidget {
  const CircleSpace(
    this.session,
    this.circle, {
    super.key,
    this.inbox = false,
    this.reminders,
  });
  final WaterReminders? reminders;
  final bool inbox;
  final TiLySession session;
  final Map circle;
  @override
  State<CircleSpace> createState() => _CircleSpaceState();
}

class _CircleSpaceState extends State<CircleSpace> {
  String get id => widget.circle['id'];
  String get me => widget.session.user.id;
  bool get couple => widget.circle['kind'] == 'couple';
  TiLyAccountClient get client => widget.session.client;
  Map data = {};
  Map get members => data['members'] ?? {};
  String? tripId;
  bool busy = false, failed = false, outbox = false;
  DateTime week = DateUtils.dateOnly(DateTime.now());
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Timer? _delivery;
  @override
  void dispose() {
    _delivery?.cancel();
    super.dispose();
  }

  void _watchDelivery() {
    _delivery?.cancel();
    final due =
        (data['letters'] as List)
            .where((m) => m['body'] == null)
            .map((m) => DateTime.parse(m['arrival']))
            .toList()
          ..sort();
    if (due.isEmpty) return;
    final wait =
        due.first.difference(DateTime.now()) + const Duration(seconds: 1);
    _delivery = Timer(wait.isNegative ? const Duration(minutes: 1) : wait, () {
      if (mounted && !busy) refresh();
    });
  }

  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> refresh() async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final value = await client.space(id);
      if (mounted) {
        setState(() => data = value);
        _watchDelivery();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          data = {};
          failed = true;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> change(
    String method,
    String path, [
    Map<String, dynamic>? input,
  ]) async {
    if (!mounted || busy) return false;
    setState(() => busy = true);
    try {
      await client.updateSpace(id, method, path, input);
    } catch (_) {
      message('Chưa lưu được. Kiểm tra kết nối và quyền thành viên.');
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted) await refresh();
    return true;
  }

  Future<void> remove(String path) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa mục này?'),
        content: const Text('Thay đổi sẽ áp dụng cho tất cả thành viên.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (yes == true) await change('DELETE', path);
  }

  Future<DateTime?> pick(DateTime day, {bool past = false}) => showDatePicker(
    context: context,
    initialDate: day,
    firstDate: DateTime(1900),
    lastDate: past ? DateTime.now() : DateTime(2100, 12, 31),
  );
  Future<void> event() async {
    var day = couple ? week : DateUtils.dateOnly(DateTime.now());
    var title = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          scrollable: true,
          title: Text(couple ? 'Hẹn nhau' : 'Tạo chuyến đi'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                maxLength: 100,
                autofocus: true,
                onChanged: (v) => update(() => title = v.trim()),
                decoration: InputDecoration(
                  labelText: couple ? 'Việc cùng làm' : 'Tên chuyến đi',
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final d = await pick(day);
                  if (d != null && ctx.mounted) update(() => day = d);
                },
                icon: const Icon(Icons.event_outlined),
                label: Text(dateLabel(day)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: title.isEmpty || busy
                  ? null
                  : () async {
                      final ok = await change(
                        'POST',
                        couple ? 'plans' : 'trips',
                        {'title': title, 'date': dateKey(day)},
                      );
                      if (ok && ctx.mounted) {
                        setState(() => week = day);
                        Navigator.pop(ctx);
                      }
                    },
              child: const Text('Tạo'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> bill(Map trip, [Map? previous]) async {
    final billId = previous?['id'] ?? const Uuid().v4();
    final chosen = <String>{
      ...((previous?['participants'] ?? members.keys.toList()) as List)
          .cast<String>(),
    };
    final people = <String, String>{...members.cast<String, String>()};
    if (previous != null) {
      people[previous['payer']] = previous['paidBy'];
      for (int i = 0; i < previous['participants'].length; i++) {
        people[previous['participants'][i]] = previous['names'][i];
      }
    }
    String payer = previous?['payer'] ?? me,
        title = previous?['title'] ?? '',
        note = previous?['note'] ?? '';
    String amount = previous == null ? '' : asThousands(previous['amount']);
    DateTime day = DateTime.parse(previous?['day'] ?? trip['day']);
    bool submitting = false;
    String? error;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          scrollable: true,
          title: Text(previous == null ? 'Ghi khoản chi' : 'Sửa khoản chi'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                initialValue: title,
                maxLength: 100,
                onChanged: (v) => title = v.trim(),
                decoration: const InputDecoration(labelText: 'Nội dung'),
              ),
              TextFormField(
                initialValue: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (v) => update(() => amount = v),
                decoration: InputDecoration(
                  labelText: 'Số tiền (nghìn ₫)',
                  helperText: vnd(parseThousands(amount) ?? 0),
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final d = await pick(day);
                  if (d != null && ctx.mounted) update(() => day = d);
                },
                icon: const Icon(Icons.event),
                label: Text(dateLabel(day)),
              ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: payer,
                decoration: const InputDecoration(labelText: 'Người trả'),
                items: [
                  for (final p in people.entries)
                    DropdownMenuItem(value: p.key, child: Text(p.value)),
                ],
                onChanged: (v) => update(() => payer = v!),
              ),
              const SizedBox(height: 16),
              const Text('Chia đều cho'),
              Wrap(
                spacing: 6,
                children: [
                  for (final p in people.entries)
                    FilterChip(
                      label: Text(p.value),
                      selected: chosen.contains(p.key),
                      onSelected: (on) => update(() {
                        if (on) {
                          chosen.add(p.key);
                        } else {
                          chosen.remove(p.key);
                        }
                      }),
                    ),
                ],
              ),
              if (chosen.isNotEmpty)
                Text(
                  '≈ ${vnd((parseThousands(amount) ?? 0) ~/ chosen.length)} / người',
                ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: note,
                maxLength: 500,
                maxLines: 2,
                onChanged: (v) => note = v.trim(),
                decoration: const InputDecoration(labelText: 'Ghi chú'),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final value = parseThousands(amount);
                      if (value == null ||
                          title.isEmpty ||
                          chosen.isEmpty ||
                          !members.containsKey(payer) ||
                          !chosen.every(members.containsKey)) {
                        update(
                          () => error = 'Nhập khoản chi, người trả và thành viên đang tham gia.',
                        );
                        return;
                      }
                      update(() => submitting = true);
                      final ok = await change('POST', 'trips/${trip['id']}', {
                        'id': billId,
                        'title': title,
                        'date': dateKey(day),
                        'amount': value,
                        'payer': payer,
                        'participants': chosen.toList(),
                        'note': note,
                      });
                      if (!ctx.mounted) return;
                      if (ok) {
                        Navigator.pop(ctx);
                      } else {
                        update(() {
                          submitting = false;
                          error = 'Chưa lưu được, thử lại nhé.';
                        });
                      }
                    },
              child: Text(submitting ? 'Đang lưu…' : 'Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> export(Map trip, BuildContext anchor) async {
    try {
      final box = anchor.findRenderObject() as RenderBox;
      final bytes = TripSplit(trip).workbook();
      final file = 'Chuyen-di-${trip["day"]}.xlsx';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: file,
              mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          fileNameOverrides: [file],
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      message('Không xuất được Excel. Hãy thử lại.');
    }
  }

  List<Widget> trips() {
    final all = data['trips'] as List;
    final trip = all.where((t) => t['id'] == tripId).firstOrNull;
    if (trip == null) {
      return [
        const AioSection('Chuyến đi của nhóm'),
        const Text(
          'Các thành viên trong nhóm cùng xem sổ chuyến đi. Khoản chi ở đây được tính riêng với sổ cá nhân.',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: event,
          icon: const Icon(Icons.add),
          label: const Text('Tạo chuyến đi'),
        ),
        const SizedBox(height: 12),
        for (final t in all)
          Card(
            child: ListTile(
              leading: const AioIcon(Icons.luggage_outlined),
              title: Text(t['title']),
              subtitle: Text(
                '${dateLabel(DateTime.parse(t["day"]))} · ${t["items"].length} khoản',
              ),
              onTap: () => setState(() => tripId = t['id']),
              trailing: t['creator'] == me && t['items'].isEmpty
                  ? IconButton(
                      onPressed: () => remove('trips/${t["id"]}'),
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Xóa chuyến trống',
                    )
                  : const Icon(Icons.chevron_right),
            ),
          ),
      ];
    }
    final split = TripSplit(trip);
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => tripId = null),
          icon: const Icon(Icons.chevron_left),
          label: const Text('Các chuyến đi'),
        ),
      ),
      AioSummary(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(trip['title']),
              AioTotal(vnd(split.total)),
              Text(
                '${trip["items"].length} khoản · ${split.names.length} người',
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: () => bill(trip),
        icon: const Icon(Icons.add),
        label: const Text('Ghi khoản chi'),
      ),
      Builder(
        builder: (anchor) => OutlinedButton.icon(
          onPressed: split.total == 0 ? null : () => export(trip, anchor),
          icon: const Icon(Icons.file_download_outlined),
          label: const Text('Xuất Excel'),
        ),
      ),
      const AioSection('Cần chuyển'),
      if (split.payments.isEmpty) const Text('Không có số dư cần chuyển.'),
      for (final (from, to, amount) in split.payments)
        Card(
          child: ListTile(
            title: Text('$from chuyển cho $to'),
            subtitle: Text(vnd(amount)),
          ),
        ),
      if (split.total > 0)
        ExpansionTile(
          title: const Text('Chi tiết từng người'),
          children: [
            for (final entry in split.names.entries)
              ListTile(
                title: Text(entry.value),
                subtitle: Text(
                  'Đã trả ${vnd(split.paid[entry.key] ?? 0)}\nPhần chia ${vnd(split.owed[entry.key] ?? 0)}',
                ),
              ),
            const Text('Số đồng dư được cộng lần lượt theo thứ tự chọn.'),
          ],
        ),
      const AioSection('Nhật ký chuyến đi'),
      for (final b in trip['items'])
        Card(
          child: ListTile(
            title: Text('${b["title"]} · ${vnd(b["amount"])}'),
            subtitle: Text(
              '${dateLabel(DateTime.parse(b["day"]))} · ${b["paidBy"]} đã trả\nChia cho ${b["names"].join(", ")}${b["note"] == "" ? "" : "\n${b["note"]}"}',
            ),
            trailing: b['creator'] == me
                ? PopupMenuButton<String>(
                    onSelected: (v) => v == 'edit'
                        ? bill(trip, b)
                        : remove('bills/${b["id"]}'),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Sửa')),
                      PopupMenuItem(value: 'remove', child: Text('Xóa')),
                    ],
                  )
                : null,
          ),
        ),
    ];
  }

  List<Widget> together() {
    final start = data['anniversary'] == null
        ? null
        : DateTime.parse(data['anniversary']);
    final now = DateTime.now();
    final days = start == null
        ? 0
        : DateTime.utc(
            now.year,
            now.month,
            now.day,
          ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    final monday = DateTime(week.year, week.month, week.day - week.weekday + 1);
    final end = DateTime(monday.year, monday.month, monday.day + 6);
    final plans = (data['plans'] as List)
        .where(
          (p) =>
              p['day'].compareTo(dateKey(monday)) >= 0 &&
              p['day'].compareTo(dateKey(end)) <= 0,
        )
        .toList();
    final done = plans.where((p) => p['done'] == true).length;
    return [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xff422036), Color(0xff963d5b)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontFamily: 'Be Vietnam Pro',
          ),
          child: Column(
            children: [
              Wrap(
                spacing: 10,
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final p in members.values) ...[
                    if (p != members.values.first)
                      const Icon(
                        Icons.favorite_rounded,
                        color: Color(0xffffadbe),
                      ),
                    Text(p),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Text(
                start == null ? 'Ngày của đôi mình' : '$days ngày bên nhau',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 24,
                ),
              ),
              TextButton(
                onPressed: () async {
                  final date = await pick(start ?? now, past: true);
                  if (date != null) {
                    await change('PUT', 'anniversary', {'date': dateKey(date)});
                  }
                },
                child: Text(
                  start == null
                      ? 'Chọn ngày bắt đầu'
                      : 'Từ ${dateLabel(start)} · Sửa',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
      const AioSection('Mỗi ngày bên nhau'),
      Card(
        child: Column(
          children: [
            for (final kind in DailyKind.values)
              ListTile(
                leading: AioIcon(kind.icon),
                title: Text(kind.title),
                subtitle: Text(kind.hint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DailyPage(
                        widget.session,
                        kind,
                        circle: widget.circle,
                        reminders: widget.reminders,
                      ),
                    ),
                  );
                  if (mounted) await refresh();
                },
              ),
          ],
        ),
      ),
      const AioSection('Kế hoạch của hai đứa'),
      Row(
        children: [
          IconButton(
            tooltip: 'Tuần trước',
            onPressed: () => setState(
              () => week = DateTime(week.year, week.month, week.day - 7),
            ),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: TextButton(
              onPressed: () => setState(() => week = DateTime.now()),
              child: Text(
                '${monday.day}/${monday.month} – ${end.day}/${end.month}/${end.year}',
              ),
            ),
          ),
          IconButton(
            tooltip: 'Tuần sau',
            onPressed: () => setState(
              () => week = DateTime(week.year, week.month, week.day + 7),
            ),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      if (plans.isNotEmpty) ...[
        Text('Đã làm $done/${plans.length}'),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: done / plans.length),
      ],
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: event,
        icon: const Icon(Icons.add),
        label: const Text('Thêm lịch hẹn'),
      ),
      for (final p in plans)
        Card(
          child: CheckboxListTile(
            value: p['done'],
            onChanged: (v) => change('PUT', 'plans/${p["id"]}?done=$v'),
            title: Text(p['title']),
            subtitle: Text(dateLabel(DateTime.parse(p['day']))),
            secondary: p['creator'] == me
                ? IconButton(
                    tooltip: 'Xóa lịch hẹn',
                    onPressed: () => remove('plans/${p["id"]}'),
                    icon: const Icon(Icons.delete_outline),
                  )
                : null,
          ),
        ),
    ];
  }

  Future<void> compose([String? to]) async {
    final others = members.keys.where((k) => k != me).toList();
    if (others.isEmpty) {
      message('Chờ người kia chấp nhận lời mời nhé.');
      return;
    }
    String recipient = others.contains(to) ? to! : others.first;
    String body = '';
    int minutes = 60;
    bool sending = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          scrollable: true,
          title: const Text('Viết thư'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: recipient,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Người nhận'),
                items: [
                  for (final k in others)
                    DropdownMenuItem(value: k, child: Text(members[k])),
                ],
                onChanged: (v) => recipient = v!,
              ),
              const SizedBox(height: 12),
              TextField(
                maxLength: 4000,
                minLines: 5,
                maxLines: 10,
                onChanged: (v) => update(() => body = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'Hôm nay mình muốn kể…',
                ),
              ),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: minutes,
                decoration: const InputDecoration(labelText: 'Giao sau'),
                items: [
                  for (final v in {
                    1: '1 phút',
                    60: '1 giờ',
                    1440: '1 ngày',
                    10080: '1 tuần',
                  }.entries)
                    DropdownMenuItem(value: v.key, child: Text(v.value)),
                ],
                onChanged: (v) => minutes = v!,
              ),
              const SizedBox(height: 12),
              const Text(
                'Chỉ bạn và người nhận xem được thư. Thư bị xóa nếu một trong hai rời liên kết.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: body.isEmpty || sending
                  ? null
                  : () async {
                      update(() => sending = true);
                      final ok = await change('POST', 'letters', {
                        'recipient': recipient,
                        'body': body,
                        'minutes': minutes,
                      });
                      if (!ctx.mounted) return;
                      if (ok) {
                        Navigator.pop(ctx);
                        message(
                          'Thư đang trên đường đến ${members[recipient]}.',
                        );
                      } else {
                        update(() => sending = false);
                      }
                    },
              child: const Text('Gửi thư'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> readLetter(Map item) async {
    final mine = item['sender'] == me;
    if (!mine && item['opened'] == null) {
      await change('PUT', 'letters/${item["id"]}');
    }
    if (!mounted) return;
    final reply = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
          mine
              ? 'Gửi ${members[item["recipient"]]}'
              : 'Thư từ ${members[item["sender"]]}',
        ),
        content: SelectableText(item['body']),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
          if (!mine)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Hồi âm'),
            ),
        ],
      ),
    );
    if (reply == true && mounted) compose(item['sender']);
  }

  List<Widget> letters() {
    final list = (data['letters'] as List).where(
      (m) => (m['sender'] == me) == outbox,
    );
    return [
      const AioSection('Thư tay'),
      FilledButton.icon(
        onPressed: compose,
        icon: const Icon(Icons.edit_note),
        label: const Text('Viết thư'),
      ),
      const SizedBox(height: 12),
      SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: false, label: Text('Thư đến')),
          ButtonSegment(value: true, label: Text('Đã gửi')),
        ],
        selected: {outbox},
        onSelectionChanged: (v) => setState(() => outbox = v.first),
      ),
      const SizedBox(height: 12),
      if (list.isEmpty)
        const AioStateView('Hộp thư trống', icon: Icons.mail_outline),
      for (final item in list)
        Builder(
          builder: (context) {
            final arrival = DateTime.parse(item['arrival']).toLocal();
            final waiting =
                item['body'] == null ||
                outbox && arrival.isAfter(DateTime.now());
            return Card(
              child: ListTile(
                leading: AioIcon(
                  waiting
                      ? Icons.schedule_send_outlined
                      : item['opened'] == null
                      ? Icons.mail_outline
                      : Icons.drafts_outlined,
                ),
                title: Text(
                  outbox
                      ? 'Đến ${members[item["recipient"]] ?? "thành viên"}'
                      : 'Từ ${members[item["sender"]] ?? "thành viên"}',
                ),
                subtitle: Text(
                  '${waiting
                      ? "Đang đi"
                      : item["opened"] == null
                      ? "Đã đến"
                      : "Đã đọc"} · ${dateLabel(arrival)} ${twoDigits(arrival.hour)}:${twoDigits(arrival.minute)}',
                ),
                onTap: item['body'] == null
                    ? () => refresh()
                    : () => readLetter(item),
              ),
            );
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    initialIndex: widget.inbox ? 1 : 0,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.circle['name']),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: busy ? null : refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: TabBar(
          tabs: [
            Tab(text: couple ? 'Đôi mình' : 'Chuyến đi'),
            const Tab(text: 'Thư tay'),
          ],
        ),
      ),
      body: AioColumn(
        child: failed
            ? AioStateView('Không mở được liên kết', onRetry: refresh)
            : data.isEmpty
            ? const AioLoading()
            : AbsorbPointer(
                absorbing: busy,
                child: Column(
                  children: [
                    if (busy) const LinearProgressIndicator(),
                    Expanded(
                      child: TabBarView(
                        children: [
                          for (final children in [
                            couple ? together() : trips(),
                            letters(),
                          ])
                            RefreshIndicator(
                              onRefresh: refresh,
                              child: ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(16),
                                children: children,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    ),
  );
}
