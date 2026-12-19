import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tily_account.dart';

const _channel = MethodChannel('aio/usage');
bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Scope consent to this install, server, account and disclosure revision.
/// No queue on disk. Usage must not block opening a tool.
class UsageSharing {
  UsageSharing(this.session);
  final TiLySession session;
  String get _key =>
      'aio.usage.v1.${session.client.url ?? 'web'}.${session.user.id}';
  bool get eligible =>
      session.user.role == 'member' &&
      session.user.active &&
      session.client.expectedUser == session.user.id;
  String? _region;
  bool _disposed = false;
  Future<void> _pending = Future.value();
  Future<Map<String, String>>? _device;
  bool _asking = false;

  void dispose() {
    _disposed = true;
  }

  Future<void> start(BuildContext context) async {
    if (!eligible) return;
    try {
      final saved = await SharedPreferencesAsync().getString(_key);
      if (_disposed || !context.mounted) return;
      if (saved == null) {
        if (ModalRoute.of(context)?.isCurrent == true) {
          await settings(context, first: true);
        }
      } else if (saved.startsWith('yes:')) {
        _region = saved.substring(4);
        open('home');
      }
    } catch (_) {
      /* Fail closed if local preferences are unavailable. */
    }
  }

  Future<void> settings(BuildContext context, {bool first = false}) async {
    if (_asking || _disposed || !eligible) return;
    _asking = true;
    try {
      final choice =
          await showDialog<({bool share, String region, bool erase})>(
            context: context,
            barrierDismissible: !first,
            builder: (_) => UsageDialog(region: _region, first: first),
          );
      if (_disposed || choice == null) return;
      _region = null;
      final prefs = SharedPreferencesAsync();
      await prefs.setString(
        _key,
        choice.share ? 'yes:${choice.region}' : 'off',
      );
      if (_disposed) return;
      if (choice.erase) {
        await _pending;
        if (_disposed) return;
        await session.client.deleteUsage();
      }
      _region = choice.share ? choice.region : null;
      if (first && choice.share) open('home');
      if (context.mounted && !first) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              choice.erase
                  ? 'Đã tắt chia sẻ và xóa lịch sử dùng thử.'
                  : choice.share
                  ? 'Đã bật chia sẻ trên thiết bị này.'
                  : 'Đã tắt chia sẻ trên thiết bị này.',
            ),
          ),
        );
      }
    } catch (_) {
      if (context.mounted && !_disposed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Thao tác chưa hoàn tất. Hãy thử lại trong Cá nhân.'),
          ),
        );
      }
    } finally {
      _asking = false;
    }
  }

  Future<Map<String, String>> _details() async {
    final platform = kIsWeb
        ? 'Web · ${defaultTargetPlatform.name}'
        : defaultTargetPlatform.name;
    if (_android) {
      try {
        final data = await _channel
            .invokeMapMethod<String, String>('device')
            .timeout(const Duration(seconds: 2));
        if (data != null) return data;
      } catch (_) {}
    }
    return {'device': platform, 'country': ''};
  }

  void open(String feature) {
    if (_region == null || _disposed || !eligible) return;
    _pending = _pending.then((_) async {
      try {
        if (_disposed || _region == null) return;
        final device = await (_device ??= _details());
        if (_disposed || _region == null) return;
        final country = device['country'] ?? '';
        await session.client.reportUsage({
          'feature': feature,
          'consent': true,
          'device': (device['device'] ?? 'Android').characters
              .take(96)
              .toString(),
          'region': _region,
          'country': RegExp(r'^[A-Z]{2}$').hasMatch(country) ? country : '',
        });
      } catch (_) {
        /* Best effort, never retry or cache offline. */
      }
    });
  }
}

class UsageDialog extends StatefulWidget {
  const UsageDialog({super.key, required this.region, required this.first});
  final String? region;
  final bool first;
  @override
  State<UsageDialog> createState() => _UsageDialogState();
}

class _UsageDialogState extends State<UsageDialog> {
  late final region = TextEditingController(text: widget.region);
  bool locating = false;
  String? error;
  @override
  void dispose() {
    region.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    setState(() {
      locating = true;
      error = null;
    });
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (!mounted) return;
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        throw const FormatException();
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted) return;
      final value = await _channel
          .invokeMethod<String>('region', {
            'latitude': p.latitude,
            'longitude': p.longitude,
          })
          .timeout(const Duration(seconds: 8));
      if (value == null || value.trim().isEmpty || value.length > 64) {
        throw const FormatException();
      }
      if (mounted) region.text = value;
    } catch (_) {
      if (mounted) error = 'Bạn có thể nhập tỉnh/thành hoặc để trống.';
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  void choose(bool share, {bool erase = false}) => Navigator.pop(context, (
    share: share,
    region: share ? region.text.trim() : '',
    erase: erase,
  ));
  Future<void> erase() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Xóa lịch sử dùng thử?'),
        content: const Text(
          'Tắt chia sẻ trên máy này và xóa lịch sử dùng thử của tài khoản trên máy chủ. Các máy khác vẫn giữ tùy chọn riêng. Dữ liệu cá nhân trong các tiện ích được giữ nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Xóa lịch sử'),
          ),
        ],
      ),
    );
    if (mounted && sure == true) choose(false, erase: true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.all(12),
    scrollable: true,
    constraints: const BoxConstraints(maxWidth: 440),
    title: Text(
      widget.first ? 'Chia sẻ dữ liệu dùng thử?' : 'Dữ liệu dùng thử',
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.first)
          Text(
            widget.region == null ? 'Đang tắt' : 'Đang bật trên máy này',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        const Text(
          'Nếu đồng ý, Admin sẽ thấy tên tài khoản, thiết bị, IP, quốc gia, thời điểm và tên tiện ích bạn mở trong 30 ngày. Không gửi nội dung bạn nhập trong tiện ích.',
        ),
        const SizedBox(height: 10),
        const Text(
          'Từ chối vẫn dùng được app. Bạn có thể tắt và xóa lịch sử trong Cá nhân. Nhật ký vận hành API vẫn ghi tài khoản, loại yêu cầu và thời gian.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: region,
          enabled: !locating,
          maxLength: 64,
          decoration: const InputDecoration(
            labelText: 'Tỉnh/thành (tùy chọn)',
            counterText: '',
            hintText: 'Ví dụ, Đà Nẵng',
          ),
        ),
        if (_android) ...[
          TextButton.icon(
            onPressed: locating ? null : locate,
            icon: const Icon(Icons.my_location_outlined),
            label: Text(locating ? 'Đang tìm…' : 'Điền từ vị trí gần đúng'),
          ),
          const Text(
            'Android tra cứu khi bạn nhấn. Chỉ tên tỉnh/thành trong ô trên được chia sẻ nếu bạn đồng ý.',
          ),
        ],
        if (error != null) Text(error!),
        if (!widget.first)
          TextButton(
            onPressed: erase,
            child: const Text('Tắt và xóa lịch sử dùng thử'),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => choose(false),
        child: Text(widget.first ? 'Không chia sẻ' : 'Tắt chia sẻ'),
      ),
      FilledButton(
        onPressed: locating ? null : () => choose(true),
        child: Text(widget.region == null ? 'Đồng ý chia sẻ' : 'Lưu thay đổi'),
      ),
    ],
  );
}
