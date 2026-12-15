import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app_preferences.dart';
import 'src/cloud_expense_store.dart';
import 'src/expense_home.dart';
import 'src/expense_store.dart';
import 'src/web_family_home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const seedSamples = bool.fromEnvironment(
    'SEED_SAMPLE_DATA',
    defaultValue: true,
  );
  const hostedWeb = kIsWeb && bool.fromEnvironment('BUMITI_HOSTED_WEB');
  final preview =
      kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.android);
  final preferences = AppPreferences(allowCloud: !preview);
  try {
    await preferences.load();
  } catch (_) {
    // A restore or keystore reset can make old settings unavailable.
  }
  runApp(
    BumitiApp(
      store: preview
          ? PreviewExpenseStore(seedSamples: seedSamples)
          : SqliteExpenseStore(seedSamples: seedSamples),
      preview: preview,
      preferences: preferences,
      hostedWeb: hostedWeb,
    ),
  );
}

const canvas = Color(0xfff5f7f4);
const ink = Color(0xff17302b);
const accent = Color(0xff146a52);

class BumitiApp extends StatelessWidget {
  const BumitiApp({
    super.key,
    required this.store,
    this.preview = false,
    this.preferences,
    this.hostedWeb = false,
  });

  final ExpenseStore store;
  final bool preview;
  final AppPreferences? preferences;
  final bool hostedWeb;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: accent).copyWith(
        primary: accent,
        onPrimary: Colors.white,
        onSurface: ink,
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: canvas,
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
    return MaterialApp(
      title: 'TiLy',
      debugShowCheckedModeBanner: false,
      locale: const Locale('vi', 'VN'),
      supportedLocales: const [Locale('vi', 'VN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: theme,
      home: hostedWeb
          ? WebFamilyHome(preferences: preferences!)
          : preferences == null
          ? ExpenseHome(store: store, preview: preview)
          : ListenableBuilder(
              listenable: preferences!,
              builder: (context, child) {
                final connection = preferences!.connection;
                return ExpenseHome(
                  key: ValueKey((connection?.url, connection?.key)),
                  store: connection == null
                      ? store
                      : CloudExpenseStore(connection),
                  preview: preview,
                  preferences: preferences,
                  account: preferences!.account,
                );
              },
            ),
    );
  }
}
