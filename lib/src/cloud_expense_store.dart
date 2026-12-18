import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'expense.dart';
import 'expense_store.dart';

class CloudConnection {
  const CloudConnection(this.url, this.key);

  factory CloudConnection.parse(String url, String key) {
    final origin = validateUrl(url);
    if (key.trim().length < 32 || RegExp(r'\s').hasMatch(key.trim())) {
      throw const FormatException(
        'Mã gia đình phải có ít nhất 32 ký tự và không có dấu cách.',
      );
    }
    return CloudConnection(origin, key.trim());
  }

  static String validateUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    final localHttp =
        kDebugMode &&
        uri?.scheme == 'http' &&
        const {'127.0.0.1', 'localhost', '10.0.2.2'}.contains(uri?.host);
    if (uri == null ||
        (uri.scheme != 'https' && !localHttp) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const FormatException(
        'Nhập địa chỉ HTTPS của máy chủ, không kèm đường dẫn.',
      );
    }
    return uri.replace(path: '').toString();
  }

  final String url;
  final String key;
}

class CloudExpenseStore implements ExpenseStore {
  CloudExpenseStore(this.connection, {this.onExpired});

  CloudExpenseStore.web({this.onExpired}) : connection = null;

  final CloudConnection? connection;
  final void Function()? onExpired;

  Future<http.Response> _request(
    String method,
    String suffix, [
    Map<String, Object?>? body,
  ]) async {
    final client = http.Client();
    try {
      final mobile = connection;
      final request = http.Request(
        method,
        mobile == null
            ? Uri.base.resolve('/api/expenses$suffix?catalog=true')
            : Uri.parse('${mobile.url}/api/expenses$suffix?catalog=true'),
      )..followRedirects = false;
      if (mobile == null) {
        request.headers['X-Bumiti-Web'] = '1';
      } else {
        request.headers['Authorization'] = 'Bearer ${mobile.key}';
      }
      if (body != null) {
        request.headers['Content-Type'] = 'application/json; charset=utf-8';
        request.body = jsonEncode(body);
      }
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 90));
      if (response.statusCode == 401) {
        onExpired?.call();
        if (mobile == null) {
          throw const FormatException(
            'Phiên đăng nhập đã hết. Đăng nhập lại để tiếp tục.',
          );
        }
        throw const FormatException('Phiên đã hết hạn hoặc chưa có quyền.');
      }
      if (response.statusCode == 404 || response.statusCode == 409) {
        throw const FormatException(
          'Khoản chi đã thay đổi. Hãy quay lại và tải lại danh sách.',
        );
      }
      if (response.statusCode < 200 || response.statusCode > 299) {
        throw const FormatException('Máy chủ chưa xử lý được yêu cầu.');
      }
      return response;
    } finally {
      client.close();
    }
  }

  @override
  Future<List<Expense>> load() async {
    final response = await _request('GET', '');
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as List;
    return data
        .cast<Map<String, dynamic>>()
        .map(
          (row) => Expense(
            remoteId: row['id'] as String,
            date: DateTime.parse(row['date'] as String),
            title: row['title'] as String,
            amountVnd: row['amountVnd'] as int,
            category: ExpenseCategory.byName(row['category'] as String),
            book: ExpenseBook.values.byName(row['book'] as String),
            shared: row['shared'] as bool,
            note: row['note'] as String,
            recurrence: row['recurrence'] as String? ?? 'none',
          ),
        )
        .toList();
  }

  @override
  Future<void> save(Expense expense) async {
    final id = expense.remoteId ?? expense.requestId!;
    final editing = expense.remoteId != null;
    await _request(editing ? 'PUT' : 'POST', editing ? '/$id' : '', {
      'id': id,
      'date': dateKey(expense.date),
      'title': expense.title,
      'amountVnd': expense.amountVnd,
      'category': expense.category.name,
      'book': expense.book.name,
      'shared': expense.shared,
      'note': expense.note,
      'recurrence': expense.recurrence,
    });
  }

  @override
  Future<void> remove(Expense expense) async {
    await _request('DELETE', '/${expense.remoteId!}');
  }

  @override
  Future<void> removeSamples() async =>
      throw UnsupportedError('Dữ liệu mẫu chỉ có trên thiết bị.');
}
