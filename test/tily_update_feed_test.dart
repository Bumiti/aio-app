import 'dart:convert';

import 'package:bumiti_expenses/src/tily_update_feed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const installed = TiLyVersion(1, 3, 1, build: 6);
  final package = {
    'name': 'All-in-one-Android-1.12.0.apk',
    'state': 'uploaded',
    'size': 59000000,
    'digest': 'sha256:${'a' * 64}',
    'browser_download_url': 'https://github.com/Bumiti/aio-app/releases/download/v1.12.0/All-in-one-Android-1.12.0.apk',
  };

  TiLyUpdateFeed android({
    String tag = 'v1.12.0',
    bool prerelease = false,
    Map<String, dynamic>? asset,
  }) => TiLyUpdateFeed(
    MockClient((request) async {
      expect(
        request.url,
        Uri.parse(
          'https://api.github.com/repos/Bumiti/aio-app/releases/latest',
        ),
      );
      return http.Response(
        jsonEncode({
          'tag_name': tag,
          'draft': false,
          'prerelease': prerelease,
          'assets': [asset ?? package],
        }),
        200,
      );
    }),
  );

  test('checks stable APKs and compares numeric versions', () async {
    final result = await android().android(installed);
    expect(result?.version.toString(), '1.12.0');
    expect(result?.sha256, 'a' * 64);
    expect(result?.size, package['size']);
    expect(await android(tag: 'v1.3.1').android(installed), isNull);
    expect(await android(tag: 'v1.2.99').android(installed), isNull);
    expect(await android(prerelease: true).android(installed), isNull);
  });

  test('rejects unverified APKs and unrelated download URLs', () async {
    await expectLater(
      android(asset: {...package, 'digest': null}).android(installed),
      throwsFormatException,
    );
    await expectLater(
      android(
        asset: {
          ...package,
          'browser_download_url': 'https://example.test/file.apk',
        },
      ).android(installed),
      throwsFormatException,
    );
    expect(
      await android(asset: {...package, 'name': 'All-in-one-Web-1.12.0.tar.gz'})
          .android(installed),
      isNull,
    );
  });

  test('checks the deployed web version and accounts for rebuilds', () async {
    final origin = Uri.parse('https://tily.example.test/expenses?existing=1');
    final feed = TiLyUpdateFeed(
      MockClient((request) async {
        expect(request.url.host, origin.host);
        expect(request.url.path, '/version.json');
        expect(request.url.queryParameters.keys, ['check']);
        expect(request.headers['cache-control'], 'no-cache');
        return http.Response('{"version":"1.3.1","build_number":"7"}', 200);
      }),
    );
    expect((await feed.web(origin, installed))?.version.build, 7);
    expect(
      await feed.web(origin, const TiLyVersion(1, 3, 1, build: 7)),
      isNull,
    );
  });
}
