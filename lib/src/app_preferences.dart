import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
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
  static const _adminOrigin = 'aio.admin.server';
  String _server = defaultServer;
  String get server => _server;

  Future<List<String>> homeOrder(String user) async =>
      await _preferences.getStringList('aio.home.order.$user') ?? const [];

  Future<void> saveHomeOrder(String user, List<String> values) =>
      _preferences.setStringList('aio.home.order.$user', values);

  Future<void> load() async {
    openCalendar = await _preferences.getBool('openCalendar') ?? false;
    showSharedTotal = await _preferences.getBool('showSharedTotal') ?? true;
    themeMode = ThemeMode.values.byName(
      await _preferences.getString('tily.themeMode') ?? 'system',
    );
    final color = await _preferences.getInt('tily.accent');
    if (color != null) accent = Color(color);
    if (!kIsWeb) {
      // Do not reuse a pre-login endpoint edited by an anonymous user.
      final configured = await _secure.read(key: _adminOrigin);
      try {
        _server = CloudConnection.validateUrl(configured ?? defaultServer);
      } on FormatException {
        _server = defaultServer;
      }
    }
  }

  Future<TiLyAccountClient?> storedClient() async {
    if (kIsWeb) return const TiLyAccountClient();
    final stored = await _secure.read(key: 'tily.account');
    if (stored == null) return null;
    final client = TiLyAccountClient.fromStorage(stored);
    if (client.url == server) return client;
    await forget();
    return null;
  }

  Future<void> remember(
    TiLyAccountClient client, {
    required bool keepSession,
  }) async {
    if (kIsWeb) return;
    if (client.url != server) {
      throw const FormatException('Máy chủ đã đổi. Vui lòng đăng nhập lại.');
    }
    if (keepSession) {
      await _secure.write(key: 'tily.account', value: client.toStorage());
    } else {
      await forget();
    }
  }

  Future<void> setAdminServer(TiLySession session, String input) async {
    if (kIsWeb || !session.user.isAdmin || !session.user.active) {
      throw const TiLyAccountError(403);
    }
    final origin = CloudConnection.validateUrl(input);
    // Probe without credentials, and never follow redirects to a different origin.
    if (origin != defaultServer && origin != server) {
      final client = http.Client();
      try {
        final request = http.Request('GET', Uri.parse('$origin/health'))
          ..followRedirects = false;
        final result = await client
            .send(request)
            .then(http.Response.fromStream)
            .timeout(const Duration(seconds: 15));
        if (result.statusCode != 200 ||
            jsonDecode(result.body)['status'] != 'ok') {
          throw const FormatException('Máy chủ chưa sẵn sàng.');
        }
      } finally {
        client.close();
      }
    }
    final current = await session.client.me();
    if (current.id != session.user.id || !current.active || !current.isAdmin) {
      throw const TiLyAccountError(403);
    }
    if (origin == defaultServer) {
      await _secure.delete(key: _adminOrigin);
    } else {
      await _secure.write(key: _adminOrigin, value: origin);
    }
    _server = origin;
    notifyListeners();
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
