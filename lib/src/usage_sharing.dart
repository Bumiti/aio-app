import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aio_ui.dart';
import 'tily_account.dart';
import 'tily_theme.dart';

part 'usage_policy_page.dart';

const _channel = MethodChannel('aio/usage');
bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

enum UsageMode { off, counts, detailed }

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
  UsageMode _mode = UsageMode.off;
  String _region = '';
  int _revision = 0;
  Future<void>? _ready;
  bool _disposed = false;
  Future<void> _pending = Future.value();
  Future<Map<String, String>>? _device;
  bool _asking = false;

  void dispose() {
    _disposed = true;
  }

  Future<void> start() => _ready ??= _load();

  Future<void> _load() async {
    if (!eligible) return;
    try {
      final saved = await SharedPreferencesAsync().getString(_key);
      if (_disposed) return;
      if (saved == 'counts') {
        _mode = UsageMode.counts;
      } else if (saved != null && saved.startsWith('yes:')) {
        _mode = UsageMode.detailed;
        _region = saved.substring(4);
      }
      open('home');
    } catch (_) {
      // Stay off if preferences cannot be read or a legacy value is unknown.
    }
  }

  Future<void> settings(BuildContext context) async {
    if (_asking || _disposed || !eligible) return;
    _asking = true;
    try {
      await start();
      if (_disposed || !context.mounted) return;
      // Don't carry a previous save notification over the controls on this page.
      ScaffoldMessenger.of(context).clearSnackBars();
      final choice = await Navigator.of(context).push<UsageChoice>(
        MaterialPageRoute<UsageChoice>(
          builder: (_) => UsagePolicyPage(mode: _mode, region: _region),
        ),
      );
      if (_disposed || choice == null) return;
      _revision++;
      _mode = UsageMode.off;
      _region = '';
      await SharedPreferencesAsync().setString(_key, switch (choice.mode) {
        UsageMode.off => 'off',
        UsageMode.counts => 'counts',
        UsageMode.detailed => 'yes:${choice.region}',
      });
      if (_disposed) return;
      if (choice.erase) {
        await _pending;
        if (_disposed) return;
        await session.client.deleteUsage();
      }
      _mode = choice.mode;
      _region = choice.region;
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              choice.erase
                  ? 'Đã tắt chia sẻ và xóa lịch sử dùng thử.'
                  : 'Đã lưu lựa chọn trên thiết bị này.',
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
    if (_mode == UsageMode.off || _disposed || !eligible) return;
    final revision = _revision;
    _pending = _pending.then((_) async {
      try {
        if (_disposed || revision != _revision) return;
        if (_mode == UsageMode.counts) {
          await session.client.countFeature(feature);
          return;
        }
        if (_mode != UsageMode.detailed) return;
        final device = await (_device ??= _details());
        if (_disposed || revision != _revision) return;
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
