import 'package:bumiti_expenses/main.dart';
import 'package:bumiti_expenses/src/expense.dart';
import 'package:bumiti_expenses/src/expense_home.dart';
import 'package:bumiti_expenses/src/expense_store.dart';
import 'package:bumiti_expenses/src/tily_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _GuestClient extends TiLyAccountClient {
  const _GuestClient();

  @override
  Future<List<ExpenseCategory>> categories() async => [];
}

void main() {
  testWidgets('guest sees a personal book and a private expense form', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = PreviewExpenseStore(seedSamples: false);
    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseHome(
          store: store,
          account: const TiLySession(
            TiLyUser('guest-id', 'Khach', 'guest', true),
            _GuestClient(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('All in one'), findsOneWidget);
    expect(find.text('Sổ cá nhân'), findsOneWidget);
    expect(find.text('Bumiti'), findsNothing);
    expect(find.text('Em bé'), findsNothing);
    expect(find.text('Chi chung'), findsNothing);

    await tester.tap(find.text('Thêm khoản chi'));
    await tester.pumpAndSettle();
    expect(find.text('Sổ chi tiêu'), findsNothing);
    expect(find.text('Chi chung'), findsNothing);
  });

  testWidgets('the application has the All in one name', (tester) async {
    await tester.pumpWidget(
      BumitiApp(store: PreviewExpenseStore(seedSamples: false)),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
      'All in one',
    );
  });
}
