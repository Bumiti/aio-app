import 'package:bumiti_expenses/src/aio_home.dart';
import 'package:bumiti_expenses/src/app_preferences.dart';
import 'package:bumiti_expenses/src/expense.dart';
import 'package:bumiti_expenses/src/expense_home.dart';
import 'package:bumiti_expenses/src/expense_store.dart';
import 'package:bumiti_expenses/src/tily_sign_in.dart';
import 'package:bumiti_expenses/src/tily_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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
    for (final item in ['Thêm liên kết', 'Thông báo', 'Cài đặt', 'Đăng xuất']) {
      expect(find.byTooltip(item), findsOneWidget);
    }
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
    'server settings fit a 320px phone with keyboard and large text',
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

      final configure = find.text('Cài đặt máy chủ');
      await tester.ensureVisible(configure);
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

class _CatalogueClient extends TiLyAccountClient {
  const _CatalogueClient();

  @override
  Future<List<ExpenseCategory>> categories() async => [];
}
