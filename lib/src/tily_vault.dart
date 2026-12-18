import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import 'aio_ui.dart';
import 'tily_account.dart';
import 'tily_theme.dart';

const _privateClipboard = MethodChannel('tily/private_clipboard');

class TiLyVault extends StatefulWidget {
  const TiLyVault({super.key, required this.session});
  final TiLySession session;

  @override
  State<TiLyVault> createState() => _TiLyVaultState();
}

class _TiLyVaultState extends State<TiLyVault> with WidgetsBindingObserver {
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  late final _key = 'tily.vault.${widget.session.user.id}';
  String _query = '';
  final _password = TextEditingController();
  List<_Secret>? _entries;
  bool _busy = false;
  String? _error;
  int _lockGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _password.dispose();
    _protectScreen(false);
    super.dispose();
  }

  Future<void> _protectScreen(bool enabled) async {
    try {
      await _privateClipboard.invokeMethod<void>('protectScreen', enabled);
    } on MissingPluginException {
      // Some non-mobile development targets do not support this screen flag.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _lock();
    }
  }

  void _lock() {
    _lockGeneration++;
    _password.clear();
    if (_entries != null) {
      final route = ModalRoute.of(context);
      Navigator.of(context)
          .popUntil((current) => current == route || current.isFirst);
    }
    setState(() {
      _entries = null;
      _query = '';
      _error = null;
    });
  }

  Future<void> _unlock() async {
    if (_busy || _password.text.isEmpty) return;
    final generation = _lockGeneration;
    final password = _password.text;
    _password.clear();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.client.verifyPassword(password);
      final raw = await _storage.read(key: _key);
      final entries = raw == null
          ? <_Secret>[]
          : (jsonDecode(raw) as List<dynamic>)
                .cast<Map<String, dynamic>>()
                .map(_Secret.fromJson)
                .toList();
      if (!mounted || generation != _lockGeneration) return;
      await _protectScreen(true);
      if (mounted && generation == _lockGeneration) {
        setState(() => _entries = entries);
      }
    } on TiLyAccountError catch (error) {
      if (mounted && generation == _lockGeneration) {
        setState(
          () => _error = error.status == 403
              ? 'Mật khẩu All in one chưa đúng.'
              : 'Chưa xác thực được. Bạn thử lại nhé.',
        );
      }
    } catch (_) {
      if (mounted && generation == _lockGeneration) {
        setState(() => _error = 'Chưa mở được kho mật khẩu.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([_Secret? entry]) async {
    if (_busy) return;
    final result = await showDialog<_Secret>(
      context: context,
      builder: (_) => _SecretEditor(entry: entry),
    );
    final entries = _entries;
    if (!mounted || result == null || entries == null) return;
    await _save([...entries.where((item) => item.id != result.id), result]);
  }

  Future<void> _delete(_Secret entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Xóa “${entry.label}”?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    final entries = _entries;
    if (mounted && confirmed == true && entries != null) {
      await _save(entries.where((item) => item.id != entry.id).toList());
    }
  }

  Future<void> _save(List<_Secret> entries) async {
    if (_busy) return;
    final generation = _lockGeneration;
    setState(() => _busy = true);
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode(entries.map((item) => item.toJson()).toList()),
      );
      if (mounted && generation == _lockGeneration) {
        setState(() => _entries = entries);
      }
    } catch (_) {
      if (mounted) _message('Chưa lưu được kho mật khẩu.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(String value, {required bool sensitive}) async {
    try {
      if (sensitive) {
        await _privateClipboard.invokeMethod<void>('copy', value);
      } else {
        await Clipboard.setData(ClipboardData(text: value));
      }
      if (mounted) {
        _message(
          sensitive ? 'Đã sao chép mật khẩu.' : 'Đã sao chép tên đăng nhập.',
        );
      }
    } catch (_) {
      if (mounted) _message('Chưa sao chép được.');
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kho mật khẩu'),
        actions: [
          if (entries != null)
            IconButton(
              onPressed: _lock,
              icon: const Icon(Icons.lock_outline),
              tooltip: 'Khóa kho',
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: AioStyle.content,
            children: [
              if (entries == null) ...[
                const AioStateView(
                  'Kho đang khóa',
                  icon: Icons.lock_outline,
                  detail:
                      'Nhập mật khẩu All in one để mở kho trên thiết bị này.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  enabled: !_busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  onSubmitted: (_) => _unlock(),
                  decoration: const InputDecoration(
                    labelText: 'Mật khẩu All in one',
                  ),
                ),
                if (_error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _unlock,
                  child: Text(_busy ? 'Đang xác thực…' : 'Mở khóa'),
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: _busy ? null : _edit,
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm mật khẩu'),
                ),
                const SizedBox(height: 12),
                if (entries.isNotEmpty)
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'Tìm tên miền hoặc tài khoản',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) =>
                        setState(() => _query = v.toLowerCase().trim()),
                  ),
                if (entries.isEmpty)
                  const AioStateView(
                    'Kho chưa có mật khẩu',
                    icon: Icons.key_outlined,
                  ),
                const SizedBox(height: 12),
                for (final entry in entries.where(
                  (e) => '${e.label} ${e.login}'.toLowerCase().contains(_query),
                ))
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(entry.label),
                      subtitle: entry.login.isEmpty ? null : Text(entry.login),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: () =>
                                _copy(entry.password, sensitive: true),
                            icon: const Icon(Icons.copy_outlined),
                            tooltip: 'Sao chép mật khẩu',
                          ),
                          PopupMenuButton<String>(
                            enabled: !_busy,
                            onSelected: (action) {
                              switch (action) {
                                case 'edit':
                                  _edit(entry);
                                case 'delete':
                                  _delete(entry);
                                case 'copy':
                                  _copy(entry.login, sensitive: false);
                              }
                            },
                            itemBuilder: (_) => [
                              if (entry.login.isNotEmpty)
                                const PopupMenuItem(
                                  value: 'copy',
                                  child: Text('Sao chép tên đăng nhập'),
                                ),
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Sửa'),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Xóa'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Secret {
  const _Secret(this.id, this.label, this.login, this.password);

  factory _Secret.fromJson(Map<String, dynamic> json) => _Secret(
    json['id'] as String,
    json['label'] as String,
    json['login'] as String,
    json['password'] as String,
  );

  final String id;
  final String label;
  final String login;
  final String password;

  Map<String, String> toJson() => {
    'id': id,
    'label': label,
    'login': login,
    'password': password,
  };
}

String? _domain(String value) {
  final text = value.trim().toLowerCase();
  final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  if (uri == null ||
      !['http', 'https'].contains(uri.scheme) ||
      uri.userInfo.isNotEmpty ||
      !uri.host.contains('.') ||
      uri.host
          .split('.')
          .any((s) => s.isEmpty || !RegExp(r'^[a-z0-9-]+$').hasMatch(s))) {
    return null;
  }
  return uri.host;
}

class _SecretEditor extends StatefulWidget {
  const _SecretEditor({this.entry});
  final _Secret? entry;

  @override
  State<_SecretEditor> createState() => _SecretEditorState();
}

class _SecretEditorState extends State<_SecretEditor> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.entry?.label);
  late final _login = TextEditingController(text: widget.entry?.login);
  late final _secret = TextEditingController(text: widget.entry?.password);
  bool _obscure = true;

  @override
  void dispose() {
    _label.dispose();
    _login.dispose();
    _secret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.entry == null ? 'Thêm mật khẩu' : 'Sửa mật khẩu'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _label,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Tên miền',
              hintText: 'example.com',
              counterText: '',
            ),
            validator: (value) =>
                _domain(value!) == null && widget.entry?.label != value
                ? 'Nhập tên miền, ví dụ example.com.'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _login,
            validator: (value) =>
                value!.trim().isEmpty ? 'Nhập tên tài khoản.' : null,
            maxLength: 160,
            decoration: const InputDecoration(
              labelText: 'Tài khoản',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _secret,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 512,
            decoration: InputDecoration(
              labelText: 'Mật khẩu',
              counterText: '',
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            validator: (value) => value!.isEmpty ? 'Nhập mật khẩu.' : null,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(
              context,
              _Secret(
                widget.entry?.id ?? const Uuid().v4(),
                _domain(_label.text) ?? _label.text.trim(),
                _login.text.trim(),
                _secret.text,
              ),
            );
          }
        },
        child: const Text('Lưu'),
      ),
    ],
  );
}
