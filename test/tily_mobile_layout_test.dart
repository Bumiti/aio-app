import 'package:bumiti_expenses/src/expense.dart';
import 'package:bumiti_expenses/src/expense_home.dart';
import 'package:bumiti_expenses/src/expense_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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
