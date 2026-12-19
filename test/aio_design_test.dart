import 'package:bumiti_expenses/src/circle_space.dart';
import 'package:bumiti_expenses/src/friend_qr.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:bumiti_expenses/src/aio_home.dart';
import 'package:bumiti_expenses/src/app_preferences.dart';
import 'package:bumiti_expenses/src/expense.dart';
import 'package:bumiti_expenses/src/expense_categories.dart';
import 'package:bumiti_expenses/src/expense_form.dart';
import 'package:bumiti_expenses/src/expense_home.dart';
import 'package:bumiti_expenses/src/expense_settings.dart';
import 'package:bumiti_expenses/src/expense_store.dart';
import 'package:bumiti_expenses/src/tily_account.dart';
import 'package:bumiti_expenses/src/tily_admin.dart';
import 'package:bumiti_expenses/src/admin_monitor.dart';
import 'package:bumiti_expenses/src/usage_sharing.dart';
import 'package:bumiti_expenses/src/connections.dart';
import 'package:bumiti_expenses/src/email_access.dart';
import 'package:bumiti_expenses/src/day_tools.dart';
import 'package:bumiti_expenses/src/daily_page.dart';
import 'package:bumiti_expenses/src/water_reminders.dart';
import 'package:bumiti_expenses/src/activity_view.dart';
import 'package:bumiti_expenses/src/tily_file_store.dart';
import 'package:bumiti_expenses/src/tily_files_native.dart';
import 'package:bumiti_expenses/src/tily_music.dart';
import 'package:bumiti_expenses/src/tily_profile.dart';
import 'package:bumiti_expenses/src/tily_sign_in.dart';
import 'package:bumiti_expenses/src/tily_theme.dart';
import 'package:bumiti_expenses/src/tily_vault.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _RetryStore extends PreviewExpenseStore {
  _RetryStore() : super(seedSamples: false);
  bool fail = true;

  @override
  Future<List<Expense>> load() async {
    if (fail) throw const FormatException('Offline');
    return super.load();
  }
}

class _EmptyFiles extends TiLyFileStore {
  _EmptyFiles() : super(_account.user.id);

  @override
  Future<List<FileSystemEntity>> entries(List<String> folder) async => [];
}

