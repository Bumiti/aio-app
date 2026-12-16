import 'dart:convert';

import 'package:bumiti_expenses/src/tily_update_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'offers an update automatically and can check again from Settings',
    (tester) async {
      const channel = MethodChannel('tily/update');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'version');
        return {'name': '1.3.1', 'code': 6};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      var checks = 0;
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            const MaterialApp(
              home: TiLyUpdateGate(child: Scaffold(body: TiLyUpdateTile())),
            ),
          );
          await tester.pumpAndSettle();
          expect(checks, 1);
          expect(find.text('All in one 1.3.2 đã sẵn sàng.'), findsOneWidget);

          await tester.tap(find.text('Để sau'));
          await tester.pumpAndSettle();
          expect(find.text('All in one 1.3.2 đã sẵn sàng.'), findsNothing);

          await tester.tap(find.text('Kiểm tra cập nhật'));
          await tester.pumpAndSettle();
          expect(checks, 2);
          await tester.tap(find.text('Cập nhật'));
          await tester.pumpAndSettle();
          expect(find.text('Tải và cài'), findsOneWidget);
        },
        () => MockClient((request) async {
          checks++;
          expect(request.url.host, 'api.github.com');
          return http.Response(
            jsonEncode({
              'tag_name': 'v1.3.2',
              'draft': false,
              'prerelease': false,
              'assets': [
                {
                  'name': 'All-in-one-Android-1.3.2.apk',
                  'state': 'uploaded',
                  'size': 58000000,
                  'digest': 'sha256:${'a' * 64}',
                  'browser_download_url': 'https://github.com/Bumiti/aio-app/releases/download/v1.3.2/All-in-one-Android-1.3.2.apk',
                },
              ],
            }),
            200,
          );
        }),
      );
    },
  );
}
