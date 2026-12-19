import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'aio_ui.dart';
import 'expense.dart';
import 'local_alarms.dart';
import 'tily_account.dart';

String _clock(DateTime t) => '${twoDigits(t.hour)}:${twoDigits(t.minute)}';
String _weather(int code) => switch (code) {
  0 => 'Trời quang',
  1 => 'Ít mây',
  2 || 3 => 'Nhiều mây',
  45 || 48 => 'Sương mù',
  >= 95 => 'Giông',
  71 || 73 || 75 || 77 || 85 || 86 => 'Có tuyết',
  _ => 'Có mưa',
};
IconData _symbol(Map m) {
  final text = m['text'].toString().toLowerCase();
  if (text.contains('giông') || text.contains('dông')) {
    return Icons.thunderstorm_rounded;
  }
  if (text.contains('mưa')) return Icons.water_drop_rounded;
  if (text.contains('mây')) return Icons.cloud_rounded;
  if (text.contains('tuyết')) return Icons.ac_unit;
  final hour = (m['time'] ?? '').toString();
  final h = hour.length > 12
      ? int.tryParse(hour.substring(11, 13))
      : DateTime.now().hour;
  return h != null && (h >= 18 || h < 6)
      ? Icons.nightlight_round
      : Icons.wb_sunny_rounded;
}

Map parseMeteo(Map input, String city) {
  final c = input['current'], h = input['hourly'], d = input['daily'];
  final index = (h['time'] as List).indexWhere(
    (v) => v.compareTo(c['time']) >= 0,
  );
  if (index < 0) throw const FormatException();
  return {
    'source': 'Open-Meteo',
    'link': 'https://open-meteo.com/',
    'city': city,
    'text': _weather(c['weather_code']),
    'temp': c['temperature_2m'],
    'humidity': c['relative_humidity_2m'],
    'feels': c['apparent_temperature'],
    'wind': c['wind_speed_10m'],
    'hourly': [
      for (int i = index; i < h['time'].length && i < index + 12; i++)
        {
          'time': h['time'][i],
          'text': _weather(h['weather_code'][i]),
          'temp': h['temperature_2m'][i],
          'rain': h['precipitation_probability'][i],
        },
    ],
    'daily': [
      for (int i = 0; i < d['time'].length; i++)
        {
          'time': d['time'][i],
          'low': d['temperature_2m_min'][i],
          'high': d['temperature_2m_max'][i],
          'text': _weather(d['weather_code'][i]),
        },
    ],
  };
}

class DayState extends ChangeNotifier {
  DayState(this.user, this.alert, {this.client}) {
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) => tick());
    _restoreAlarms();
  }
  final TiLyAccountClient? client;
  final String user;
  final VoidCallback alert;
  late final alarms = LocalAlarms(user);
  DateTime now = DateTime.now();
  DateTime? updated;
  late final Timer _ticker;
  final _client = http.Client();
  bool _closed = false, busy = false;
  String? error;
  String get key => 'aio.weather.$user';
  Map? place, report;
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
    final before = alarms.times.length;
    alarms.times.removeWhere((_, time) => !time.isAfter(now));
    if (alarms.times.length < before) {
      alert();
      notifyListeners();
    } else if (changed) {
      notifyListeners();
    }
  }

  Future<void> modifyAlarm({int? remove, TimeOfDay? value}) async {
    if (remove != null) {
      await alarms.remove(remove);
    } else if (value != null) {
      final t = DateTime.now();
      var target = DateTime(t.year, t.month, t.day, value.hour, value.minute);
      if (!target.isAfter(t)) {
        target = DateTime(t.year, t.month, t.day + 1, value.hour, value.minute);
      }
      await alarms.add(target);
    }
    if (!_closed) notifyListeners();
  }

  Future<void> _restoreAlarms() async {
    try {
      await alarms.restore();
      if (!_closed) notifyListeners();
    } catch (_) {
      /* Optional native storage. */
    }
  }

  Future<void> restoreWeather() async {
    if (busy || _closed) return;
    if (place != null) {
      if (updated == null ||
          DateTime.now().difference(updated!).inMinutes >= 30) {
        await load(place!);
      }
      return;
    }
    try {
      final raw = await SharedPreferencesAsync().getString(key);
      if (raw != null && !_closed && place == null) await load(jsonDecode(raw));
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
      final lat = double.parse((city['latitude'] as num).toStringAsFixed(2));
      final lon = double.parse((city['longitude'] as num).toStringAsFixed(2));
      Map? next;
      try {
        next = await client
            ?.forecast(lat, lon)
            .timeout(const Duration(seconds: 9));
      } catch (_) {
        /* Open-Meteo remains available without a subscription. */
      }
      if (next == null) {
        final data = await _fetch(
          Uri.https('api.open-meteo.com', '/v1/forecast', {
            'latitude': '$lat',
            'longitude': '$lon',
            'timezone': 'auto',
            'current': 'temperature_2m,weather_code,relative_humidity_2m,apparent_temperature,wind_speed_10m',
            'hourly': 'temperature_2m,weather_code,precipitation_probability',
            'daily': 'temperature_2m_max,temperature_2m_min,weather_code',
            'forecast_days': '5',
          }),
        );
        next = parseMeteo(data, city['name']);
      }
      if (_closed) return;
      report = next;
      place = {'latitude': lat, 'longitude': lon, 'name': city['name']};
      updated = DateTime.now();
      await SharedPreferencesAsync().setString(key, jsonEncode(place));
    } catch (_) {
      error = 'Chưa cập nhật được thời tiết. Kiểm tra mạng và thử lại.';
    } finally {
      busy = false;
      if (!_closed) notifyListeners();
    }
  }
}

