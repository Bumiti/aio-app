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
import 'package:shared_preferences/shared_preferences.dart';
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
  final counts = <String>[];
  @override
  Future<void> countFeature(String feature) async {
    counts.add(feature);
  }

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
    int deviceCalls = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('aio/usage'),
      (call) async {
        deviceCalls++;
        return {'device': 'Android test', 'country': 'VN'};
      },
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
    await user.start();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    user.open('clock');
    await tester.pumpAndSettle();
    expect(client.counts, isEmpty);
    expect(deviceCalls, 0);
    expect(client.sent, isEmpty);
    final preferences = SharedPreferencesAsync();
    const prefix = 'aio.usage.v1.https://example.invalid.';
    await preferences.setString('${prefix}old', 'off');
    final declined = _Client('old');
    final previous = sharing(declined);
    await previous.start();
    previous.open('home');
    await tester.pumpAndSettle();
    expect(declined.counts, isEmpty);
    expect(declined.sent, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
    final cancelled = user.settings(context);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await press('Chia sẻ chi tiết');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await cancelled;
    user.open('notes');
    await tester.pumpAndSettle();
    expect(client.sent, isEmpty);
    expect(deviceCalls, 0);
    final countOnly = user.settings(context);
    await tester.pumpAndSettle();
    await press('Chỉ đếm lượt mở');
    await press('Đồng ý chỉ đếm lượt mở');
    await countOnly;
    user.open('clock');
    await tester.pumpAndSettle();
    expect(client.counts, ['clock']);
    expect(deviceCalls, 0);
    final enable = user.settings(context);
    await tester.pumpAndSettle();
    await press('Chia sẻ chi tiết');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Đà Nẵng');
    await press('Đồng ý chia sẻ chi tiết');
    await enable;
    user.open('notes');
    await tester.pumpAndSettle();
    expect(client.sent.single['feature'], 'notes');
    expect(client.sent.single['region'], 'Đà Nẵng');
    expect(
      client.sent.single.keys,
      unorderedEquals(['consent', 'region', 'feature', 'device', 'country']),
    );
    final otherClient = _Client('another');
    final other = sharing(otherClient);
    await other.start();
    await tester.pumpAndSettle();
    expect(otherClient.sent, isEmpty);
    expect(otherClient.counts, isEmpty);
    expect(deviceCalls, 1);
    final returning = _Client('me');
    await sharing(returning).start();
    await tester.pumpAndSettle();
    expect(returning.sent.single['feature'], 'home');
    expect(returning.counts, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
    final revoke = user.settings(context);
    await tester.pumpAndSettle();
    await press('Tắt và xóa lịch sử dùng thử');
    await press('Xóa lịch sử');
    await revoke;
    user.open('home');
    await tester.pumpAndSettle();
    expect(client.deleted, isTrue);
    final reopened = sharing(client);
    await reopened.start();
    reopened.open('clock');
    await tester.pumpAndSettle();
    expect(client.counts, ['clock']);
    expect(client.sent, hasLength(1));
  });
}
