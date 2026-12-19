import 'package:bumiti_expenses/src/aio_home.dart';
import 'package:bumiti_expenses/src/app_preferences.dart';
import 'package:bumiti_expenses/src/tily_account.dart';
import 'package:bumiti_expenses/src/tily_session_home.dart';
import 'package:bumiti_expenses/src/usage_sharing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _SessionSettings extends AppPreferences {
  @override
  Future<TiLyAccountClient?> storedClient() async => _Client('admin');
}

class _Client extends TiLyAccountClient {
  _Client(String id)
    : super(url: 'https://example.invalid', token: 'sample', expectedUser: id);
  final sent = <Map<String, dynamic>>[];
  bool deleted = false;
  @override
  Future<TiLyUser> me() async =>
      const TiLyUser('admin', 'Admin', 'admin', true);
  @override
  Future<void> reportUsage(Map<String, dynamic> visit) async {
    sent.add(visit);
  }

  @override
  Future<void> deleteUsage() async {
    deleted = true;
  }
}

void main() {
  testWidgets(
    'Admin restores directly into monitor without a ledger or user tools',
    (tester) async {
      final requests = <String>[];
      final settings = _SessionSettings();
      addTearDown(settings.dispose);
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MaterialApp(home: TiLySessionHome(preferences: settings)),
          );
          await tester.pumpAndSettle();
          expect(find.byType(AioHome), findsNothing);
          expect(find.text('Giám sát'), findsOneWidget);
          expect(find.text('Thêm khoản chi'), findsNothing);
          expect(find.text('Người dùng'), findsOneWidget);
          expect(requests, ['/api/account/admin/usage?days=7']);
          await tester.tap(find.text('7 ngày'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('30 ngày').last);
          await tester.pumpAndSettle();
          expect(requests.last, endsWith('days=30'));
          await tester.tap(find.byTooltip('Quản trị'));
          await tester.pumpAndSettle();
          expect(find.text('Quản trị tài khoản'), findsOneWidget);
          expect(find.text('Đăng xuất'), findsOneWidget);
        },
        () => MockClient((req) async {
          requests.add('${req.url.path}?${req.url.query}');
          return http.Response('{"users":[],"features":[]}', 200);
        }),
      );
    },
  );
  testWidgets('Usage reporting is optional, scoped and reversible', (
    tester,
  ) async {
    final old = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = old);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Client('me');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('aio/usage'),
      (call) async => {'device': 'Android test', 'country': 'VN'},
    );
    UsageSharing sharing(_Client c) => UsageSharing(
      TiLySession(TiLyUser(c.expectedUser!, 'Test', 'member', true), c),
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('Test'))),
    );
    final context = tester.element(find.text('Test'));
    Future<void> press(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    final user = sharing(client);
    final initial = user.start(context);
    await tester.pumpAndSettle();
    await press('Không chia sẻ');
    await initial;
    user.open('clock');
    await tester.pumpAndSettle();
    expect(client.sent, isEmpty);
    final enable = user.settings(context);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Đà Nẵng');
    await press('Đồng ý chia sẻ');
    await enable;
    user.open('notes');
    await tester.pumpAndSettle();
    expect(client.sent.single['feature'], 'notes');
    expect(client.sent.single['region'], 'Đà Nẵng');
    expect(
      client.sent.single.keys,
      unorderedEquals(['consent', 'region', 'feature', 'device', 'country']),
    );
    final other = sharing(_Client('another'));
    final offer = other.start(context);
    await tester.pumpAndSettle();
    expect(find.text('Đà Nẵng'), findsNothing);
    await press('Không chia sẻ');
    await offer;
    final revoke = user.settings(context);
    await tester.pumpAndSettle();
    await press('Tắt và xóa lịch sử dùng thử');
    await press('Xóa lịch sử');
    await revoke;
    user.open('home');
    await tester.pumpAndSettle();
    expect(client.deleted, isTrue);
    expect(client.sent, hasLength(1));
  });
}