class WeatherPanel extends StatelessWidget {
  const WeatherPanel(this.day, this.open, {super.key});
  final DayState day;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final r = day.report;
    final night = day.now.hour >= 18 || day.now.hour < 6;
    final rain =
        r != null &&
        [
          Icons.thunderstorm_rounded,
          Icons.water_drop_rounded,
        ].contains(_symbol(r));
    final colors = night
        ? [const Color(0xff232249), const Color(0xff105368)]
        : rain
        ? [const Color(0xff334767), const Color(0xff326b78)]
        : [const Color(0xff006c77), const Color(0xff46651c)];
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Material(
        color: colors.first,
        child: InkWell(
          onTap: open,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: colors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _Horizon(night, rain)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                  child: DefaultTextStyle(
                    style: const TextStyle(
                      color: Colors.white,
                      fontFamily: 'Be Vietnam Pro',
                      fontSize: 13,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              color: Colors.white,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${weekdayLabel(day.now)} · ${dateLabel(day.now)}',
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              color: Colors.white,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Icon(
                              r == null
                                  ? Icons.wb_twilight_rounded
                                  : _symbol(r),
                              color: const Color(0xffffdd91),
                              size: 38,
                            ),
                            const SizedBox(width: 10),
                            if (r != null) ...[
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '${(r["temp"] as num).round()}°',
                                    style: const TextStyle(
                                      fontSize: 44,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              flex: 2,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right:
                                      !night &&
                                          !rain &&
                                          r != null &&
                                          MediaQuery.sizeOf(context).width >=
                                              342
                                      ? 70
                                      : 0,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r?['city'] ?? 'Dự báo thời tiết',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                    Text(
                                      day.busy
                                          ? 'Đang cập nhật…'
                                          : r?['text'] ?? 'Chọn thành phố',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (r != null) ...[
                          const SizedBox(height: 18),
                          LayoutBuilder(
                            builder: (context, box) {
                              final count = (r['hourly'] as List).length.clamp(
                                0,
                                6,
                              );
                              final width = (box.maxWidth / count).clamp(
                                MediaQuery.textScalerOf(context).scale(42),
                                double.infinity,
                              );
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final hour in r['hourly'].take(count))
                                      SizedBox(
                                        width: width,
                                        child: Column(
                                          children: [
                                            Text(
                                              '${(hour["temp"] as num).round()}°',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                              ),
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 6,
                                                  ),
                                              child: Icon(
                                                _symbol(hour),
                                                color: Colors.white,
                                                size: 23,
                                              ),
                                            ),
                                            Text(
                                              hour['time'].substring(11, 16),
                                              style: const TextStyle(
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          Text(
                            day.updated == null
                                ? r["source"]
                                : '${r["source"]} · ${_clock(day.updated!)}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                        if (day.error != null) Text(day.error!),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Horizon extends CustomPainter {
  const _Horizon(this.night, this.rain);
  final bool rain;
  final bool night;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final glow = Offset(w * .85, h * .24);
    canvas.drawCircle(
      glow,
      95,
      Paint()
        ..shader = RadialGradient(
          colors: [Color(night ? 0x35b3cbff : 0x45ffdf86), Colors.transparent],
        ).createShader(Rect.fromCircle(center: glow, radius: 95)),
    );
    if (night) {
      for (int i = 1; i <= 22; i++) {
        canvas.drawCircle(
          Offset(w * ((37 * i) % 101) / 101, h * ((i * 31) % 71) / 100),
          i % 3 == 0 ? 1.1 : .65,
          Paint()..color = const Color(0x77ffffff),
        );
      }
    }
    if (!night && !rain && w >= 310 && h > 180) {
      canvas.save();
      canvas.translate(w - 53, 79);
      final stem = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(17, 24, 21, 83);
      canvas.drawPath(
        stem,
        Paint()
          ..color = const Color(0x885b943e)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
      canvas.rotate(-.26);
      canvas.scale(1, .73);
      for (int i = 0; i < 13; i++) {
        canvas.rotate(6.2831853 / 13);
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(0, 20),
            width: 10,
            height: i.isEven ? 30 : 27,
          ),
          Paint()..color = Color(i.isEven ? 0xf2fffae0 : 0xd0fffcf1),
        );
      }
      canvas.drawCircle(
        Offset.zero,
        11,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xffffe871), Color(0xffed9218)],
          ).createShader(const Rect.fromLTRB(-11, -11, 11, 11)),
      );
      canvas.restore();
    } else if (rain) {
      for (int i = 0; i < 28; i++) {
        final start = Offset(
          w * ((i * 41) % 103) / 103,
          h * ((i * 37) % 97) / 97,
        );
        canvas.drawLine(
          start,
          start + const Offset(-3, 7),
          Paint()
            ..color = const Color(0x36b9f6ff)
            ..strokeWidth = 1.3,
        );
      }
    }
    for (int i = 0; i < 2; i++) {
      final p = Path()
        ..moveTo(0, h * (.75 - i * .19))
        ..quadraticBezierTo(w * .32, h * (.24 + i * .65), w * .6, h * .63)
        ..quadraticBezierTo(w * .8, h * (.9 - i * .44), w, h * .47)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(
        p,
        Paint()..color = Color(i == 0 ? 0x25163445 : 0x33022230),
      );
    }
  }

  @override
  bool shouldRepaint(_Horizon old) => night != old.night || rain != old.rain;
}

class WeatherPage extends StatefulWidget {
  const WeatherPage(this.state, {super.key});
  final DayState state;
  @override
  State<WeatherPage> createState() => _WeatherPageState();
}

class _WeatherPageState extends State<WeatherPage> {
  DayState get day => widget.state;
  final query = TextEditingController();
  bool searching = false;
  Timer? refresh;
  @override
  void initState() {
    super.initState();
    day.restoreWeather();
    refresh = Timer.periodic(
      const Duration(minutes: 30),
      (_) => day.restoreWeather(),
    );
  }

  List results = [];
  String? error;
  @override
  void dispose() {
    refresh?.cancel();
    cityFocus.dispose();
    query.dispose();
    super.dispose();
  }

  Future<void> search({bool here = false}) async {
    if (searching || day.busy || !here && query.text.trim().isEmpty) return;
    setState(() {
      searching = true;
      error = null;
      results = [];
    });
    try {
      if (here) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission != LocationPermission.whileInUse &&
            permission != LocationPermission.always) {
          throw const FormatException(
            'Chưa cấp quyền vị trí. Bạn có thể nhập tên thành phố.',
          );
        }
        final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: Duration(seconds: 15),
          ),
        );
        if (mounted) {
          await day.load({
            'latitude': p.latitude,
            'longitude': p.longitude,
            'name': 'Vị trí của tôi',
          });
        }
      } else {
        results = await day.search(query.text.trim());
        if (results.isEmpty) error = 'Không tìm thấy thành phố.';
      }
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Chưa xác định được vị trí. Thử tìm theo tên thành phố.';
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  void details() {
    if (day.report != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => WeatherDetails(day.report!)),
      );
    } else {
      FocusScope.of(context).requestFocus(cityFocus);
    }
  }

  final cityFocus = FocusNode();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Thời tiết')),
    body: AioColumn(
      child: ListenableBuilder(
        listenable: day,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            WeatherPanel(day, details),
            if (day.report != null)
              TextButton.icon(
                onPressed: details,
                icon: const Icon(Icons.insights),
                label: const Text('Dự báo chi tiết'),
              ),
            AioSection(
              'Địa điểm',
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
              focusNode: cityFocus,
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
            TextButton.icon(
              onPressed: () => search(here: true),
              icon: const Icon(Icons.my_location),
              label: const Text('Dùng vị trí hiện tại'),
            ),
            if (searching || day.busy) const LinearProgressIndicator(),
            if (error != null)
              Text(
                error!,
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
            const Text(
              'Tọa độ làm tròn được gửi đến dịch vụ dự báo. Chỉ lấy vị trí khi bạn nhấn nút.',
            ),
            TextButton(
              onPressed: () => launchUrl(Uri.parse('https://open-meteo.com/')),
              child: const Text('Tìm địa điểm với Open-Meteo'),
            ),
          ],
        ),
      ),
    ),
  );
}

class ClockPage extends StatefulWidget {
  const ClockPage(this.day, {super.key});
  final DayState day;
  @override
  State<ClockPage> createState() => _ClockPageState();
}

class _ClockPageState extends State<ClockPage> {
  DayState get day => widget.day;
  bool scheduling = false;

  Future<void> alarm([int? remove]) async {
    if (scheduling) return;
    final time = remove == null
        ? await showTimePicker(context: context, initialTime: TimeOfDay.now())
        : null;
    if (!mounted || remove == null && time == null) return;
    setState(() => scheduling = true);
    try {
      await day.modifyAlarm(value: time, remove: remove);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is FormatException
                  ? e.message
                  : 'Chưa đặt được báo thức. Kiểm tra quyền thông báo.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => scheduling = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Đồng hồ')),
    body: AioColumn(
      child: ListenableBuilder(
        listenable: day,
        builder: (context, _) {
          final now = day.now;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              AioSummary(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 28,
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${weekdayLabel(now)} · ${dateLabel(now)}',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 10),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _clock(now),
                          style: const TextStyle(
                            fontSize: 64,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -2,
                            height: 1.2,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.public_rounded,
                            size: 16,
                            color: Color(0xffa4ead4),
                          ),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Giờ trên thiết bị',
                              style: TextStyle(color: Color(0xffc9f2e5)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const AioSection('Báo thức'),
              if (day.alarms.times.isEmpty)
                const Card(
                  child: ListTile(
                    leading: AioIcon(Icons.alarm_off_outlined),
                    title: Text('Chưa có báo thức'),
                    subtitle: Text('Chọn giờ để được nhắc ở lần tới.'),
                  ),
                ),
              for (final entry
                  in day.alarms.times.entries.toList()
                    ..sort((a, b) => a.value.compareTo(b.value)))
                Card(
                  child: ListTile(
                    title: Text(
                      _clock(entry.value),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    subtitle: Text(dateLabel(entry.value)),
                    trailing: IconButton(
                      onPressed: scheduling ? null : () => alarm(entry.key),
                      tooltip: 'Hủy báo thức',
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: scheduling ? null : () => alarm(),
                icon: const Icon(Icons.add_alarm_rounded),
                label: Text(scheduling ? 'Đang đặt…' : 'Đặt báo thức'),
              ),
              const SizedBox(height: 12),
              if (!LocalAlarms.native)
                const Text('Trên web, giữ ứng dụng mở để nhận lời nhắc.'),
            ],
          );
        },
      ),
    ),
  );
}

class WeatherDetails extends StatelessWidget {
  const WeatherDetails(this.r, {super.key});
  final Map r;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(r['city'])),
    body: AioColumn(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: AioIcon(_symbol(r)),
              title: Text('${r["temp"]}°C · ${r["text"]}'),
              subtitle: Text(
                'Cảm giác ${r["feels"]}°C\nĐộ ẩm ${r["humidity"]}% · Gió ${r["wind"]} km/h',
              ),
            ),
          ),
          const AioSection('12 giờ tới'),
          SizedBox(
            height: 152,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final h in r['hourly'])
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Text(h['time'].substring(11, 16)),
                          Icon(_symbol(h)),
                          Text('${h["temp"]}°'),
                          Text('${h["rain"] ?? "–"}% mưa'),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const AioSection('5 ngày tới'),
          for (final d in r['daily'])
            ListTile(
              leading: AioIcon(_symbol(d)),
              title: Text(
                '${dateLabel(DateTime.parse(d["time"].substring(0, 10)))} · ${d["text"]}',
              ),
              subtitle: Text('${d["low"]}° – ${d["high"]}°C'),
            ),
          TextButton(
            onPressed: () => launchUrl(Uri.parse(r['link'])),
            child: Text('Dữ liệu từ ${r["source"]}'),
          ),
        ],
      ),
    ),
  );
}
