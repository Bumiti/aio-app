import 'package:bumiti_expenses/main.dart';
import 'package:bumiti_expenses/src/expense.dart';
import 'package:bumiti_expenses/src/expense_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads the demo transactions and validates December totals', () async {
    final samples = await loadSamples();
    final december = samples.where((expense) => expense.date.month == 12);
    expect(samples.length, 7);
    expect(december.length, 5);
    expect(
      december.fold<int>(0, (total, expense) => total + expense.amountVnd),
      390000,
    );
    expect(
      december
          .where((expense) => expense.shared)
          .fold<int>(0, (total, expense) => total + expense.amountVnd),
      160000,
    );
    expect(samples.every((expense) => expense.isSample), isTrue);
  });

  testWidgets('adds, edits and deletes a shared expense on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = PreviewExpenseStore(seedSamples: false);
    await tester.pumpWidget(BumitiApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Thêm khoản chi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('amount')), '25,5');
    await tester.enterText(find.byKey(const ValueKey('title')), 'Ăn trưa');
    await tester.tap(find.byKey(const ValueKey('category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ăn uống bên ngoài').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();

    expect(find.text('Ăn trưa'), findsOneWidget);
    final added = (await store.load()).single;
    expect(added.amountVnd, 25500);
    expect(added.shared, isTrue);
    expect(added.category, ExpenseCategory.food);

    await tester.tap(find.text('Chi riêng'));
    await tester.pumpAndSettle();
    expect(find.text('Không có khoản chi phù hợp'), findsOneWidget);
    await tester.tap(find.text('Tất cả'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ăn trưa'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('amount')), '30.25');
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();
    final edited = (await store.load()).single;
    expect(edited.id, added.id);
    expect(edited.amountVnd, 30250);

    await tester.tap(find.byTooltip('Tùy chọn khoản chi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa khoản chi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    expect(await store.load(), isEmpty);
    expect(find.text('Tháng này chưa có khoản chi'), findsOneWidget);
  });

  testWidgets('weeks across a month boundary include only their own expenses', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = PreviewExpenseStore(seedSamples: false);
    final now = DateTime.now();
    // Find a month boundary inside a week, even when the current month starts on a Monday.
    int offset = 0;
    while (DateTime(now.year, now.month + offset).weekday == 1) {
      offset++;
    }
    final start = DateTime(now.year, now.month + offset);
    for (final (i, amount) in [(-1, 10000), (0, 25000), (7, 5000)]) {
      await store.save(
        Expense(
          date: DateTime(start.year, start.month, start.day + i),
          title: 'Chi $i',
          amountVnd: amount,
          category: ExpenseCategory.shopping,
        ),
      );
    }
    await tester.pumpWidget(BumitiApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch'));
    await tester.pumpAndSettle();
    for (int i = 0; i < offset; i++) {
      await tester.tap(find.byTooltip('Tháng sau'));
      await tester.pumpAndSettle();
    }
    final day = find.byKey(ValueKey('calendar-${dateKey(start)}'));
    await tester.tap(day);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Thu về tuần'));
    await tester.pumpAndSettle();
    expect(find.text('2 khoản · 35.000 ₫'), findsOneWidget);
    await tester.tap(find.byTooltip('Tuần sau'));
    await tester.pumpAndSettle();
    expect(find.text('1 khoản · 5.000 ₫'), findsOneWidget);
    await tester.tap(find.byTooltip('Tuần trước'));
    await tester.pumpAndSettle();
    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(find.text('1 khoản · 25.000 ₫'), findsOneWidget);
    await tester.tap(find.text('Xem cả tuần'));
    await tester.pumpAndSettle();
    expect(find.text('2 khoản · 35.000 ₫'), findsOneWidget);
  });

  testWidgets('calendar keeps the selected day and book separate', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 940);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = PreviewExpenseStore(seedSamples: false);
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, 4);
    await store.save(
      Expense(
        date: day,
        title: 'Sữa',
        amountVnd: 40000,
        category: ExpenseCategory.shopping,
        book: ExpenseBook.baby,
      ),
    );
    await store.save(
      Expense(
        date: day,
        title: 'Cà phê',
        amountVnd: 25000,
        category: ExpenseCategory.coffee,
      ),
    );
    final other = DateTime(now.year, now.month, 9);
    await store.save(
      Expense(
        date: other,
        title: 'Gửi xe',
        amountVnd: 5000,
        category: ExpenseCategory.transport,
        book: ExpenseBook.baby,
      ),
    );
    await tester.pumpWidget(BumitiApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('calendar-${dateKey(day)}')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Em bé'));
    await tester.pumpAndSettle();
    expect(find.text('1 khoản · 40.000 ₫'), findsOneWidget);
    expect(find.text('Sữa'), findsOneWidget);
    expect(find.text('Cà phê'), findsNothing);
    expect(find.text('Gửi xe'), findsNothing);
  });
}
