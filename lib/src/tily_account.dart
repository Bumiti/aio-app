import 'dart:convert';

import 'package:http/http.dart' as http;

import 'cloud_expense_store.dart';
import 'expense.dart';

class TiLyUser {
  const TiLyUser(
    this.id,
    this.username,
    this.role,
    this.active, {
    this.displayName = '',
    this.email = '',
    this.bio = '',
  });

  factory TiLyUser.fromJson(Map<String, dynamic> data) => TiLyUser(
    data['id'] as String,
    data['username'] as String,
    data['role'] as String,
    data['active'] as bool,
    displayName: data['displayName'] as String? ?? '',
    email: data['email'] as String? ?? '',
    bio: data['bio'] as String? ?? '',
  );

  final String id;
  final String username;
  final String role;
  final bool active;
  final String displayName;
  final String email;
  final String bio;
  String get name => displayName.isEmpty ? username : displayName;
  bool get isAdmin => role == 'admin';
  bool get isGuest => role == 'guest';
  String get roleLabel => switch (role) {
    'admin' => 'Quản trị viên',
    'guest' => 'Khách (Guest)',
    _ => 'Thành viên gia đình',
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'role': role,
    'active': active,
    'displayName': displayName,
    'email': email,
    'bio': bio,
  };
}

class TiLyAccountError implements Exception {
  const TiLyAccountError(this.status);
  final int status;
}

class TiLySession {
  const TiLySession(this.user, this.client);
  final TiLyUser user;
  final TiLyAccountClient client;
}

class TiLyAccountClient {
  const TiLyAccountClient({this.url, this.token, this.onExpired});

  factory TiLyAccountClient.fromStorage(String stored) {
    final data = jsonDecode(stored) as Map<String, dynamic>;
    return TiLyAccountClient(
      url: CloudConnection.validateUrl(data['url'] as String),
      token: data['token'] as String,
    );
  }
  final String? url;
  final String? token;
  final void Function()? onExpired;
  bool get web => url == null;

  String toStorage() => jsonEncode({'url': url, 'token': token});

  Future<Object?> _send(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final client = http.Client();
    try {
      final endpoint = '/api/account/$path';
      final request = http.Request(
        method,
        web ? Uri.base.resolve(endpoint) : Uri.parse('$url$endpoint'),
      )..followRedirects = false;
      if (web) request.headers['X-Bumiti-Web'] = '1';
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 90));
      if (response.statusCode < 200 || response.statusCode > 299) {
        if (response.statusCode == 401 && path != 'login') onExpired?.call();
        throw TiLyAccountError(response.statusCode);
      }
      return response.bodyBytes.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes));
    } finally {
      client.close();
    }
  }

  Future<TiLySession> login(
    String username,
    String password, {
    bool remember = true,
  }) async {
    final result = await _send('POST', 'login', {
      'username': username,
      'password': password,
      'remember': remember,
    }) as Map<String, dynamic>;
    final user = TiLyUser.fromJson(result['user'] as Map<String, dynamic>);
    return TiLySession(
      user,
      web
          ? this
          : TiLyAccountClient(url: url, token: result['token'] as String),
    );
  }

  Future<TiLyUser> me() async =>
      TiLyUser.fromJson(await _send('GET', 'me') as Map<String, dynamic>);

  Future<TiLyUser> updateProfile(String name, String email, String bio) async =>
      TiLyUser.fromJson(
        await _send('PUT', 'me', {
          'displayName': name,
          'email': email,
          'bio': bio,
        }) as Map<String, dynamic>,
      );

  Future<void> verifyPassword(String password) async {
    await _send('POST', 'verify', {'password': password});
  }

  Future<List<ExpenseCategory>> categories() async {
    final rows = await _send('GET', 'categories') as List<dynamic>;
    return rows
        .cast<Map<String, dynamic>>()
        .map(ExpenseCategory.fromJson)
        .toList();
  }

  Future<ExpenseCategory> saveCategory(ExpenseCategory label) async =>
      ExpenseCategory.fromJson(
        await _send('PUT', 'categories/${label.name}', label.toJson())
            as Map<String, dynamic>,
      );

  Future<Map<String, dynamic>> youtubePreview(String id) async =>
      await _send('GET', 'youtube/$id') as Map<String, dynamic>;

  Future<void> downloadYouTubeMp3(
    String id,
    Future<void> Function(Stream<List<int>>) save,
  ) async {
    final client = http.Client();
    try {
      final endpoint = '/api/account/youtube/$id/mp3';
      final request = http.Request(
        'GET',
        web ? Uri.base.resolve(endpoint) : Uri.parse('$url$endpoint'),
      )..followRedirects = false;
      if (web) request.headers['X-Bumiti-Web'] = '1';
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 95));
      if (response.statusCode == 401) onExpired?.call();
      if (response.statusCode != 200) {
        throw FormatException(switch (response.statusCode) {
          429 => 'Máy chủ đang tải bài khác. Thử lại sau.',
          503 => 'Máy chủ chưa bật tải MP3 từ YouTube.',
          504 => 'YouTube phản hồi quá lâu. Thử lại sau.',
          _ => 'Chưa lấy được MP3 từ video này. Hãy thử video công khai khác.',
        });
      }
      await save(response.stream);
    } finally {
      client.close();
    }
  }

  Future<void> logout() async {
    await _send('DELETE', 'session');
  }

  Future<void> changePassword(String currentPassword, String password) async {
    await _send('PUT', 'password', {
      'currentPassword': currentPassword,
      'password': password,
    });
  }

  Future<List<TiLyUser>> users() async {
    final rows = await _send('GET', 'admin/users') as List<dynamic>;
    return rows.cast<Map<String, dynamic>>().map(TiLyUser.fromJson).toList();
  }

  Future<void> create(String username, String password, String role) async {
    await _send('POST', 'admin/users', {
      'username': username,
      'password': password,
      'role': role,
    });
  }

  Future<void> update(TiLyUser user, String role, bool active) async {
    await _send('PUT', 'admin/users/${user.id}', {
      'role': role,
      'active': active,
    });
  }

  Future<void> reset(TiLyUser user, String password) async {
    await _send('PUT', 'admin/users/${user.id}/password', {
      'password': password,
    });
  }
}
