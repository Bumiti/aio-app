import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import 'aio_ui.dart';
import 'expense.dart';
import 'local_alarms.dart';
import 'search_text.dart';
import 'tily_account.dart';
import 'water_reminders.dart';

enum DailyKind {
  water('Uống nước', Icons.water_drop_outlined, 'Chia sẻ tiến độ và nhắc nhau'),
  notes('Ghi chú', Icons.sticky_note_2_outlined, 'Sổ chung của hai người'),
  tasks('Việc cần làm', Icons.task_alt_rounded, 'Cùng đánh dấu việc đã xong');

  const DailyKind(this.title, this.icon, this.hint);
  final String title, hint;
  final IconData icon;
}

class DailyPage extends StatelessWidget {
  const DailyPage(
    this.session,
    this.kind, {
    super.key,
    this.circle,
    this.reminders,
  });
  final TiLySession session;
  final DailyKind kind;
  final Map? circle;
  final WaterReminders? reminders;
  @override
  Widget build(BuildContext context) => _DailyScreen(
    this,
    key: ValueKey((session.user.id, session.client.url, circle?['id'], kind)),
  );
}

class _DailyScreen extends StatefulWidget {
  const _DailyScreen(this.page, {required super.key});
  final DailyPage page;
  TiLySession get session => page.session;
  DailyKind get kind => page.kind;
  Map? get circle => page.circle;
  WaterReminders? get reminders => page.reminders;
  @override
  State<_DailyScreen> createState() => _DailyPageState();
}

