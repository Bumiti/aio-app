import 'dart:async';

import 'package:bumiti_expenses/main.dart';
import 'package:bumiti_expenses/src/aio_home.dart';
import 'package:bumiti_expenses/src/app_preferences.dart';
import 'package:bumiti_expenses/src/expense.dart';
import 'package:bumiti_expenses/src/expense_calendar.dart';
import 'package:bumiti_expenses/src/expense_feed.dart';
import 'package:bumiti_expenses/src/expense_form.dart';
import 'package:bumiti_expenses/src/expense_ledger.dart';
import 'package:bumiti_expenses/src/expense_store.dart';
import 'package:bumiti_expenses/src/tily_account.dart';
import 'package:bumiti_expenses/src/tily_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final today = DateUtils.dateOnly(DateTime.now());
final first = DateTime(today.year, today.month, 1);
final second = DateTime(today.year, today.month, 2);

final coffee = Expense(
  date: first,
  title: 'Cà phê sáng',
  amountVnd: 24000,
  note: 'Ở Đà Nẵng',
  category: ExpenseCategory.coffee,
  shared: true,
);
final milk = Expense(
  date: second,
  title: 'Sữa',
  amountVnd: 46000,
  category: ExpenseCategory.groceries,
  book: ExpenseBook.baby,
);
final titleField = find.byKey(const ValueKey('title'));
final amountField = find.byKey(const ValueKey('amount'));

