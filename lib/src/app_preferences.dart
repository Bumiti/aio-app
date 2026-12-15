import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_expense_store.dart';
import 'tily_account.dart';

class AppPreferences extends ChangeNotifier {
  AppPreferences({required this.allowCloud});

  final bool allowCloud;
  final _preferences = SharedPreferencesAsync();
  final _secure = const FlutterSecureStorage();
  bool openCalendar = false;
  bool showSharedTotal = true;
  CloudConnection? _connection;
  TiLySession? account;

  CloudConnection? get connection {
    final member = account;
    return member == null
        ? _connection
        : CloudConnection(member.client.url!, member.client.token!);
  }

  Future<void> load() async {
    openCalendar = await _preferences.getBool('openCalendar') ?? false;
    showSharedTotal = await _preferences.getBool('showSharedTotal') ?? true;
    if (allowCloud) {
      final stored = await _secure.read(key: 'bumiti.connection');
      final parts = stored?.split('\n');
      if (parts?.length == 2) {
        _connection = CloudConnection.parse(parts![0], parts[1]);
      }
      final storedAccount = await _secure.read(key: 'tily.account');
      if (storedAccount != null) {
        final data = jsonDecode(storedAccount) as Map<String, dynamic>;
        account = TiLySession(
          TiLyUser.fromJson(data['user'] as Map<String, dynamic>),
          TiLyAccountClient(
            url: data['url'] as String,
            token: data['token'] as String,
          ),
        );
      }
    }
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

  Future<void> signIn(TiLySession session) async {
    await _secure.write(
      key: 'tily.account',
      value: jsonEncode({
        'url': session.client.url,
        'token': session.client.token,
        'user': session.user.toJson(),
      }),
    );
    account = session;
    notifyListeners();
  }

  Future<void> disconnect() async {
    final session = account;
    if (session != null) {
      await session.client.logout();
      await _secure.delete(key: 'tily.account');
    }
    await _secure.delete(key: 'bumiti.connection');
    account = null;
    _connection = null;
    notifyListeners();
  }
}
