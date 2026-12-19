import 'package:bumiti_expenses/src/tily_admin.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:bumiti_expenses/src/aio_home.dart';
import 'package:bumiti_expenses/src/app_preferences.dart';
import 'package:bumiti_expenses/src/expense.dart';
import 'package:bumiti_expenses/src/expense_home.dart';
import 'package:bumiti_expenses/src/expense_store.dart';
import 'package:bumiti_expenses/src/friend_qr.dart';
import 'package:bumiti_expenses/src/tily_sign_in.dart';
import 'package:bumiti_expenses/src/tily_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'nine shortcuts can be reordered, replaced, saved and reset per account',
    (tester) async {
      final old = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = old);
      final prefs = AppPreferences();
      addTearDown(prefs.dispose);
      final store = PreviewExpenseStore(seedSamples: false);
      Future<void> home(String id) async {
        await tester.pumpWidget(
          MaterialApp(
            home: AioHome(
              store: store,
              preferences: prefs,
              account: TiLySession(
                TiLyUser(id, id, 'member', true),
                const _CatalogueClient(),
              ),
              onSignOut: () async {},
              onProfileSaved: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await home('An');
      await tap(find.text('Sắp xếp'));
      await tester.timedDrag(
        find.byTooltip('Di chuyển Chi tiêu'),
        const Offset(0, 82),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Lịch')).dy,
        lessThan(tester.getTopLeft(find.text('Chi tiêu')).dy),
      );
      await tap(find.text('Chi tiêu'));
      await tap(find.text('Ghi chú'));
      await tap(find.text('Lưu bố cục'));
      expect(find.text('Ghi chú'), findsOneWidget);
      expect(find.text('Chi tiêu'), findsNothing);
      await home('Bình');
      expect(find.text('Ghi chú'), findsNothing);
      await home('An');
      expect(find.text('Ghi chú'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Lịch')).dx,
        lessThan(tester.getTopLeft(find.text('Ghi chú')).dx),
      );
      await tap(find.text('Sắp xếp'));
      await tap(find.byTooltip('Khôi phục mặc định'));
      await tap(find.text('Lưu bố cục'));
      expect(find.text('Chi tiêu'), findsOneWidget);
      expect(find.text('Ghi chú'), findsNothing);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final size in const [
        Size(640, 320),
        Size(320, 568),
        Size(390, 844),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(find.text('Đồng hồ').hitTestable(), findsOneWidget);
        expect(find.byType(Scrollable), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );
  test(
    'Only a current admin can override and restore the default server',
    () async {
      final old = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = old);
      const legacy = 'https://old.example';
      await SharedPreferencesAsync().setString('tily.server', legacy);
      FlutterSecureStorage.setMockInitialValues({
        'bumiti.connection': legacy,
        'tily.account': const TiLyAccountClient(
          url: legacy,
          token: 'temporary',
        ).toStorage(),
      });
      addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
      Future<AppPreferences> reload() async {
        final prefs = AppPreferences();
        addTearDown(prefs.dispose);
        await prefs.load();
        return prefs;
      }

      final prefs = await reload();
      expect(prefs.server, AppPreferences.defaultServer);
      expect(await prefs.storedClient(), isNull);
      const admin = TiLyUser('a', 'a', 'admin', true);
      const verified = TiLySession(admin, _RoleClient(admin));
      const custom = 'https://new.example';
      await http.runWithClient(
        () => prefs.setAdminServer(verified, custom),
        () => MockClient((request) async {
          expect(request.url.toString(), '$custom/health');
          expect(request.followRedirects, isFalse);
          expect(request.headers.containsKey('authorization'), isFalse);
          return http.Response('{"status":"ok"}', 200);
        }),
      );
      final reopened = await reload();
      expect(reopened.server, custom);
      const revoked = TiLySession(
        admin,
        _RoleClient(TiLyUser('a', 'a', 'member', true)),
      );
      await expectLater(
        reopened.setAdminServer(revoked, AppPreferences.defaultServer),
        throwsA(isA<TiLyAccountError>()),
      );
      expect((await reload()).server, custom);
      await reopened.setAdminServer(verified, AppPreferences.defaultServer);
      expect((await reload()).server, AppPreferences.defaultServer);
    },
  );

  test('Members and guests cannot change the device server', () async {
    final prefs = AppPreferences();
    addTearDown(prefs.dispose);
    for (final role in ['member', 'guest']) {
      final session = TiLySession(
        TiLyUser('user', 'user', role, true),
        const _CatalogueClient(),
      );
      await expectLater(
        prefs.setAdminServer(session, AppPreferences.defaultServer),
        throwsA(isA<TiLyAccountError>()),
      );
    }
    expect(prefs.server, AppPreferences.defaultServer);
  });
  testWidgets('Home fits the tool grid and supports search on a 320px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final preferences = AppPreferences();
    addTearDown(preferences.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.5)),
          child: child!,
        ),
        home: AioHome(
          store: PreviewExpenseStore(seedSamples: false),
          account: const TiLySession(
            TiLyUser('demo', 'LyLy', 'member', true),
            _CatalogueClient(),
          ),
          preferences: preferences,
          onSignOut: () async {},
          onProfileSaved: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Xin chào'), findsOneWidget);
    expect(find.text('Nhạc và video'), findsOneWidget);
    expect(find.text('Quản trị'), findsNothing);
    for (final item in ['Thêm liên kết', 'Thông báo']) {
      expect(find.byTooltip(item), findsOneWidget);
    }
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(find.text('Quét QR'), findsNothing);
    expect(find.byType(Scrollable), findsNothing);
    for (final item in ['Mã QR của tôi', 'Quét QR']) {
      await tester.tap(find.byTooltip('Thêm liên kết'));
      await tester.pumpAndSettle();
      expect(find.text('Quản lý liên kết').hitTestable(), findsOneWidget);
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FriendQr>(find.byType(FriendQr)).scan,
        item == 'Quét QR',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(
      find
          .byType(InkWell)
          .evaluate()
          .where((e) => e.widget.key.toString().contains('home-')),
      hasLength(9),
    );
    for (final tool in ['Đồng hồ', 'Thời tiết']) {
      await tester.ensureVisible(find.text(tool));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tool));
      await tester.pumpAndSettle();
      expect(
        find.text('Báo thức'),
        tool == 'Đồng hồ' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Địa điểm'),
        tool == 'Thời tiết' ? findsOneWidget : findsNothing,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Tìm kiếm'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nhạc');
    await tester.pumpAndSettle();
    expect(find.text('Nhạc và video'), findsOneWidget);
    expect(find.text('Chi tiêu'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'server settings only appear after admin sign-in and fit a 320px phone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: TiLySignIn(
            initialUrl: 'https://preview.example',
            onSignIn: (_, _) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cài đặt máy chủ'), findsNothing);
      final prefs = _ServerPreferences();
      addTearDown(prefs.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: TiLyAdmin(
            session: const TiLySession(
              TiLyUser('demo', 'Admin', 'admin', true),
              _CatalogueClient(),
            ),
            preferences: prefs,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final configure = find.byTooltip('Cài đặt máy chủ');
      await tester.tap(configure);
      await tester.pumpAndSettle();
      final address = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      final apply = find.text('Áp dụng');

      tester.view.viewInsets = const FakeViewPadding(bottom: 270);
      await tester.pumpAndSettle();
      await tester.enterText(address, 'ftp://preview.example');
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(find.textContaining('Nhập địa chỉ HTTPS'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(address);
      await tester.enterText(address, 'https://another.example');
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.ensureVisible(configure);
      await tester.tap(configure);
      await tester.pumpAndSettle();
      expect(find.text('https://another.example'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the expense list and calendar fit a 320px phone with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = PreviewExpenseStore(seedSamples: false);
      final now = DateTime.now();
      await store.save(
        Expense(
          date: DateTime(now.year, now.month),
          title: 'Khoản chi có tên dài trên điện thoại',
          amountVnd: 9876543210,
          category: ExpenseCategory.shopping,
          shared: true,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: ExpenseHome(store: store),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Lịch'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Hôm nay'), findsOneWidget);
    },
  );
}

class _RoleClient extends TiLyAccountClient {
  const _RoleClient(this.current);
  final TiLyUser current;
  @override
  Future<TiLyUser> me() async => current;
}

class _CatalogueClient extends TiLyAccountClient {
  const _CatalogueClient();

  @override
  Future<List<TiLyUser>> users() async => [];
  @override
  Future<List<ExpenseCategory>> categories() async => [];
}

class _ServerPreferences extends AppPreferences {
  String? saved;
  @override
  String get server => saved ?? super.server;
  @override
  Future<void> setAdminServer(TiLySession session, String input) async {
    saved = input;
  }
}
