import 'dart:js_interop';

import 'package:web/web.dart' as browser;

import 'tily_update_feed.dart';
export 'tily_update_web_stub.dart'
    show downloadUpdate, installUpdate, grantUpdatePermission;

Future<TiLyVersion> runningVersion() async {
  const current = String.fromEnvironment('TILY_BUILD_VERSION');
  final parts = current.split('+');
  if (parts.length != 2) {
    throw const FormatException('Thiếu phiên bản bản dựng All in one.');
  }
  return TiLyVersion.parse(parts[0], build: int.parse(parts[1]));
}

Future<void> reloadWebApp() async {
  try {
    final registration = await browser.window.navigator.serviceWorker
        .getRegistration('/')
        .toDart
        .timeout(const Duration(seconds: 3));
    final worker =
        registration?.active ??
        registration?.waiting ??
        registration?.installing;
    final script = worker == null ? null : Uri.tryParse(worker.scriptURL);
    if (script?.path == '/flutter_service_worker.js') {
      await registration!.unregister().toDart.timeout(
        const Duration(seconds: 3),
      );
    }
  } catch (_) {
    // Service workers may be disabled by the browser.
  }
  final url = browser.window.location;
  url.replace(
    Uri.base
        .replace(
          queryParameters: {
            ...Uri.base.queryParameters,
            'tilyReload': DateTime.now().millisecondsSinceEpoch.toString(),
          },
        )
        .toString(),
  );
}
