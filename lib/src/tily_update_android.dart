import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as paths;
import 'package:path_provider/path_provider.dart';

import 'tily_update_feed.dart';
export 'tily_update_web_stub.dart' show reloadWebApp;

const _installer = MethodChannel('tily/update');

Future<TiLyVersion> runningVersion() async {
  final data = (await _installer.invokeMapMethod<String, Object>('version'))!;
  return TiLyVersion.parse(data['name'] as String, build: data['code'] as int);
}

Future<bool> installUpdate(TiLyRelease release) async =>
    (await _installer.invokeMethod<bool>(
      'install',
      release.version.toString(),
    )) ==
    true;

Future<void> grantUpdatePermission() =>
    _installer.invokeMethod<void>('permission');

Future<void> downloadUpdate(
  TiLyRelease release,
  void Function(double) onProgress,
) async {
  final directory = Directory(
    paths.join((await getTemporaryDirectory()).path, 'tily-updates'),
  );
  await directory.create(recursive: true);
  final target = File(paths.join(directory.path, 'all-in-one-update.apk'));
  final staged = File(paths.join(directory.path, 'all-in-one-update.part'));
  final client = http.Client();
  try {
    final response = await _fetch(client, release.apk!);
    final expected = release.size!;
    final size = response.contentLength;
    if (size != null && size != expected) {
      throw const FormatException('Kích thước tệp cập nhật không khớp.');
    }

    final output = await staged.open(mode: FileMode.write);
    var received = 0;
    final elapsed = Stopwatch()..start();
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        received += chunk.length;
        if (received > expected ||
            elapsed.elapsed > const Duration(minutes: 10)) {
          throw const FormatException('Tệp cập nhật vượt quá giới hạn tải.');
        }
        await output.writeFrom(chunk);
        onProgress(received / expected);
      }
    } finally {
      await output.close();
    }

    final digest = await sha256.bind(staged.openRead()).first;
    if (received != expected || digest.toString() != release.sha256) {
      throw const FormatException('Không xác minh được tệp cập nhật.');
    }
    if (await target.exists()) await target.delete();
    await staged.rename(target.path);
  } finally {
    client.close();
    if (await staged.exists()) await staged.delete();
  }
}

Future<http.StreamedResponse> _fetch(http.Client client, Uri source) async {
  const cdnHosts = {
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
  };
  var url = source;
  for (var redirects = 0; redirects < 4; redirects++) {
    final request = http.Request('GET', url)..followRedirects = false;
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 200) return response;
    final location = response.headers['location'];
    if (!const {301, 302, 303, 307, 308}.contains(response.statusCode) ||
        location == null) {
      break;
    }
    final next = url.resolve(location);
    if (next.scheme != 'https' ||
        !cdnHosts.contains(next.host) ||
        next.userInfo.isNotEmpty ||
        next.port != 443) {
      break;
    }
    await response.stream.drain<void>().timeout(const Duration(seconds: 10));
    url = next;
  }
  throw const FormatException('Máy chủ chưa trả về bản cập nhật All in one.');
}
