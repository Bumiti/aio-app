import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_expense_store.dart';

class AppPreferences extends ChangeNotifier {
  AppPreferences({required this.allowCloud});

  final bool allowCloud;
  final _preferences = SharedPreferencesAsync();
  final _secure = const FlutterSecureStorage();
  bool openCalendar = false;
  bool showSharedTotal = true;
  CloudConnection? connection;

  Future<void> load() async {
    openCalendar = await _preferences.getBool('openCalendar') ?? false;
    showSharedTotal = await _preferences.getBool('showSharedTotal') ?? true;
    if (allowCloud) {
      final stored = await _secure.read(key: 'bumiti.connection');
      final parts = stored?.split('\n');
      if (parts?.length == 2) {
        connection = CloudConnection.parse(parts![0], parts[1]);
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

  Future<void> connect(CloudConnection value) async {
    await CloudExpenseStore(value).load();
    // Write the pair together so an interrupted save never mixes two servers.
    await _secure.write(
      key: 'bumiti.connection',
      value: '${value.url}\n${value.key}',
    );
    connection = value;
    notifyListeners();
  }

  Future<void> disconnect() async {
    await _secure.delete(key: 'bumiti.connection');
    connection = null;
    notifyListeners();
  }
}
