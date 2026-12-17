import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app_preferences.dart';
import 'src/expense_home.dart';
import 'src/expense_store.dart';
import 'src/tily_session_home.dart';
import 'src/tily_theme.dart';
import 'src/tily_update_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = AppPreferences();
  try {
    await preferences.load();
  } catch (_) {
    // Expired or unreadable settings should not block a fresh sign-in.
  }
  runApp(BumitiApp(preferences: preferences));
}

class BumitiApp extends StatelessWidget {
  const BumitiApp({super.key, this.store, this.preferences});

  final ExpenseStore? store;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) {
    final settings = preferences;
    return ListenableBuilder(
      listenable: settings ?? const AlwaysStoppedAnimation(0),
      builder: (context, _) {
        final accent = settings?.accent ?? tilyDefaultAccent;
        return MaterialApp(
          title: 'All in one',
          debugShowCheckedModeBanner: false,
          locale: const Locale('vi', 'VN'),
          supportedLocales: const [Locale('vi', 'VN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          themeMode: settings?.themeMode ?? ThemeMode.light,
          theme: tilyTheme(accent, Brightness.light),
          darkTheme: tilyTheme(accent, Brightness.dark),
          home: store != null
              ? ExpenseHome(store: store!)
              : TiLyUpdateGate(
                  androidUpdatesEnabled: !kDebugMode,
                  child: TiLySessionHome(preferences: settings!),
                ),
        );
      },
    );
  }
}
