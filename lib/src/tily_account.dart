import 'dart:convert';

import 'package:http/http.dart' as http;

class TiLyUser {
  const TiLyUser(this.id, this.username, this.role, this.active);

  factory TiLyUser.fromJson(Map<String, dynamic> data) => TiLyUser(
    data['id'] as String,
    data['username'] as String,
    data['role'] as String,
    data['active'] as bool,
  );

  final String id;
  final String username;
  final String role;
  final bool active;
  bool get isAdmin => role == 'admin';

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'role': role,
    'active': active,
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
  const TiLyAccountClient({this.url, this.token});
  final String? url;
  final String? token;
  bool get web => url == null;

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
        throw TiLyAccountError(response.statusCode);
      }
      return response.bodyBytes.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes));
    } finally {
      client.close();
    }
  }

  Future<TiLySession> login(String username, String password) async {
    final result = await _send('POST', 'login', {
      'username': username,
      'password': password,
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
