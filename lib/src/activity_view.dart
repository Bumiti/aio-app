import 'package:material_ui/material_ui.dart';

import 'aio_ui.dart';
import 'tily_account.dart';

class ActivityView extends StatefulWidget {
  const ActivityView(this.client, {super.key, this.showLogs = false});
  final bool showLogs;
  final TiLyAccountClient client;
  @override
  State<ActivityView> createState() => _ActivityViewState();
}

class _ActivityViewState extends State<ActivityView> {
  late Future<Map<String, dynamic>> snapshot = widget.client.activity();
  void reload() => setState(() {
    snapshot = widget.client.activity();
  });
  bool errors = false;
  String time(String value) =>
      DateTime.parse(value).toLocal().toString().substring(0, 19);
  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    initialIndex: widget.showLogs ? 1 : 0,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Giám sát'),
        actions: [
          IconButton(
            onPressed: reload,
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Người dùng'),
            Tab(text: 'Log API'),
          ],
        ),
      ),
      body: AioColumn(
        child: FutureBuilder(
          future: snapshot,
          builder: (context, s) {
            if (s.hasError) {
              return AioStateView('Không thể tải hoạt động', onRetry: reload);
            }
            if (s.connectionState != ConnectionState.done) {
              return const AioLoading();
            }
            final List users = s.data!['users'], logs = s.data!['logs'];
            final filtered = logs
                .where((e) => !errors || e['status'] >= 400)
                .toList();
            return TabBarView(
              children: [
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    AioSection(
                      '${users.where((e) => e["online"]).length} người hoạt động trong 5 phút',
                    ),
                    const Text(
                      'Ghi nhận từ các yêu cầu đã xác thực kể từ khi máy chủ khởi động.',
                    ),
                    for (final u in users)
                      ListTile(
                        leading: Icon(
                          Icons.circle,
                          size: 14,
                          color: u['online']
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                        title: Text(u['username']),
                        subtitle: Text(time(u['at'])),
                      ),
                  ],
                ),
                Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Chỉ xem lỗi'),
                      subtitle: Text(
                        '${filtered.length} kết quả · tối đa 500 yêu cầu gần đây',
                      ),
                      value: errors,
                      onChanged: (v) => setState(() => errors = v),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, i) {
                          final e = filtered[i];
                          return ListTile(
                            title: Text(
                              '${e["status"]} · ${e["method"]} · ${e["ms"]} ms',
                              style: TextStyle(
                                color: e["status"] >= 400
                                    ? Theme.of(context).colorScheme.error
                                    : null,
                              ),
                            ),
                            subtitle: Text(
                              '${e["route"]}\n${e["username"] ?? "—"} · ${time(e["at"])}',
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
