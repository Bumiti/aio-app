import 'package:bumiti_expenses/src/tily_account.dart';
import 'package:bumiti_expenses/src/tily_vault.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Verifier extends TiLyAccountClient {
  @override
  Future<void> verifyPassword(String password) async {
    if (password != 'test-unlock') throw const TiLyAccountError(403);
  }
}

void main() {
  testWidgets(
    'vault hides secrets until verified, copies and locks on background',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'tily.vault.user-1': '[{"id":"entry","label":"Test login","login":"example","password":"test-secret"}]',
        'tily.vault.user-2': '[{"id":"other","label":"Other login","login":"other","password":"other-secret"}]',
      });
      final calls = <MethodCall>[];
      const channel = MethodChannel('tily/private_clipboard');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: TiLyVault(
            session: TiLySession(
              const TiLyUser('user-1', 'Bumiti', 'admin', true),
              _Verifier(),
            ),
          ),
        ),
      );
      expect(find.text('Test login'), findsNothing);

      await tester.enterText(find.byType(TextField), 'wrong');
      await tester.tap(find.text('Mở khóa'));
      await tester.pumpAndSettle();
      expect(find.text('Mật khẩu All in one chưa đúng.'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'test-unlock');
      await tester.tap(find.text('Mở khóa'));
      await tester.pumpAndSettle();
      expect(find.text('Test login'), findsOneWidget);
      expect(find.text('Other login'), findsNothing);
      expect(find.text('test-secret'), findsNothing);
      await tester.tap(find.byTooltip('Sao chép mật khẩu'));
      await tester.pumpAndSettle();
      expect(
        calls.where((call) => call.method == 'copy').single.arguments,
        'test-secret',
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Mở khóa'), findsOneWidget);
      expect(find.text('Test login'), findsNothing);
    },
  );
}
