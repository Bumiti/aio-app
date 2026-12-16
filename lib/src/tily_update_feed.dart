import 'dart:convert';

import 'package:http/http.dart' as http;

class TiLyVersion implements Comparable<TiLyVersion> {
  const TiLyVersion(this.major, this.minor, this.patch, {this.build = 0});

  factory TiLyVersion.parse(String version, {int build = 0}) {
    final match = RegExp(r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$')
        .firstMatch(version);
    if (match == null) {
      throw const FormatException('Phiên bản All in one không hợp lệ.');
    }
    return TiLyVersion(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
      build: build,
    );
  }

  final int major;
  final int minor;
  final int patch;
  final int build;

  @override
  int compareTo(TiLyVersion other) {
    final parts = [major, minor, patch, build];
    final expected = [other.major, other.minor, other.patch, other.build];
    for (var i = 0; i < parts.length; i++) {
      final order = parts[i].compareTo(expected[i]);
      if (order != 0) return order;
    }
    return 0;
  }

  @override
  String toString() => '$major.$minor.$patch';
}

class TiLyRelease {
  const TiLyRelease(this.version, {this.apk, this.sha256, this.size});

  final TiLyVersion version;
  final Uri? apk;
  final String? sha256;
  final int? size;
}

class TiLyUpdateFeed {
  const TiLyUpdateFeed(this.client);

  static const _githubRepo = 'Bumiti/aio-app';
  static const maxApkSize = 150 * 1024 * 1024;
  final http.Client client;

  Future<TiLyRelease?> android(TiLyVersion installed) async {
    final uri = Uri.https(
      'api.github.com',
      '/repos/$_githubRepo/releases/latest',
    );
    final response = await client
        .get(uri, headers: {'Accept': 'application/vnd.github+json'})
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 404) return null;
    final release = _read(response);
    if (release['draft'] != false || release['prerelease'] != false) {
      return null;
    }
    final tag = release['tag_name'];
    if (tag is! String || !tag.startsWith('v')) return null;
    final version = TiLyVersion.parse(tag.substring(1));
    if (version.compareTo(
          TiLyVersion(installed.major, installed.minor, installed.patch),
        ) <=
        0) {
      return null;
    }
    final name = 'All-in-one-Android-$version.apk';
    final expected = Uri.https(
      'github.com',
      '/$_githubRepo/releases/download/$tag/$name',
    );
    final assets = release['assets'] as List<dynamic>;
    for (final asset in assets.whereType<Map<String, dynamic>>()) {
      if (asset['name'] != name || asset['state'] != 'uploaded') continue;
      final size = asset['size'];
      final digest = asset['digest'];
      if (asset['browser_download_url'] != expected.toString() ||
          size is! int ||
          size <= 0 ||
          size > maxApkSize ||
          digest is! String ||
          !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest)) {
        throw const FormatException('Gói cập nhật thiếu thông tin xác minh.');
      }
      return TiLyRelease(
        version,
        apk: expected,
        sha256: digest.substring(7),
        size: size,
      );
    }
    return null;
  }

  Future<TiLyRelease?> web(Uri origin, TiLyVersion installed) async {
    final uri = origin.replace(
      path: '/version.json',
      fragment: '',
      queryParameters: {
        'check': DateTime.now().millisecondsSinceEpoch.toString(),
      },
    );
    final data = _read(
      await client
          .get(uri, headers: {'Cache-Control': 'no-cache'})
          .timeout(const Duration(seconds: 12)),
    );
    final next = TiLyVersion.parse(
      data['version'] as String,
      build: int.parse(data['build_number'].toString()),
    );
    return next.compareTo(installed) > 0 ? TiLyRelease(next) : null;
  }

  Map<String, dynamic> _read(http.Response response) {
    if (response.statusCode != 200) {
      throw const FormatException('Chưa kiểm tra được phiên bản All in one.');
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }
}
