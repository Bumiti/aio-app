import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'aio_ui.dart';
import 'expense.dart';

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, "0")}:${t.minute.toString().padLeft(2, "0")}';
String _weather(int code) => switch (code) {
  0 => 'Trời quang',
  1 || 2 || 3 => 'Nhiều mây',
  45 || 48 => 'Có sương mù',
  >= 95 => 'Giông',
  71 || 73 || 75 || 77 || 85 || 86 => 'Có tuyết',
  _ => 'Có mưa',
};

class DayState extends ChangeNotifier {
  DayState(this.user, this.alert) {
    _ticker = Timer.periodic(const Duration(seconds: 10), (_) => tick());
    _restore();
  }
  final String user;
  final VoidCallback alert;
  DateTime now = DateTime.now();
  DateTime? alarm, updated;
  late final Timer _ticker;
  final _client = http.Client();
  bool _closed = false, busy = false;
  String? error;
  String get key => 'aio.weather.$user';
  Map? place, current, daily;
  String get summary => current == null
      ? 'Chọn thành phố'
      : '${place!["name"]} · ${current!["temperature_2m"]}°C';
  bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void dispose() {
    _closed = true;
    _ticker.cancel();
    _client.close();
    super.dispose();
  }

  void tick() {
    final time = DateTime.now();
    final changed = now.minute != time.minute || now.hour != time.hour;
    now = time;
    if (alarm != null && !now.isBefore(alarm!)) {
      alarm = null;
      alert();
      notifyListeners();
    } else if (changed) {
      notifyListeners();
    }
    if (changed && now.minute % 30 == 0 && place != null && !busy) load(place!);
  }

  void setAlarm(TimeOfDay? value) {
    alarm = null;
    if (value != null) {
      final t = DateTime.now();
      final target = DateTime(t.year, t.month, t.day, value.hour, value.minute);
      alarm = target.isAfter(t)
          ? target
          : DateTime(t.year, t.month, t.day + 1, value.hour, value.minute);
    }
    notifyListeners();
  }

  Future<void> _restore() async {
    try {
      final raw = await SharedPreferencesAsync().getString(key);
      if (raw != null && !_closed) await load(jsonDecode(raw));
    } catch (_) {
      /* A city is optional. */
    }
  }

  Future<Map> _fetch(Uri uri) async {
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw const FormatException();
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map;
  }

  Future<List> search(String name) async {
    final data = await _fetch(
      Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
        'name': name,
        'count': '6',
        'language': 'vi',
      }),
    );
    return data['results'] ?? [];
  }

  Future<void> load(Map city) async {
    if (busy || _closed) return;
    error = null;
    busy = true;
    notifyListeners();
    try {
      final data = await _fetch(
        Uri.https('api.open-meteo.com', '/v1/forecast', {
          'latitude': '${city["latitude"]}',
          'longitude': '${city["longitude"]}',
          'timezone': 'auto',
          'current': 'temperature_2m,weather_code,relative_humidity_2m',
          'daily': 'temperature_2m_max,temperature_2m_min,weather_code',
          'forecast_days': '3',
        }),
      );
      if (_closed) return;
      current = data['current'];
      daily = data['daily'];
      place = city;
      updated = DateTime.now();
      await SharedPreferencesAsync().setString(
        key,
        jsonEncode({
          for (final k in ['name', 'latitude', 'longitude']) k: city[k],
        }),
      );
    } catch (_) {
      error = 'Chưa cập nhật được thời tiết. Kiểm tra mạng và thử lại.';
    } finally {
      busy = false;
      if (!_closed) notifyListeners();
    }
  }
}

class DayCard extends StatelessWidget {
  const DayCard(this.state, this.open, {super.key});
  final DayState state;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => Card(
      child: ListTile(
        onTap: open,
        leading: const AioIcon(Icons.wb_cloudy_outlined),
        title: Text('${_clock(state.now)} · ${weekdayLabel(state.now)}'),
        subtitle: Text(
          state.busy
              ? 'Đang cập nhật…'
              : state.current == null
              ? 'Thời tiết và báo thức'
              : state.summary,
        ),
        trailing: Icon(
          state.alarm == null ? Icons.chevron_right : Icons.alarm_on,
        ),
      ),
    ),
  );
}

class DayTools extends StatefulWidget {
  const DayTools(this.state, {super.key});
  final DayState state;
  @override
  State<DayTools> createState() => _DayToolsState();
}

