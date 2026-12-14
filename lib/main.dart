import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'src/expense_home.dart';
import 'src/expense_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const seedSamples = bool.fromEnvironment(
    'SEED_SAMPLE_DATA',
    defaultValue: true,
  );
  final preview =
      kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.android);
  runApp(
    BumitiApp(
      store: preview
          ? PreviewExpenseStore(seedSamples: seedSamples)
          : SqliteExpenseStore(seedSamples: seedSamples),
      preview: preview,
    ),
  );
}

const canvas = Color(0xfff5f7f4);
const ink = Color(0xff17302b);
const accent = Color(0xff146a52);

class BumitiApp extends StatelessWidget {
  const BumitiApp({super.key, required this.store, this.preview = false});

  final ExpenseStore store;
  final bool preview;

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
      title: 'Chi tiêu Bumiti',
      debugShowCheckedModeBanner: false,
      locale: const Locale('vi', 'VN'),
      supportedLocales: const [Locale('vi', 'VN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: theme,
      home: ExpenseHome(store: store, preview: preview),
    );
  }
}
