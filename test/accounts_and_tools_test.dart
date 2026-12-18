import 'package:bumiti_expenses/src/email_access.dart';
import 'package:bumiti_expenses/src/expense.dart';
import 'package:bumiti_expenses/src/expense_form.dart';
import 'package:bumiti_expenses/src/tily_account.dart';
import 'package:bumiti_expenses/src/tily_music_library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Client extends TiLyAccountClient {
  final calls = <Map<String, dynamic>>[];
  @override
  Future<void> emailAccess(String step, Map<String, dynamic> values) async {
    calls.add({'step': step, ...values});
  }
}

void main() {
  test(
    'existing API keeps the old book selector until the server migrates',
    () {
      final legacy = {
        'id': 'user',
        'username': 'Old',
        'role': 'member',
        'active': true,
      };
      expect(TiLyUser.fromJson(legacy).personalLedger, isFalse);
      expect(
        TiLyUser.fromJson({...legacy, 'emailVerified': false}).personalLedger,
        isTrue,
      );
    },
  );
  test('pasted mobile and shared links preserve the video id', () {
    for (final url in [
      'youtu.be/YE7VzlLtp-4/?si=xyz',
      'music.youtube.com/watch?v=YE7VzlLtp-4&list=abc',
      'https://m.youtube.com/shorts/YE7VzlLtp-4/',
    ]) {
      expect(youTubeVideoId(musicLink(url)!), 'YE7VzlLtp-4');
    }
  });
  testWidgets('create account sends only the address before verification', (
    tester,
  ) async {
    final client = _Client();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EmailAccess(client, 'register'),
                ),
              ),
              child: const Text('start'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('start'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'new@example.org');
    await tester.tap(find.text('Gửi mã xác minh'));
    await tester.pumpAndSettle();
    expect(client.calls.single, {
      'step': 'send',
      'purpose': 'register',
      'email': 'new@example.org',
    });
    await tester.enterText(find.byType(TextField).at(1), '01234567');
    await tester.enterText(find.byType(TextField).at(2), 'member');
    await tester.enterText(find.byType(TextField).at(3), 'password-example');
    await tester.drag(find.byType(ListView), const Offset(0, -480));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Tạo tài khoản'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo tài khoản'));
    await tester.pumpAndSettle();
    expect(client.calls.last['step'], 'confirm');
    expect(client.calls.last['code'], '01234567');
    expect(find.text('start'), findsOneWidget);
  });
  testWidgets(
    'save and continue clears fields, uses a fresh id and returns the saved day',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final saved = <Expense>[];
      DateTime? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await Navigator.push<DateTime>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ExpenseForm(
                        initialDate: DateTime(2026, 12, 18),
                        cloud: true,
                        personalBook: true,
                        canShare: true,
                        onSave: (e) async => saved.add(e),
                      ),
                    ),
                  );
                },
                child: const Text('start'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('start'));
      await tester.pumpAndSettle();
      for (final title in ['A', 'B']) {
        await tester.enterText(find.byKey(const ValueKey('amount')), '25');
        await tester.enterText(find.byKey(const ValueKey('title')), title);
        await tester.tap(find.byKey(const ValueKey('category')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ăn uống bên ngoài').last);
        await tester.pumpAndSettle();
        if (title == 'A') {
          await tester.ensureVisible(find.text('Không lặp'));
          await tester.tap(find.text('Không lặp'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Hằng tháng').last);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Lưu và thêm tiếp'));
        await tester.pumpAndSettle();
        expect(find.text(title), findsNothing);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      }
      expect(saved.map((e) => e.recurrence), ['monthly', 'none']);
      expect(saved.map((e) => e.requestId).toSet().length, 2);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(result, DateTime(2026, 12, 18));
    },
  );
}