class _DayToolsState extends State<DayTools> {
  DayState get day => widget.state;
  final query = TextEditingController();
  bool searching = false;
  List results = [];
  String? error;
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> search() async {
    if (searching || query.text.trim().isEmpty) return;
    setState(() {
      searching = true;
      error = null;
      results = [];
    });
    try {
      results = await day.search(query.text.trim());
      if (results.isEmpty) error = 'Không tìm thấy thành phố.';
    } catch (_) {
      error = 'Chưa tìm được thành phố. Thử lại sau.';
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  Future<void> alarm({bool show = false}) async {
    final t = show
        ? null
        : await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (!mounted || (!show && t == null)) return;
    if (day.android) {
      try {
        await const MethodChannel('aio/alarm').invokeMethod(
          show ? 'show' : 'set',
          {'hour': t?.hour, 'minute': t?.minute},
        );
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Không mở được ứng dụng Đồng hồ trên máy.'),
            ),
          );
        }
      }
    } else {
      day.setAlarm(t);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Đồng hồ và thời tiết')),
    body: AioColumn(
      child: ListenableBuilder(
        listenable: day,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AioSummary(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${weekdayLabel(day.now)} · ${dateLabel(day.now)}'),
                    AioTotal(_clock(day.now)),
                    const Text('Giờ thiết bị'),
                  ],
                ),
              ),
            ),
            const AioSection('Báo thức'),
            Text(
              day.android
                  ? 'Xác nhận và quản lý báo thức trong ứng dụng Đồng hồ của máy.'
                  : 'Chỉ nhắc khi All in one đang mở và màn hình hoạt động. Đóng ứng dụng sẽ hủy hẹn.',
            ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => alarm(),
                  icon: const Icon(Icons.alarm_add),
                  label: const Text('Đặt giờ'),
                ),
                if (day.android)
                  TextButton(
                    onPressed: () => alarm(show: true),
                    child: const Text('Mở Đồng hồ'),
                  ),
                if (day.alarm != null)
                  TextButton(
                    onPressed: () => day.setAlarm(null),
                    child: Text(
                      'Hủy lúc ${_clock(day.alarm!)} · ${dateLabel(day.alarm!)}',
                    ),
                  ),
              ],
            ),
            AioSection(
              'Thời tiết',
              action: day.place == null
                  ? null
                  : IconButton(
                      onPressed: day.busy ? null : () => day.load(day.place!),
                      tooltip: 'Cập nhật',
                      icon: const Icon(Icons.refresh),
                    ),
            ),
            TextField(
              controller: query,
              onSubmitted: (_) => search(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Thành phố',
                hintText: 'Hà Nội',
                suffixIcon: IconButton(
                  onPressed: search,
                  tooltip: 'Tìm thành phố',
                  icon: const Icon(Icons.search),
                ),
              ),
            ),
            if (searching || day.busy) const LinearProgressIndicator(),
            if (error != null || day.error != null)
              Text(
                error ?? day.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            for (final city in results)
              ListTile(
                title: Text(city['name']),
                subtitle: Text(
                  [
                    city['admin1'],
                    city['country'],
                  ].whereType<String>().join(', '),
                ),
                onTap: day.busy
                    ? null
                    : () {
                        setState(() {
                          results = [];
                          query.clear();
                        });
                        day.load(city);
                      },
              ),
            if (day.current != null) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(day.summary),
                subtitle: Text(
                  '${_weather(day.current!["weather_code"])} · Độ ẩm ${day.current!["relative_humidity_2m"]}% · Cập nhật ${_clock(day.updated!)}',
                ),
              ),
              for (int i = 0; i < 3; i++)
                Card(
                  child: ListTile(
                    title: Text(
                      '${dateLabel(DateTime.parse(day.daily!["time"][i]))} · ${_weather(day.daily!["weather_code"][i])}',
                    ),
                    subtitle: Text(
                      '${day.daily!["temperature_2m_min"][i]}° – ${day.daily!["temperature_2m_max"][i]}°C',
                    ),
                  ),
                ),
            ],
            TextButton(
              onPressed: () => launchUrl(Uri.parse('https://open-meteo.com/')),
              child: const Text('Dữ liệu thời tiết từ Open-Meteo'),
            ),
          ],
        ),
      ),
    ),
  );
}