class _DailyPageState extends State<_DailyScreen> with WidgetsBindingObserver {
  String? get pair => widget.circle?['id'];
  bool get water => widget.kind == DailyKind.water;
  bool get tasks => widget.kind == DailyKind.tasks;
  TiLyAccountClient get client => widget.session.client;
  Map? data;
  String? error;
  bool busy = false;
  final search = TextEditingController();
  String get query => searchText(search.text);
  DateTime selected = DateUtils.dateOnly(DateTime.now());
  Timer? rollover;
  int get total =>
      (data!['glasses'] as List).fold<int>(0, (s, g) => s + (g['ml'] as int));
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    rollover?.cancel();
    search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) load();
  }

  void toast(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await client.daily(
        water ? 'water' : 'cards',
        circle: pair,
      );
      if (!mounted) return;
      data = result;
      if (water) {
        rollover?.cancel();
        final next = DateTime.parse('${result['today']}T00:00:00+07:00')
            .add(const Duration(days: 1, seconds: 1));
        final delay = next.difference(DateTime.now());
        if (delay > Duration.zero) rollover = Timer(delay, load);
        try {
          await widget.reminders?.sync(total >= result['goal']);
        } catch (_) {
          toast('Chưa cập nhật được lịch nhắc trên máy.');
        }
      }
    } catch (e) {
      if (!mounted) return;
      if (water ||
          pair != null ||
          (e is TiLyAccountError && [401, 403, 404].contains(e.status))) {
        data = null;
      }
      error = e is TiLyAccountError && e.status == 404 && pair != null
          ? 'Cả hai cần xác nhận liên kết để dùng chung.'
          : 'Chưa tải được dữ liệu. Hãy thử lại.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> write(
    String path, {
    Map<String, dynamic>? body,
    bool remove = false,
  }) async {
    if (busy || !mounted) return false;
    setState(() => busy = true);
    try {
      await client.daily(
        path,
        method: remove ? 'DELETE' : 'PUT',
        circle: pair,
        body: body,
      );
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        if (e is TiLyAccountError && [403, 404, 409].contains(e.status)) {
          toast('Dữ liệu hoặc quyền truy cập đã thay đổi. Hãy kiểm tra lại.');
          await load();
        } else {
          toast('Chưa xác nhận được thay đổi. Đang tải lại để kiểm tra.');
          await load();
        }
      }
      return false;
    }
    if (mounted) {
      setState(() => busy = false);
      await load();
    }
    return true;
  }

  Future<bool> confirm(String title, String label) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(title),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(label),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> edit([Map? card]) async {
    final id = card?['id'] ?? const Uuid().v4();
    final original = card?['text'] ?? '';
    var text = original as String;
    var day = card?['day'] == null ? selected : DateTime.parse(card!['day']);
    final oldDay = day;
    var saving = false;
    String? failure;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final changed = text.trim() != original || day != oldDay;
          Future<void> cancel() async {
            if (!changed ||
                await confirm('Bỏ nội dung chưa lưu?', 'Bỏ thay đổi')) {
              if (ctx.mounted) Navigator.pop(ctx);
            }
          }

          return PopScope(
            canPop: !saving && !changed,
            onPopInvokedWithResult: (popped, _) {
              if (!popped && !saving) cancel();
            },
            child: AlertDialog(
              scrollable: true,
              title: Text(tasks ? 'Việc cần làm' : 'Ghi chú'),
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pair == null
                        ? 'Chỉ mình tôi'
                        : 'Cùng ${widget.circle!['name']} · Cả hai đều thấy',
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    initialValue: original,
                    autofocus: true,
                    enabled: !saving,
                    minLines: tasks ? 1 : 3,
                    maxLines: 6,
                    maxLength: 3000,
                    decoration: InputDecoration(
                      labelText: tasks ? 'Tên công việc' : 'Nội dung',
                      errorText: failure,
                      errorMaxLines: 4,
                    ),
                    onChanged: (s) => update(() {
                      text = s;
                      failure = null;
                    }),
                  ),
                  if (tasks)
                    TextButton.icon(
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(dateLabel(day)),
                      onPressed: saving
                          ? null
                          : () async {
                              final value = await showDatePicker(
                                context: ctx,
                                initialDate: day,
                                firstDate: DateTime(1900),
                                lastDate: DateTime(2100, 12, 31),
                              );
                              if (value != null && ctx.mounted) {
                                update(() => day = value);
                              }
                            },
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : cancel,
                  child: const Text('Hủy'),
                ),
                FilledButton(
                  onPressed: saving || text.trim().isEmpty || !changed
                      ? null
                      : () async {
                          update(() => saving = true);
                          final ok = await write(
                            'cards/$id',
                            body: {
                              'text': text.trim(),
                              'day': tasks ? dateKey(day) : null,
                              'revision': card?['revision'] ?? 0,
                            },
                          );
                          if (!ctx.mounted) return;
                          if (ok) {
                            Navigator.pop(ctx, true);
                          } else {
                            update(() {
                              saving = false;
                              failure = 'Chưa lưu. Giữ nội dung để thử lại hoặc sao chép.';
                            });
                          }
                        },
                  child: Text(saving ? 'Đang lưu…' : 'Lưu'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (mounted && saved == true) {
      setState(() {
        selected = day;
        search.clear();
      });
    }
  }

  List<Widget> cards() {
    final rows = (data!['cards'] as List)
        .cast<Map>()
        .where(
          (c) => tasks
              ? c['day'] == dateKey(selected)
              : c['day'] == null && searchText(c['text']).contains(query),
        )
        .toList();
    final done = rows.where((c) => c['done'] == true).length;
    return [
      if (tasks) ...[
        Row(
          children: [
            IconButton(
              tooltip: 'Ngày trước',
              onPressed: selected == DateTime(1900)
                  ? null
                  : () => setState(
                      () =>
                          selected = selected.subtract(const Duration(days: 1)),
                    ),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: TextButton(
                onPressed: () async {
                  final value = await showDatePicker(
                    context: context,
                    initialDate: selected,
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2100, 12, 31),
                  );
                  if (mounted && value != null) {
                    setState(() => selected = value);
                  }
                },
                child: Text(dateLabel(selected)),
              ),
            ),
            IconButton(
              tooltip: 'Ngày sau',
              onPressed: selected == DateTime(2100, 12, 31)
                  ? null
                  : () => setState(
                      () => selected = selected.add(const Duration(days: 1)),
                    ),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Text(
          'Đã xong $done/${rows.length}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: rows.isEmpty ? 0 : done / rows.length,
          borderRadius: BorderRadius.circular(8),
          minHeight: 8,
        ),
      ] else
        TextFormField(
          controller: search,
          decoration: const InputDecoration(
            hintText: 'Tìm ghi chú',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (value) => setState(() {}),
        ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: () => edit(),
        icon: const Icon(Icons.add),
        label: Text(tasks ? 'Thêm việc' : 'Thêm ghi chú'),
      ),
      const SizedBox(height: 16),
      if (rows.isEmpty)
        AioStateView(
          tasks
              ? 'Chưa có việc trong ngày'
              : query.isEmpty
              ? 'Chưa có ghi chú'
              : 'Không tìm thấy ghi chú',
          icon: widget.kind.icon,
        ),
      for (final card in rows)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (tasks)
                      Checkbox(
                        value: card['done'],
                        onChanged: (done) => write(
                          'cards/${card["id"]}/done',
                          body: {'done': done, 'revision': card['revision']},
                        ),
                      ),
                    Expanded(
                      child: Text(
                        '${card['mine'] ? 'Bạn' : card['author']} · ${dateLabel(DateTime.parse(card['changed']).toLocal())}',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    if (card['mine'])
                      PopupMenuButton<String>(
                        tooltip: 'Tùy chọn',
                        onSelected: (option) async {
                          if (option == 'edit') {
                            await edit(card);
                            return;
                          }
                          if (await confirm(
                            tasks ? 'Xóa việc này?' : 'Xóa ghi chú này?',
                            'Xóa',
                          )) {
                            await write(
                              'cards/${card['id']}?revision=${card['revision']}',
                              remove: true,
                            );
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Sửa')),
                          PopupMenuItem(value: 'delete', child: Text('Xóa')),
                        ],
                      ),
                  ],
                ),
                SelectableText(
                  card['text'],
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    decoration: card['done']
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Future<void> amount({bool goal = false}) async {
    final min = goal ? 100 : 1, max = goal ? 10000 : 2000;
    String raw = goal ? '${data!['goal']}' : '';
    final ml = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final val = int.tryParse(raw);
          return AlertDialog(
            scrollable: true,
            title: Text(goal ? 'Mục tiêu mỗi ngày' : 'Thêm lượng nước'),
            content: TextFormField(
              initialValue: raw,
              autofocus: true,
              keyboardType: TextInputType.number,
              onChanged: (v) => update(() => raw = v),
              decoration: InputDecoration(
                suffixText: 'ml',
                helperText: '$min – $max ml',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: val == null || val < min || val > max
                    ? null
                    : () => Navigator.pop(ctx, val),
                child: const Text('Lưu'),
              ),
            ],
          );
        },
      ),
    );
    if (ml != null) await drink(ml, goal: goal);
  }

  Future<void> drink(int ml, {bool goal = false}) async {
    if (await write(
      goal ? 'water/goal' : 'water/${const Uuid().v4()}',
      body: {'ml': ml},
    )) {
      toast(goal ? 'Đã đổi mục tiêu' : 'Đã ghi $ml ml');
    }
  }

  Future<void> configure() async {
    final reminders = widget.reminders!;
    final schedule = reminders.schedule;
    var enabled = schedule.enabled,
        start = schedule.start,
        end = schedule.end,
        step = schedule.interval;
    final next = await showDialog<WaterSchedule>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final plan = WaterSchedule(
            enabled: enabled,
            start: start,
            end: end,
            interval: step,
          );
          Widget field(
            String title,
            int value,
            List<int> values,
            ValueChanged<int> onChanged,
          ) => Padding(
            padding: const EdgeInsets.only(top: 12),
            child: DropdownButtonFormField<int>(
              initialValue: value,
              isExpanded: true,
              decoration: InputDecoration(labelText: title),
              items: [
                for (final v in values)
                  DropdownMenuItem(
                    value: v,
                    child: Text(
                      values.length == 24 ? '${twoDigits(v)}:00' : '$v giờ',
                    ),
                  ),
              ],
              onChanged: (v) => update(() => onChanged(v!)),
            ),
          );
          final hours = List.generate(24, (i) => i);
          return AlertDialog(
            scrollable: true,
            title: const Text('Nhắc uống nước'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Nhắc hằng ngày'),
                  value: enabled,
                  onChanged: (v) => update(() => enabled = v),
                ),
                Text(
                  LocalAlarms.native
                      ? 'Theo giờ thiết bị. Hệ thống có thể nhắc trễ.'
                      : 'Giữ trang đang mở để nhận lời nhắc.',
                ),
                if (enabled) ...[
                  field('Bắt đầu', start, hours, (v) => start = v),
                  field('Kết thúc', end, hours, (v) => end = v),
                  field('Nhắc mỗi', step, [1, 2, 3, 4], (v) => step = v),
                  const SizedBox(height: 12),
                  Text(
                    plan.valid
                        ? '${plan.hours.length} lần mỗi ngày. Tạm dừng khi đạt mục tiêu.'
                        : 'Giờ kết thúc phải sau giờ bắt đầu.',
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: enabled && !plan.valid
                    ? null
                    : () => Navigator.pop(
                        ctx,
                        enabled ? plan : const WaterSchedule(),
                      ),
                child: const Text('Lưu'),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || next == null || data == null || busy) return;
    setState(() => busy = true);
    try {
      await reminders.save(next, total >= data!['goal']);
      toast(next.enabled ? 'Đã bật nhắc uống nước' : 'Đã tắt nhắc uống nước');
    } on FormatException catch (e) {
      toast(e.message);
    } catch (_) {
      toast('Chưa đặt được lịch. Kiểm tra quyền thông báo.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> nudge(Map partner) async {
    if (!await confirm(
          'Gửi thư nhắc ${partner["name"]} uống nước sau 1 phút?',
          'Gửi thư',
        ) ||
        !mounted ||
        busy) {
      return;
    }
    setState(() => busy = true);
    try {
      await client.updateSpace(pair!, 'POST', 'letters', {
        'body': 'Nghỉ một chút và uống nước nhé! 💧',
        'minutes': 1,
        'recipient': partner['id'],
      });
      toast('Thư sẽ đến sau 1 phút.');
    } catch (_) {
      toast('Chưa gửi được thư. Hãy kiểm tra lại liên kết.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget meter(String title, int ml, int goal) {
    final theme = Theme.of(context);
    final ratio = (ml / goal).clamp(0.0, 1.0);
    final colors = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.water_drop_rounded, color: colors.onPrimaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                '$ml ml',
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '/ $goal ml',
                style: TextStyle(color: colors.onPrimaryContainer),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            minHeight: 10,
            borderRadius: BorderRadius.circular(8),
            value: ratio,
            backgroundColor: colors.surface,
            color: colors.primary,
          ),
          const SizedBox(height: 8),
          Text(
            ml >= goal ? 'Đã đạt mục tiêu' : 'Còn ${goal - ml} ml',
            style: TextStyle(color: colors.onPrimaryContainer),
          ),
        ],
      ),
    );
  }

  List<Widget> hydration() {
    final state = data!;
    final Map? partner = state['partner'];
    final plan = widget.reminders?.schedule;
    final List glasses = state['glasses'];
    final List days = state['history'];
    final today = DateTime.parse(state['today']);
    return [
      meter('Hôm nay của bạn', total, state['goal']),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final columns = box.maxWidth >= 344 * scale ? 4 : 2;
          final width = (box.maxWidth - 8 * (columns - 1)) / columns;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ml in [150, 250, 500])
                SizedBox(
                  width: width,
                  child: FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    onPressed: () => drink(ml),
                    child: Text('+ $ml ml'),
                  ),
                ),
              SizedBox(
                width: width,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  onPressed: () => amount(),
                  child: const Text('Khác'),
                ),
              ),
            ],
          );
        },
      ),
      const SizedBox(height: 12),
      Card(
        child: Column(
          children: [
            if (plan != null)
              ListTile(
                leading: const AioIcon(Icons.notifications_outlined),
                title: const Text('Nhắc uống nước'),
                subtitle: Text(
                  plan.enabled
                      ? total >= state['goal']
                            ? 'Đã đủ nước · Nhắc lại ngày mai'
                            : '${twoDigits(plan.start)}:00 – ${twoDigits(plan.end)}:00 · Mỗi ${plan.interval} giờ'
                      : 'Đang tắt',
                ),
                onTap: configure,
              ),
            ListTile(
              leading: const AioIcon(Icons.flag_outlined),
              title: const Text('Mục tiêu của tôi'),
              subtitle: Text('${state['goal']} ml / ngày'),
              onTap: () => amount(goal: true),
            ),
          ],
        ),
      ),
      if (partner != null) ...[
        const AioSection('Đôi mình'),
        Card(
          child: SwitchListTile(
            title: Text('Chia sẻ với ${partner['name']}'),
            subtitle: const Text(
              'Chỉ hiện mục tiêu và tổng hôm nay. Không chia sẻ lịch sử.',
            ),
            value: state['sharing'],
            onChanged: (v) => write('water/share', body: {'enabled': v}),
          ),
        ),
        const SizedBox(height: 8),
        if (partner['total'] != null)
          meter(partner['name'], partner['total'], partner['goal'])
        else
          Text('${partner['name']} chưa chia sẻ tiến độ.'),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => nudge(partner),
          icon: const Icon(Icons.send_outlined),
          label: const Text('Gửi thư nhắc uống nước'),
        ),
      ],
      const AioSection('Hôm nay'),
      Text('${dateLabel(today)} · Giờ Việt Nam'),
      if (glasses.isEmpty)
        const AioStateView(
          'Chưa ghi lần uống nào',
          icon: Icons.local_drink_outlined,
        ),
      for (final g in glasses)
        Builder(
          builder: (_) {
            final time = DateTime.parse(g['time'])
                .toUtc()
                .add(const Duration(hours: 7));
            return ListTile(
              title: Text('${g['ml']} ml'),
              subtitle: Text(
                '${twoDigits(time.hour)}:${twoDigits(time.minute)}',
              ),
              trailing: IconButton(
                tooltip: 'Xóa lần uống',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirm('Xóa lần uống ${g["ml"]} ml?', 'Xóa')) {
                    await write('water/${g["id"]}', remove: true);
                  }
                },
              ),
            );
          },
        ),
      const AioSection('7 ngày của bạn'),
      Card(
        child: Column(
          children: [
            for (var i = 0; i < 7; i++)
              Builder(
                builder: (_) {
                  final day = today.subtract(Duration(days: i));
                  final row = days
                      .where((r) => r['day'] == dateKey(day))
                      .firstOrNull;
                  return ListTile(
                    title: Text(dateLabel(day)),
                    subtitle: Text(
                      row == null ? 'Chưa ghi' : '${row['ml']} ml',
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.kind.title),
      actions: [
        IconButton(
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
          onPressed: busy ? null : load,
        ),
      ],
    ),
    body: AioColumn(
      child: RefreshIndicator(
        onRefresh: load,
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Row(
                children: [
                  Icon(
                    pair == null ? Icons.lock_outline : Icons.favorite_border,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      pair == null
                          ? 'Chỉ mình tôi'
                          : 'Đôi mình · ${widget.circle!['name']}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (busy && data != null) const LinearProgressIndicator(),
              if (error != null) AioStateView(error!, onRetry: load),
              if (data == null && busy) const AioLoading(),
              if (data != null) ...(water ? hydration() : cards()),
            ],
          ),
        ),
      ),
    ),
  );
}
