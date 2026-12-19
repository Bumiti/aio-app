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
    this.emailVerified = false,
    this.personalLedger = true,
    this.bio = '',
  });

  factory TiLyUser.fromJson(Map<String, dynamic> data) => TiLyUser(
    data['id'] as String,
    data['username'] as String,
    data['role'] as String,
    data['active'] as bool,
    displayName: data['displayName'] as String? ?? '',
    email: data['email'] as String? ?? '',
    emailVerified: data['emailVerified'] == true,
    personalLedger:
        data['personalLedger'] as bool? ?? data.containsKey('emailVerified'),
    bio: data['bio'] as String? ?? '',
  );

  final String id;
  final String username;
  final String role;
  final bool active;
  final String displayName;
  final String email;
  final bool emailVerified, personalLedger;
  final String bio;
  String get name => displayName.isEmpty ? username : displayName;
  bool get isAdmin => role == 'admin';
  bool get isGuest => role == 'guest';
  String get roleLabel => switch (role) {
    'admin' => 'Quản trị viên',
    'guest' => 'Khách (Guest)',
    _ => 'Thành viên',
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'role': role,
    'active': active,
    'displayName': displayName,
    'email': email,
    'emailVerified': emailVerified,
    'personalLedger': personalLedger,
    'bio': bio,
  };
}

class MediaRefusal implements Exception {
  const MediaRefusal(this.message);
  final String message;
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
  const TiLyAccountClient({
    this.url,
    this.token,
    this.onExpired,
    this.expectedUser,
  });
  final String? expectedUser;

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
      if (expectedUser != null &&
          (path.startsWith('daily/') ||
              path.startsWith('circles') ||
              path == 'usage' ||
              path == 'usage/count')) {
        request.headers['X-Aio-User'] = expectedUser!;
      }
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(Duration(seconds: path.startsWith('usage') ? 10 : 90));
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

  Future<void> emailAccess(String step, Map<String, dynamic> values) async {
    await _send('POST', 'email/$step', values);
  }

  Future<List<dynamic>> circles() async =>
      (await _send('GET', 'circles')) as List;

  Future<Map<String, dynamic>> daily(
    String path, {
    String? circle,
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('daily/$path');
    final endpoint = circle == null
        ? uri
        : uri.replace(
            queryParameters: {...uri.queryParameters, 'circle': circle},
          );
    final result = await _send(method, endpoint.toString(), body);
    return result == null ? {} : result as Map<String, dynamic>;
  }

  Future<void> invite(Map<String, dynamic> data, [String? id]) async {
    await _send('POST', id == null ? 'circles' : 'circles?circle=$id', data);
  }

  Future<void> share(
    String id, {
    bool expenses = false,
    bool notes = false,
    bool all = false,
  }) async {
    await _send('PUT', 'circles/$id', {
      'expenses': expenses,
      'notes': notes,
      'all': all,
    });
  }

  Future<void> leave(String id, [String? member]) async {
    await _send(
      'DELETE',
      'circles/$id${member == null ? '' : '?member=$member'}',
    );
  }

  Future<List<dynamic>> sharedExpenses(
    String id,
    DateTime month,
  ) async => (await _send(
    'GET',
    'circles/$id/expenses?month=${month.toIso8601String().substring(0, 10)}',
  )) as List;
  Future<Map<String, dynamic>> activity() async =>
      await _send('GET', 'admin/activity') as Map<String, dynamic>;

  Future<void> reportUsage(Map<String, dynamic> visit) async {
    await _send('POST', 'usage', visit);
  }

  Future<void> countFeature(String feature) async {
    await _send('POST', 'usage/count', {'feature': feature});
  }

  Future<void> deleteUsage() async {
    await _send('DELETE', 'usage');
  }

  Future<Map<String, dynamic>> usageSummary(int days) async =>
      await _send('GET', 'admin/usage?days=$days') as Map<String, dynamic>;

  Future<Map<String, dynamic>> usageHistory(
    int days, {
    String? user,
    String? feature,
    int? before,
  }) async {
    final uri = Uri(
      path: 'admin/usage/history',
      queryParameters: {
        'days': '$days',
        'user': ?user,
        'feature': ?feature,
        if (before != null) 'before': '$before',
      },
    );
    return await _send('GET', uri.toString()) as Map<String, dynamic>;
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

  Future<Map<String, dynamic>?> forecast(double lat, double lon) async =>
      await _send('POST', 'weather', {'latitude': lat, 'longitude': lon})
          as Map<String, dynamic>?;
  Future<Map<String, dynamic>> space(String circle) async =>
      await _send('GET', 'circles/$circle/space') as Map<String, dynamic>;
  Future<void> updateSpace(
    String circle,
    String method,
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    await _send(method, 'circles/$circle/space/$path', data);
  }

  Future<void> downloadMedia(
    String format,
    String id,
    Future<void> Function(Stream<List<int>>) save,
  ) async {
    final client = http.Client();
    try {
      final endpoint = '/api/account/youtube/$id/$format';
      final request = http.Request(
        'GET',
        web ? Uri.base.resolve(endpoint) : Uri.parse('$url$endpoint'),
      )..followRedirects = false;
      if (web) request.headers['X-Bumiti-Web'] = '1';
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 165));
      if (response.statusCode == 401) onExpired?.call();
      if (response.statusCode != 200) {
        String? reason;
        if (response.statusCode == 422) {
          try {
            reason =
                jsonDecode(await response.stream.bytesToString())['reason']
                    as String?;
          } catch (_) {}
        }
        final refusal = switch (reason) {
          'restricted' => 'Video bị giới hạn quyền truy cập.',
          'denied' => 'YouTube không cho máy chủ tải tệp này.',
          'verification' => 'YouTube yêu cầu xác minh trên máy chủ. Bạn vẫn có thể mở video trong YouTube.',
          'throttled' =>
            'YouTube đang giới hạn lượt tải từ máy chủ. Hãy thử lại sau.',
          _ => null,
        };
        if (refusal != null) throw MediaRefusal(refusal);
        throw FormatException(switch (response.statusCode) {
          401 => 'Phiên đã hết. Hãy đăng nhập lại.',
          422 => switch (reason) {
            'converter' => 'Máy chủ chưa chuyển đổi được tệp. Kiểm tra FFmpeg.',
            'timeout' => 'Kết nối YouTube quá lâu. Thử lại sau.',
            'limit' => 'Tệp vượt giới hạn tải.',
            _ => 'Video không khả dụng hoặc vượt giới hạn cho phép. Thử nguồn khác.',
          },
          429 => 'Máy chủ đang tải bài khác. Thử lại sau.',
          503 => 'Máy chủ chưa bật tải tệp từ YouTube.',
          504 => 'YouTube phản hồi quá lâu. Thử lại sau.',
          _ => 'Chưa lấy được tệp từ video này. Hãy thử video công khai khác.',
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
