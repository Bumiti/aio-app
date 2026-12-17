import 'package:bumiti_expenses/main.dart';
import 'package:bumiti_expenses/src/app_preferences.dart';
import 'package:bumiti_expenses/src/tily_account.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoSavedSession extends AppPreferences {
  @override
  Future<TiLyAccountClient?> storedClient() async => null;
}

void main() {
  testWidgets('first launch requires sign-in before showing the family book', (
    tester,
  ) async {
    final preferences = _NoSavedSession();
    addTearDown(preferences.dispose);
    await tester.pumpWidget(BumitiApp(preferences: preferences));
    await tester.pumpAndSettle();

    expect(find.text('Tên đăng nhập'), findsOneWidget);
    expect(find.text('Mật khẩu'), findsOneWidget);
    expect(find.text('Lưu đăng nhập'), findsOneWidget);
    expect(find.text('Thêm khoản chi'), findsNothing);
    expect(find.text('Dùng mã gia đình cũ'), findsNothing);
  });
}
