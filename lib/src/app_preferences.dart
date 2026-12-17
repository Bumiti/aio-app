import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_expense_store.dart';
import 'tily_account.dart';
import 'tily_theme.dart';

class AppPreferences extends ChangeNotifier {
  late final _preferences = SharedPreferencesAsync();
  final _secure = const FlutterSecureStorage();
  bool openCalendar = false;
  bool showSharedTotal = true;
  ThemeMode themeMode = ThemeMode.system;
  Color accent = tilyDefaultAccent;
  static const defaultServer = String.fromEnvironment(
    'TILY_API_URL',
    defaultValue: 'https://aio-app-ix00.onrender.com',
  );
  String server = defaultServer;

  Future<void> load() async {
    openCalendar = await _preferences.getBool('openCalendar') ?? false;
    showSharedTotal = await _preferences.getBool('showSharedTotal') ?? true;
    themeMode = ThemeMode.values.byName(
      await _preferences.getString('tily.themeMode') ?? 'system',
    );
    final color = await _preferences.getInt('tily.accent');
    if (color != null) accent = Color(color);
    if (!kIsWeb) {
      final old = await _secure.read(key: 'bumiti.connection');
      final previous =
          await _preferences.getString('tily.server') ?? old?.split('\n').first;
      if (previous != null) server = CloudConnection.validateUrl(previous);
    }
  }

  Future<TiLyAccountClient?> storedClient() async {
    if (kIsWeb) return const TiLyAccountClient();
    final stored = await _secure.read(key: 'tily.account');
    return stored == null ? null : TiLyAccountClient.fromStorage(stored);
  }

  Future<void> remember(
    TiLyAccountClient client, {
    required bool keepSession,
  }) async {
    if (kIsWeb) return;
    if (keepSession) {
      await _secure.write(key: 'tily.account', value: client.toStorage());
    } else {
      await forget();
    }
    await _preferences.setString('tily.server', client.url!);
    server = client.url!;
  }

  Future<void> forget() async {
    if (!kIsWeb) await _secure.delete(key: 'tily.account');
  }

  Future<void> setOpenCalendar(bool value) async {
    await _preferences.setBool('openCalendar', value);
    openCalendar = value;
    notifyListeners();
  }

  Future<void> setShowSharedTotal(bool value) async {
    await _preferences.setBool('showSharedTotal', value);
    showSharedTotal = value;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _preferences.setString('tily.themeMode', mode.name);
    themeMode = mode;
    notifyListeners();
  }

  Future<void> setAccent(Color color) async {
    await _preferences.setInt('tily.accent', color.toARGB32());
    accent = color;
    notifyListeners();
  }
}