class _Catalogue extends TiLyAccountClient {
  const _Catalogue();
  @override
  Future<Map<String, dynamic>> daily(
    String path, {
    String? circle,
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final today = dateKey(DateTime.now());
    if (path == 'water') {
      return {
        'today': today,
        'goal': 1800,
        'sharing': true,
        'glasses': [
          for (var i = 0; i < 3; i++)
            {'ml': 250, 'time': '${today}T0${4 - i}:15:00Z', 'id': '$i'},
        ],
        'history': [
          {'day': today, 'ml': 750},
        ],
        if (circle != null)
          'partner': {'name': 'An', 'total': 980, 'goal': 2000, 'id': 'other'},
      };
    }
    return {
      'cards': [
        for (final entry in [
          'Mua hoa tặng mẹ',
          'Cùng đi dạo sau bữa tối',
          'Quán bánh mới ở góc phố mở cửa từ 8 giờ. Cuối tuần mình ghé thử nhé!',
        ])
          {
            'text': entry,
            'day': entry.startsWith('Quán') ? null : today,
            'mine': entry.startsWith('Mua'),
            'author': 'An',
            'done': entry.startsWith('Mua'),
            'changed': today,
          },
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> youtubePreview(String id) async => {
    'title': 'Bài thử',
  };
  @override
  Future<void> downloadMedia(
    String format,
    String id,
    Future<void> Function(Stream<List<int>>) save,
  ) async {
    expect(id, 'T0sHaz4H9MQ');
    expect(format, 'mp3');
    throw const MediaRefusal('YouTube không cho máy chủ tải tệp này.');
  }

  @override
  Future<Map<String, dynamic>> space(String circle) async {
    final id = _account.user.id;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return {
      'members': {id: 'Minh', 'other': 'An'},
      'anniversary': '2025-02-14',
      'plans': [
        {
          'id': '1',
          'creator': id,
          'title': 'Ăn tối cùng nhau',
          'day': today,
          'done': false,
        },
        {
          'id': '2',
          'creator': 'other',
          'title': 'Mua vé xem phim',
          'day': today,
          'done': true,
        },
      ],
      'trips': [
        {
          'id': 't',
          'title': 'Đà Lạt',
          'day': today,
          'creator': id,
          'items': [
            {
              'id': 'b',
              'day': today,
              'creator': id,
              'title': 'Vé xe',
              'note': 'Chuyến chiều',
              'amount': 560000,
              'payer': id,
              'paidBy': 'Minh',
              'participants': [id, 'other'],
              'names': ['Minh', 'An'],
            },
          ],
        },
      ],
      'letters': [
        {
          'id': 'm',
          'sender': 'other',
          'recipient': id,
          'arrival': '2026-01-10T07:15:00Z',
          'body': 'Chào bạn!',
        },
      ],
    };
  }

  @override
  Future<List<dynamic>> circles() async => [
    {
      'id': 'pair',
      'name': 'Kế hoạch tháng',
      'creator': 'An',
      'unread': 1,
      'kind': 'couple',
      'owner': false,
      'accepted': true,
      'expenses': true,
      'all': false,
      'notes': false,
      'members': [
        {'name': 'An', 'accepted': true, 'sharing': false},
        {'name': 'Minh', 'accepted': true, 'sharing': true},
      ],
    },
  ];
  @override
  Future<Map<String, dynamic>> activity() async => {
    'users': [
      {'username': 'Minh', 'at': '2026-12-18T12:00:00', 'online': true},
    ],
    'logs': [
      {
        'route': '/api/expenses',
        'username': 'Minh',
        'at': '2026-12-18T12:00:00',
        'status': 200,
        'method': 'GET',
        'ms': 42,
      },
    ],
  };
  @override
  Future<Map<String, dynamic>> usageSummary(int days) async => {
    'counts': {'expenses': 8, 'calendar': 4},
    'users': [
      {
        'id': 'first',
        'username': 'Minh',
        'at': '2026-12-19T15:30:00',
        'visits': 24,
        'unique': 4,
      },
      {
        'id': 'second',
        'username': 'An',
        'at': '2026-12-19T13:20:00',
        'visits': 12,
        'unique': 2,
      },
      {'id': 'third', 'username': 'Lan', 'at': null, 'visits': 0, 'unique': 0},
    ],
    'features': [
      {
        'feature': 'expenses',
        'visits': 19,
        'unique': 2,
        'at': '2026-12-19T15:30:00',
      },
      {
        'feature': 'water',
        'visits': 11,
        'unique': 2,
        'at': '2026-12-19T13:20:00',
      },
      {
        'feature': 'clock',
        'visits': 4,
        'unique': 1,
        'at': '2026-12-19T12:40:00',
      },
      {
        'feature': 'notes',
        'visits': 2,
        'unique': 1,
        'at': '2026-12-18T18:00:00',
      },
    ],
  };
  @override
  Future<Map<String, dynamic>> usageHistory(
    int days, {
    String? user,
    String? feature,
    int? before,
  }) async => {
    'events': [
      for (final id in [3, 2, 1])
        {
          'id': id,
          'at': '2026-12-19T15:0$id:00',
          'username': 'Minh',
          'feature': feature ?? ['clock', 'water', 'expenses'][id - 1],
          'device': 'Điện thoại thử nghiệm · Android 15',
          'country': 'VN',
          'region': 'Đà Nẵng',
          'ip': '192.0.2.42',
        },
    ],
    'more': false,
  };
  @override
  Future<List<TiLyUser>> users() async => [
    _admin.user,
    _account.user,
    const TiLyUser('mock', 'LyLy', 'member', true),
    const TiLyUser('sample', 'Guest', 'guest', false),
  ];
  @override
  Future<List<ExpenseCategory>> categories() async => [];
}

const _admin = TiLySession(
  TiLyUser('00000000-0000-0000-0000-000000000001', 'Admin', 'admin', true),
  _Catalogue(),
);
const _account = TiLySession(
  TiLyUser('00000000-0000-0000-0000-000000000002', 'Minh', 'member', true),
  _Catalogue(),
);

Future<void> _fonts() async {
  final type = FontLoader(AioStyle.font);
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    type.addFont(rootBundle.load('assets/fonts/BeVietnamPro-$weight.ttf'));
  }
  await type.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);
  testWidgets(
    'Guest adds a private expense from Home and can recover a failed refresh',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _RetryStore();
      final prefs = AppPreferences();
      addTearDown(prefs.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: tilyTheme(tilyDefaultAccent, Brightness.light),
          home: AioHome(
            store: store,
            account: const TiLySession(
              TiLyUser('guest', 'Guest', 'guest', true),
              _Catalogue(),
            ),
            preferences: prefs,
            onSignOut: () async {},
            onProfileSaved: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chưa tải được chi tiêu'), findsOneWidget);
      expect(find.text(vnd(0)), findsNothing);
      store.fail = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text(vnd(0)), findsOneWidget);
      await tester.tap(find.text('Thêm khoản chi'));
      await tester.pumpAndSettle();
      expect(find.text('Sổ chi tiêu'), findsNothing);
      expect(find.text('Chi chung'), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('amount')), '25,5');
      await tester.enterText(find.byKey(const ValueKey('title')), 'Ăn trưa');
      await tester.tap(find.byKey(const ValueKey('category')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ăn uống bên ngoài').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lưu khoản chi'));
      await tester.tap(find.text('Lưu khoản chi'));
      await tester.pumpAndSettle();
      expect((await store.load()).single.shared, isFalse);
      expect(find.text(vnd(25500)), findsWidgets);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Ăn trưa'), findsNothing);
      expect(find.text('Chi gần đây'), findsNothing);
      await tester.ensureVisible(find.text('Chi tiêu'));
      await tester.tap(find.text('Chi tiêu'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Ăn trưa'),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Ăn trưa'));
      await tester.pumpAndSettle();
      expect(find.text('Sửa khoản chi'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      store.fail = true;
      await tester.tap(find.byTooltip('Làm mới chi tiêu'));
      await tester.pumpAndSettle();
      expect(find.text('Đang hiển thị dữ liệu cũ'), findsOneWidget);
      expect(find.text(vnd(25500)), findsWidgets);
      store.fail = false;
      await tester.ensureVisible(find.text('Đang hiển thị dữ liệu cũ'));
      await tester.tap(find.text('Đang hiển thị dữ liệu cũ'));
      await tester.pumpAndSettle();
      expect(find.text('Đang hiển thị dữ liệu cũ'), findsNothing);
    },
  );
  test('Contrast of text on actions and expense filters across accents', () {
    double ratio(Color a, Color b) {
      final r = (a.computeLuminance() + .05) / (b.computeLuminance() + .05);
      return r < 1 ? 1 / r : r;
    }

    for (final accent in tilyPalette) {
      for (final mode in Brightness.values) {
        final theme = tilyTheme(accent, mode);
        final c = theme.colorScheme;
        final chip = theme.chipTheme;
        expect(ratio(c.primary, c.onPrimary), greaterThanOrEqualTo(4.5));
        expect(ratio(c.primary, c.surface), greaterThanOrEqualTo(4.5));
        expect(
          ratio(chip.labelStyle!.color!, chip.backgroundColor!),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ratio(chip.secondaryLabelStyle!.color!, chip.secondarySelectedColor!),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
  });
  for (final mode in ['light', 'dark', 'compact']) {
    testWidgets('All in one · $mode · screens with Vietnamese fonts', (
      tester,
    ) async {
      final compact = mode == 'compact';
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = compact
          ? const Size(320, 640)
          : const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final oldPlatform = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = oldPlatform);
      final prefs = AppPreferences();
      addTearDown(prefs.dispose);
      final store = PreviewExpenseStore(seedSamples: false);
      final day = DateUtils.dateOnly(DateTime.now());
      for (final item in [
        ('Mua đồ siêu thị', 326000, ExpenseCategory.groceries),
        ('Cà phê sáng', 35000, ExpenseCategory.coffee),
        ('Ăn trưa', 85000, ExpenseCategory.food),
      ]) {
        await store.save(
          Expense(
            date: day,
            title: item.$1,
            amountVnd: item.$2,
            category: item.$3,
            shared: item.$2 > 100000,
          ),
        );
      }
      final key = GlobalKey();
      Future<void> capture(String name) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: name);
        if (!const bool.fromEnvironment('AIO_PREVIEW')) return;
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final picture = await boundary.toImage();
          final png = await picture.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/ui-preview/$name-$mode.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png!.buffer.asUint8List());
          picture.dispose();
        });
      }

      Future<void> show(String name, Widget page) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              key: ValueKey(name),
              debugShowCheckedModeBanner: false,
              theme: tilyTheme(
                tilyDefaultAccent,
                mode == 'dark' ? Brightness.dark : Brightness.light,
              ),
              locale: const Locale('vi', 'VN'),
              supportedLocales: const [Locale('vi', 'VN')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(compact ? 1.5 : 1),
                  disableAnimations: compact,
                ),
                child: child!,
              ),
              home: page,
            ),
          ),
        );
        await capture(name);
      }

      await show(
        'home',
        AioHome(
          store: store,
          account: _account,
          preferences: prefs,
          onSignOut: () async {},
          onProfileSaved: (_) {},
        ),
      );
      expect(find.text(vnd(446000)), findsOneWidget);
      expect(find.text('Chi gần đây'), findsNothing);
      expect(find.byType(WeatherPanel), findsNothing);
      expect(find.byTooltip('Đăng xuất'), findsNothing);
      expect(find.byTooltip('Cài đặt'), findsNothing);
      await tester.tap(find.byTooltip('Thêm liên kết'));
      await capture('link-menu');
      expect(find.text('Quét QR'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sắp xếp'));
      await capture('shortcuts');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Thông báo'));
      await capture('notices');
      await tester.tap(find.text('1 thư chưa đọc'));
      await tester.pumpAndSettle();
      expect(find.text('Từ An'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ẩn số tiền'));
      await tester.pumpAndSettle();
      expect(find.text(vnd(446000)), findsNothing);
      expect(find.text('Ăn trưa'), findsNothing);
      await tester.tap(find.text('Tìm kiếm'));
      await capture('search');
      await tester.enterText(find.byType(TextField), 'nhac');
      await tester.pumpAndSettle();
      expect(find.text('Nhạc và video'), findsOneWidget);
      expect(find.text('Chi tiêu'), findsNothing);
      await tester.tap(find.text('Cá nhân'));
      await capture('personal');
      expect(find.text('Quản trị'), findsNothing);
      await tester.ensureVisible(find.text('Đăng xuất'));
      await tester.tap(find.text('Đăng xuất'));
      await capture('signout');
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      final open = find.text('Chi tiêu');
      await tester.ensureVisible(open);
      await tester.tap(open);
      await capture('expenses');
      expect(find.byType(ExpenseHome), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.tap(find.byTooltip('Tìm và lọc khoản chi'));
      await tester.pumpAndSettle();
      if (find
          .byKey(const ValueKey('filter-food'))
          .hitTestable()
          .evaluate()
          .isEmpty) {
        await tester.ensureVisible(find.byKey(const ValueKey('filter-food')));
      }
      await tester.tap(find.byKey(const ValueKey('filter-food')));
      await tester.pumpAndSettle();
      await capture('filter');
      await tester.tap(find.text('Áp dụng'));
      await capture('filtered');
      expect(find.text('Tổng sau lọc'), findsOneWidget);
      expect(find.text(vnd(85000)), findsWidgets);
      expect(find.text('Cà phê sáng'), findsNothing);
      await tester.tap(find.text('Lịch'));
      await capture('calendar');
      await tester.ensureVisible(find.byTooltip('Thu về tuần'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Thu về tuần'));
      await capture('week');
      expect(find.byTooltip('Tuần sau'), findsOneWidget);
      final lunarButton = find.textContaining('Âm ');
      await tester.ensureVisible(lunarButton.first);
      await tester.pumpAndSettle();
      await tester.tap(lunarButton.first);
      await capture('lunar');
      await tester.tap(find.byTooltip('Tháng âm sau'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tháng âm trước'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(6, 6));
      await tester.pumpAndSettle();
      await show(
        'add',
        ExpenseForm(
          onSave: store.save,
          cloud: true,
          personalBook: true,
          canShare: true,
        ),
      );
      await tester.enterText(find.byKey(const ValueKey('amount')), '25,5');
      await tester.enterText(find.byKey(const ValueKey('title')), 'Ăn trưa');
      await capture('amount');
      expect(find.text('Sẽ ghi 25.500 ₫'), findsOneWidget);
      await show(
        'settings',
        Scaffold(
          appBar: AppBar(title: const Text('Cài đặt')),
          body: ExpenseSettings(
            account: _account,
            preferences: prefs,
            onRemoveSamples: null,
            showTools: false,
            onSignOut: () async {},
            categories: ExpenseCategory.values,
            onCategoriesChanged: (_) {},
          ),
        ),
      );
      await show(
        'categories',
        ExpenseCategories(
          initial: ExpenseCategory.values,
          client: _account.client,
          onChanged: (_) {},
        ),
      );
      await show('profile', TiLyProfile(session: _account, onSaved: (_) {}));
      await show('vault', const TiLyVault(session: _account));
      await show('admin', const TiLyAdmin(session: _admin));
      await show(
        'monitor',
        AdminMonitor(
          session: _admin,
          preferences: prefs,
          onSignOut: () async {},
        ),
      );
      expect(find.text('Home'), findsNothing);
      await tester.tap(find.text('Tính năng'));
      await capture('feature-stats');
      expect(find.text('48 lượt mở · 7 ngày qua'), findsOneWidget);
      await tester.ensureVisible(find.text('Chi tiêu'));
      await tester.tap(find.text('Chi tiêu'));
      await capture('history');
      expect(find.text('Đà Nẵng · VN'), findsWidgets);
      expect(find.text('192.0.2.42'), findsNothing);
      expect(find.text('Địa chỉ IP'), findsNothing);
      await show('sharing', const UsagePolicyPage(mode: UsageMode.off));
      await show('activity', const ActivityView(_Catalogue()));
      await tester.tap(find.text('Log API'));
      await capture('api');
      await show('register', const EmailAccess(_Catalogue(), 'register'));
      await show('connections', const Connections(_account));
      await tester.tap(find.text('1 thư chưa đọc'));
      await tester.pumpAndSettle();
      expect(find.text('Từ An'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await show('friend-qr', const FriendQr('Minh'));
      final reminders = WaterReminders(_account.user.id, () {});
      await show(
        'couple',
        CircleSpace(_account, const {
          'id': 'pair',
          'kind': 'couple',
          'name': 'Minh và An',
        }, reminders: reminders),
      );
      await tester.scrollUntilVisible(
        find.text('Uống nước'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Uống nước'));
      await capture('pair-water');
      await tester.scrollUntilVisible(
        find.text('Chia sẻ với An'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Chia sẻ với An'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Thư tay'));
      await tester.pumpAndSettle();
      await capture('letters');
      await show(
        'water',
        DailyPage(_account, DailyKind.water, reminders: reminders),
      );
      expect(find.text('750 ml'), findsWidgets);
      await tester.ensureVisible(find.text('Nhắc uống nước'));
      await tester.tap(find.text('Nhắc uống nước'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await capture('water-settings');
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      reminders.dispose();
      for (final kind in [DailyKind.notes, DailyKind.tasks]) {
        await show(
          kind.name,
          DailyPage(
            _account,
            kind,
            circle: const {'id': 'pair', 'name': 'Minh và An'},
          ),
        );
      }
      await show(
        'trips',
        const CircleSpace(_account, {
          'id': 'group',
          'kind': 'group',
          'name': 'Nhóm bạn',
        }),
      );
      await tester.tap(find.text('Đà Lạt'));
      await capture('split');
      final clock = DayState('fixture', () {});
      clock.now = DateTime(2026, 12, 18, 14, 15);
      clock.report = {
        'source': 'Open-Meteo',
        'link': 'https://open-meteo.com',
        'city': 'Quận 2',
        'text': 'Nhiều mây',
        'temp': 31,
        'feels': 33,
        'wind': 12,
        'humidity': 70,
        'hourly': [
          for (int i = 0; i < 12; i++)
            {
              'time': clock.now.add(Duration(hours: i)).toIso8601String(),
              'temp': 31 - i ~/ 2,
              'text': i == 2 ? 'Mưa' : 'Nhiều mây',
              'rain': i == 2 ? 80 : 10,
            },
        ],
        'daily': [
          for (int i = 0; i < 5; i++)
            {
              'time': clock.now.add(Duration(days: i)).toIso8601String(),
              'high': 32,
              'low': 24,
              'text': 'Nhiều mây',
            },
        ],
      };
      await show('clock', ClockPage(clock));
      await show('weather', WeatherPage(clock));
      await show('forecast', WeatherDetails(clock.report!));
      clock.dispose();
      await show('music', const TiLyMusic(session: _account));
      await tester.tap(find.text('Tải MP3 / MP4'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'https://www.youtube.com/watch?v=T0sHaz4H9MQ&list=RDT0sHaz4H9MQ&start_radio=1',
      );
      await tester.tap(find.text('Tải'));
      await capture('media-error');
      expect(find.text('Mở YouTube'), findsOneWidget);
      expect(find.text('Nhập tệp có sẵn'), findsOneWidget);
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(find.text('Đã lưu tệp vào máy.'), findsNothing);
      await show('files', TiLyFiles(user: _account.user, store: _EmptyFiles()));
      final screen = tester.element(find.byType(TiLyFiles));
      await tester.runAsync(
        () => precacheImage(const AssetImage('assets/tily-logo.png'), screen),
      );
      await show('login', TiLySignIn(onSignIn: (_, _) async {}));
      final policy = find.text('Chính sách dữ liệu dùng thử');
      await tester.ensureVisible(policy);
      await tester.pumpAndSettle();
      await tester.tap(policy);
      await capture('usage-policy');
      expect(find.textContaining('cải thiện phần mềm'), findsOneWidget);
      expect(find.text('Đồng ý chia sẻ chi tiết'), findsNothing);
      expect(find.text('Lưu và tắt thống kê'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      if (compact) {
        await tester.enterText(find.byType(TextFormField).first, 'demo');
        tester.view.viewInsets = const FakeViewPadding(bottom: 290);
        addTearDown(tester.view.resetViewInsets);
        await tester.ensureVisible(find.text('Đăng nhập'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
}