Future<void> edit(
  WidgetTester tester, {
  required Future<void> Function(Expense) save,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: tilyTheme(tilyDefaultAccent, Brightness.light),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              Navigator.push<DateTime>(
                context,
                MaterialPageRoute(
                  builder: (_) => ExpenseForm(expense: coffee, onSave: save),
                ),
              );
            },
            child: const Text('Mở'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Mở'));
  await tester.pumpAndSettle();
}

class _CountingStore extends PreviewExpenseStore {
  _CountingStore() : super(seedSamples: false);
  int loads = 0;
  Completer<List<Expense>>? paused;
  @override
  Future<List<Expense>> load() {
    loads++;
    return paused?.future ?? super.load();
  }
}

class _Catalog extends TiLyAccountClient {
  int loads = 0;
  @override
  Future<List<ExpenseCategory>> categories() async {
    loads++;
    return [];
  }
}

void main() {
  test('Slow responses cannot overwrite a later write or repopulate a disposed feed', () async {
    final store = _CountingStore();
    final client = _Catalog();
    final feed = ExpenseFeed(
      store,
      TiLySession(const TiLyUser('one', 'One', 'guest', true), client),
    );
    expect(
      feed.belongsTo(
        store,
        TiLySession(const TiLyUser('two', 'Two', 'guest', true), client),
      ),
      isFalse,
    );
    expect(
      feed.belongsTo(
        store,
        TiLySession(const TiLyUser('one', 'One', 'member', true), client),
      ),
      isFalse,
    );
    final pending = Completer<List<Expense>>();
    store.paused = pending;
    final old = feed.refresh();
    final joined = feed.ensureLoaded();
    expect(store.loads, 1);
    store.paused = null;
    await store.save(milk);
    await feed.refresh(afterWrite: true);
    pending.complete([coffee]);
    await Future.wait([old, joined]);
    expect(feed.ledger.select(first).total, 46000);
    final lateLoad = Completer<List<Expense>>();
    store.paused = lateLoad;
    final disposed = feed.refresh();
    feed.dispose();
    lateLoad.complete([coffee]);
    await disposed;
    expect(feed.entries, isNull);
    expect(feed.ledger.select(first).count, 0);
  });

  testWidgets(
    'Home → ledger → Home reuses one request pair. Switching guests clears the previous screen',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _CountingStore();
      final client = _Catalog();
      final prefs = AppPreferences();
      addTearDown(prefs.dispose);
      await store.save(coffee);
      Widget home(ExpenseStore data, String id) => MaterialApp(
        theme: tilyTheme(tilyDefaultAccent, Brightness.light),
        home: AioHome(
          account: TiLySession(TiLyUser(id, id, 'guest', true), client),
          store: data,
          preferences: prefs,
          onProfileSaved: (_) {},
          onSignOut: () async {},
        ),
      );
      await tester.pumpWidget(home(store, 'One'));
      await tester.pumpAndSettle();
      expect(find.text(coffee.title), findsNothing);
      expect(find.text(vnd(coffee.amountVnd)), findsOneWidget);
      await tester.tap(find.text('Chi tiêu'));
      await tester.pumpAndSettle();
      expect(find.text('Sổ cá nhân'), findsOneWidget);
      expect(find.text(coffee.title), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(store.loads, 1);
      expect(client.loads, 1);
      final next = _CountingStore();
      await tester.pumpWidget(home(next, 'Two'));
      expect(find.text(coffee.title), findsNothing);
      expect(find.text(vnd(coffee.amountVnd)), findsNothing);
      await tester.pumpAndSettle();
      expect(next.loads, 1);
      expect(find.text(vnd(0)), findsOneWidget);
    },
  );

  testWidgets('Large text and the keyboard leave the main action reachable', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      MaterialApp(
        theme: tilyTheme(tilyDefaultAccent, Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.5)),
          child: child!,
        ),
        home: ExpenseForm(onSave: (_) async {}),
      ),
    );
    await tester.enterText(amountField, '25,5');
    tester.view.viewInsets = const FakeViewPadding(bottom: 290);
    await tester.pumpAndSettle();
    expect(find.text('Lưu khoản chi').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();
    expect(find.text('Nhập nội dung khoản chi.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Search matches the current label and decomposed Vietnamese across fields, scoped to one month and book', () {
    const renamed = ExpenseCategory(
      'coffee',
      'Đồ uống',
      Icons.local_cafe,
      Colors.green,
      archived: true,
    );
    final ledger = ExpenseLedger(
      [
        coffee,
        milk,
        Expense(
          date: DateTime(first.year, first.month - 1),
          title: coffee.title,
          category: coffee.category,
          amountVnd: 100000,
        ),
      ],
      [renamed],
    );
    final all = ledger.select(first);
    expect(all.total, 70000);
    expect(all.shared, 24000);
    expect(all.totals, {first: 24000, second: 46000});
    expect(ledger.labelFor(coffee.category).label, 'Đồ uống');
    final filtered = ledger.select(
      first,
      book: ExpenseBook.bumiti,
      scope: ExpenseScope.shared,
      filter: ExpenseFilter(
        query: '   do  uong   đa na\u0303ng   ca phe',
        categories: {renamed},
      ),
    );
    expect(filtered.total, 24000);
    expect(filtered.byDay.keys, [first]);
    expect(filtered.count, 1);
    expect(ledger.select(first, scope: ExpenseScope.personal).total, 46000);
    expect(
      ledger
          .select(first, book: ExpenseBook.baby, scope: ExpenseScope.shared)
          .count,
      0,
    );
    expect(
      ledger
          .select(
            first,
            filter: ExpenseFilter(query: '', categories: {renamed}),
          )
          .facets[milk.category]
          ?.amount,
      46000,
    );
    expect(
      ledger
          .select(
            first,
            filter: ExpenseFilter(
              query: '',
              categories: {renamed, milk.category},
            ),
          )
          .total,
      70000,
    );
  });

  testWidgets(
    'Sheet cancel leaves the month unchanged, Apply filters the calendar as well',
    (tester) async {
      final store = PreviewExpenseStore(seedSamples: false);
      await store.save(coffee);
      await store.save(milk);
      await tester.pumpWidget(BumitiApp(store: store));
      await tester.pumpAndSettle();
      final open = find.byTooltip('Tìm và lọc khoản chi');
      final field = find.byKey(const ValueKey('expense-query'));
      await tester.tap(open);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'sua');
      await tester.pumpAndSettle();
      expect(find.textContaining('1 khoản · 46.000 ₫'), findsWidgets);
      await tester.tap(find.byTooltip('Đóng bộ lọc'));
      await tester.pumpAndSettle();
      expect(find.text(vnd(70000)), findsOneWidget);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      await tester.tap(find.byKey(const ValueKey('filter-coffee')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Áp dụng'));
      await tester.pumpAndSettle();
      expect(find.text(vnd(24000)), findsWidgets);
      await tester.tap(find.text('Lịch'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ExpenseCalendar>(find.byType(ExpenseCalendar)).totals,
        {first: 24000},
      );
      await tester.tap(open);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đặt lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Áp dụng'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ExpenseCalendar>(find.byType(ExpenseCalendar)).totals,
        {first: 24000, second: 46000},
      );
    },
  );

  testWidgets(
    'Preset replaces amount. Back prompts only while the form differs from its original state',
    (tester) async {
      await edit(tester, save: (_) async => fail('Discard should not save'));
      await tester.tap(find.byKey(const ValueKey('amount-50')));
      await tester.pumpAndSettle();
      expect(find.text('Sẽ ghi 50.000 ₫'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nhập tiếp'));
      await tester.pumpAndSettle();
      expect(find.text('Sẽ ghi 50.000 ₫'), findsOneWidget);
      await tester.enterText(amountField, '24');
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseForm), findsNothing);
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      await tester.enterText(titleField, 'Nội dung mới');
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bỏ thay đổi'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseForm), findsNothing);
    },
  );

  testWidgets(
    'Validation, failed save and repeated taps retain the draft and request ID',
    (tester) async {
      final attempts = <Expense>[];
      final pending = Completer<void>();
      await edit(
        tester,
        save: (expense) async {
          attempts.add(expense);
          if (attempts.length == 1) throw const FormatException('Mạng chậm');
          await pending.future;
        },
      );
      final submit = find.text('Lưu khoản chi');
      await tester.enterText(amountField, '0');
      await tester.pumpAndSettle();
      expect(find.textContaining('lớn hơn 0'), findsNothing);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(attempts, isEmpty);
      expect(find.textContaining('lớn hơn 0'), findsOneWidget);
      await tester.enterText(amountField, '25,5');
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Mạng chậm'), findsOneWidget);
      expect(find.text('Sẽ ghi 25.500 ₫'), findsOneWidget);
      await tester.tap(submit);
      await tester.tap(submit);
      await tester.pump();
      expect(attempts.length, 2);
      expect(attempts.last.requestId, attempts.first.requestId);
      await tester.pageBack();
      await tester.pump();
      expect(find.byType(ExpenseForm), findsOneWidget);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseForm), findsNothing);
    },
  );
}
