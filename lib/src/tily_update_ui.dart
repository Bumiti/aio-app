import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'tily_update_feed.dart';
import 'tily_update_platform.dart' as platform;

class TiLyUpdateGate extends StatefulWidget {
  const TiLyUpdateGate({
    super.key,
    required this.child,
    this.androidUpdatesEnabled = true,
  });
  final Widget child;
  final bool androidUpdatesEnabled;

  @override
  State<TiLyUpdateGate> createState() => _TiLyUpdateGateState();
}

class _TiLyUpdateGateState extends State<TiLyUpdateGate>
    with WidgetsBindingObserver {
  final _client = http.Client();
  final _cooldown = Stopwatch();
  late final _feed = TiLyUpdateFeed(_client);
  Timer? _webTimer;
  TiLyVersion? _installed;
  String? _offered;
  bool _checking = false;

  bool get _supported => kIsWeb
      ? const String.fromEnvironment('TILY_BUILD_VERSION').isNotEmpty
      : widget.androidUpdatesEnabled &&
            defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    if (!_supported) return;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _check();
    });
    if (kIsWeb) {
      _webTimer = Timer.periodic(const Duration(minutes: 10), (_) => _check());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _webTimer?.cancel();
    _client.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check({bool manual = false}) async {
    if (!_supported) return;
    if (_checking) {
      if (manual) _message('Đang kiểm tra phiên bản…');
      return;
    }
    if (!manual &&
        _cooldown.isRunning &&
        _cooldown.elapsed < Duration(minutes: kIsWeb ? 3 : 30)) {
      return;
    }
    _checking = true;
    _cooldown
      ..reset()
      ..start();
    try {
      final installed = _installed ??= await platform.runningVersion();
      final release = kIsWeb
          ? await _feed.web(Uri.base, installed)
          : await _feed.android(installed);
      if (!mounted) return;
      if (release != null) {
        final identifier = '${release.version}+${release.version.build}';
        if (_offered != identifier || manual) {
          _offered = identifier;
          _offer(release);
        }
      } else if (manual) {
        _message('All in one $installed đang là bản mới nhất.');
      }
    } catch (_) {
      if (manual && mounted) {
        _message('Chưa kiểm tra được phiên bản. Bạn thử lại nhé.');
      }
    } finally {
      _checking = false;
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void _offer(TiLyRelease release) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentMaterialBanner()
      ..showMaterialBanner(
        MaterialBanner(
          leading: const Icon(Icons.system_update_outlined),
          content: Text('All in one ${release.version} đã sẵn sàng.'),
          actions: [
            TextButton(
              onPressed: messenger.hideCurrentMaterialBanner,
              child: const Text('Để sau'),
            ),
            TextButton(
              onPressed: () async {
                messenger.hideCurrentMaterialBanner();
                if (kIsWeb) {
                  final agreed = await showDialog<bool>(
                    context: context,
                    builder: (dialog) => AlertDialog(
                      title: const Text('Tải lại All in one?'),
                      content: const Text(
                        'Lưu thay đổi đang nhập trước khi tải lại trang.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialog),
                          child: const Text('Để sau'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(dialog, true),
                          child: const Text('Tải lại'),
                        ),
                      ],
                    ),
                  );
                  if (agreed == true && mounted) await platform.reloadWebApp();
                } else {
                  await showDialog<void>(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => _AndroidUpdateDialog(release: release),
                  );
                }
              },
              child: Text(kIsWeb ? 'Tải lại' : 'Cập nhật'),
            ),
          ],
        ),
      );
  }

  @override
  Widget build(BuildContext context) => _supported
      ? _TiLyUpdateScope(check: () => _check(manual: true), child: widget.child)
      : widget.child;
}

// Routes pushed onto the root navigator are siblings of the update gate.
Widget withUpdateScope(BuildContext context, Widget page) {
  final scope = context.getInheritedWidgetOfExactType<_TiLyUpdateScope>();
  return scope == null
      ? page
      : _TiLyUpdateScope(check: scope.check, child: page);
}

class _TiLyUpdateScope extends InheritedWidget {
  const _TiLyUpdateScope({required this.check, required super.child});
  final VoidCallback check;

  @override
  bool updateShouldNotify(_TiLyUpdateScope oldWidget) => false;
}

class TiLyUpdateTile extends StatelessWidget {
  const TiLyUpdateTile({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_TiLyUpdateScope>();
    if (scope == null) return const SizedBox.shrink();
    return ListTile(
      leading: const Icon(Icons.system_update_outlined),
      title: const Text('Kiểm tra cập nhật'),
      onTap: scope.check,
    );
  }
}

class _AndroidUpdateDialog extends StatefulWidget {
  const _AndroidUpdateDialog({required this.release});
  final TiLyRelease release;

  @override
  State<_AndroidUpdateDialog> createState() => _AndroidUpdateDialogState();
}

class _AndroidUpdateDialogState extends State<_AndroidUpdateDialog> {
  bool _busy = false;
  bool _downloaded = false;
  bool _needsPermission = false;
  double _progress = 0;
  String? _error;

  Future<void> _install() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!_downloaded) {
        await platform.downloadUpdate(widget.release, (value) {
          if (mounted && ((value - _progress) >= 0.01 || value == 1)) {
            setState(() => _progress = value);
          }
        });
        _downloaded = true;
      }
      if (!mounted) return;
      final launched = await platform.installUpdate(widget.release);
      if (!mounted) return;
      if (launched) {
        Navigator.pop(context);
      } else {
        setState(() => _needsPermission = true);
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.code == 'invalid_apk'
              ? 'Tên gói, phiên bản hoặc chữ ký của APK không khớp.'
              : 'Chưa mở được trình cài đặt Android.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa tải được bản cập nhật. Bạn thử lại nhé.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPermission() async {
    try {
      await platform.grantUpdatePermission();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa mở được phần cấp quyền của Android.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      scrollable: true,
      title: Text('Cập nhật All in one ${widget.release.version}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_needsPermission)
            const Text(
              'Bật quyền cài ứng dụng cho All in one trong Cài đặt Android, rồi quay lại bấm Tiếp tục cài.',
            )
          else
            Text(
              'Tệp cài đặt ${(widget.release.size! / (1024 * 1024)).toStringAsFixed(1)} MB. Android sẽ yêu cầu bạn xác nhận cài đặt.',
            ),
          if (_busy) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: _downloaded || _progress == 0 ? null : _progress,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        if (_needsPermission)
          TextButton(
            onPressed: _busy ? null : _openPermission,
            child: const Text('Cài đặt Android'),
          ),
        FilledButton(
          onPressed: _busy ? null : _install,
          child: Text(_needsPermission ? 'Tiếp tục cài' : 'Tải và cài'),
        ),
      ],
    ),
  );
}
