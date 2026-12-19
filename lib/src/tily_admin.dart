import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'activity_view.dart';
import 'admin_server_dialog.dart';
import 'app_preferences.dart';
import 'aio_ui.dart';
import 'tily_account.dart';
import 'tily_theme.dart';

String _accountError(Object error) => error is TiLyAccountError
    ? switch (error.status) {
        400 => 'Kiểm tra lại thông tin đã nhập.',
        401 => 'Phiên đã hết. Hãy đăng nhập lại.',
        403 => 'Tài khoản này không có quyền quản trị.',
        409 => 'Tên đã được dùng hoặc thao tác không còn hợp lệ.',
        429 => 'Đợi một phút rồi thử lại.',
        _ => 'Chưa xử lý được yêu cầu.',
      }
    : 'Chưa kết nối được với All in one.';

class TiLyAdmin extends StatefulWidget {
  const TiLyAdmin({super.key, required this.session, this.preferences});
  final AppPreferences? preferences;
  final TiLySession session;

  @override
  State<TiLyAdmin> createState() => _TiLyAdminState();
}

class _TiLyAdminState extends State<TiLyAdmin> {
  late Future<List<TiLyUser>> _users = widget.session.client.users();

  void _reload() => setState(() {
    _users = widget.session.client.users();
  });

  Future<void> _edit([TiLyUser? user]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _UserDialog(client: widget.session.client, user: user),
    );
    if (mounted && saved == true) _reload();
  }

  Future<void> _reset(TiLyUser user) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _PasswordDialog(
        title: 'Đặt lại mật khẩu',
        action: (_, password) => widget.session.client.reset(user, password),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Quản trị tài khoản'),
      bottom: !widget.session.user.personalLedger
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(56),
              child: TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ActivityView(widget.session.client),
                  ),
                ),
                icon: const Icon(Icons.monitor_heart_outlined),
                label: const Text('Hoạt động và log API'),
              ),
            ),
      actions: [
        if (!kIsWeb &&
            widget.session.user.isAdmin &&
            widget.session.user.active &&
            widget.preferences != null)
          IconButton(
            tooltip: 'Cài đặt máy chủ',
            icon: const Icon(Icons.dns_outlined),
            onPressed: () async {
              final saved = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => AdminServerDialog(
                  session: widget.session,
                  preferences: widget.preferences!,
                ),
              );
              if (saved == true && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Đã lưu máy chủ cho lần đăng nhập sau.'),
                  ),
                );
              }
            },
          ),
        IconButton(
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
          tooltip: 'Tải lại',
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: FutureBuilder<List<TiLyUser>>(
          future: _users,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const AioLoading(label: 'Đang tải tài khoản…');
            }
            if (snapshot.hasError) {
              return Center(
                child: SingleChildScrollView(
                  child: AioStateView(
                    _accountError(snapshot.error!),
                    onRetry: _reload,
                  ),
                ),
              );
            }
            final users = snapshot.data!;
            return ListView(
              padding: AioStyle.content,
              children: [
                FilledButton.icon(
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.person_add_outlined),
                  label: const Text('Thêm tài khoản'),
                ),
                const SizedBox(height: 16),
                for (final user in users)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: AioIcon(
                        user.isAdmin
                            ? Icons.admin_panel_settings_outlined
                            : Icons.person_outline,
                      ),
                      title: Text(
                        user.username,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${user.roleLabel} · ${user.active ? 'Đang hoạt động' : 'Đã khóa'}',
                      ),
                      trailing: user.id == widget.session.user.id
                          ? const Text('Bạn')
                          : PopupMenuButton<String>(
                              tooltip: 'Quản lý ${user.username}',
                              onSelected: (action) =>
                                  action == 'edit' ? _edit(user) : _reset(user),
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Sửa quyền và trạng thái'),
                                ),
                                if (!user.emailVerified)
                                  const PopupMenuItem(
                                    value: 'reset',
                                    child: Text('Đặt lại mật khẩu'),
                                  ),
                              ],
                            ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _UserDialog extends StatefulWidget {
  const _UserDialog({required this.client, this.user});
  final TiLyAccountClient client;
  final TiLyUser? user;

  @override
  State<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends State<_UserDialog> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  late String _role = widget.user?.role ?? 'guest';
  late bool _active = widget.user?.active ?? true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = widget.user;
      if (user == null) {
        await widget.client.create(
          _username.text.trim(),
          _password.text,
          _role,
        );
      } else {
        await widget.client.update(user, _role, _active);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _accountError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(widget.user?.username ?? 'Thêm tài khoản'),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.user == null) ...[
                TextFormField(
                  controller: _username,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'Tên đăng nhập'),
                  validator: (value) =>
                      !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{2,31}$')
                          .hasMatch((value ?? '').trim())
                      ? 'Dùng 3–32 ký tự Latin, số, dấu chấm, gạch ngang hoặc gạch dưới.'
                      : null,
                ),
                const SizedBox(height: 12),
                _passwordField(_password, 'Mật khẩu ban đầu', _busy),
                const SizedBox(height: 12),
              ],
              DropdownButtonFormField<String>(
                initialValue: _role,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Quyền'),
                items: const [
                  DropdownMenuItem(
                    value: 'guest',
                    child: Text('Khách (Guest)'),
                  ),
                  DropdownMenuItem(value: 'member', child: Text('Thành viên')),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _role = value!),
              ),
              const SizedBox(height: 8),
              Text(
                _role == 'guest'
                    ? 'Khách chỉ dùng sổ và danh mục của tài khoản mình.'
                    : 'Có sổ riêng và có thể mời người khác chia sẻ chi tiêu.',
              ),
              if (widget.user != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cho phép đăng nhập'),
                  value: _active,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _active = value),
                ),
              if (_error != null) Text(_error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Đang lưu…' : 'Lưu'),
        ),
      ],
    ),
  );
}

class TiLyChangePassword extends StatelessWidget {
  const TiLyChangePassword({super.key, required this.client});
  final TiLyAccountClient client;

  @override
  Widget build(BuildContext context) => _PasswordDialog(
    title: 'Đổi mật khẩu',
    own: true,
    action: (current, password) => client.changePassword(current, password),
  );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({
    required this.title,
    required this.action,
    this.own = false,
  });
  final String title;
  final Future<void> Function(String, String) action;
  final bool own;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.action(_current.text, _password.text);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error =
              widget.own && error is TiLyAccountError && error.status == 400
              ? 'Mật khẩu hiện tại chưa đúng.'
              : _accountError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.own) ...[
                _passwordField(_current, 'Mật khẩu hiện tại', _busy),
                const SizedBox(height: 12),
              ],
              _passwordField(_password, 'Mật khẩu mới', _busy),
              const SizedBox(height: 8),
              const Text(
                'Đổi mật khẩu sẽ đăng xuất tài khoản trên mọi thiết bị.',
              ),
              if (_error != null) Text(_error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Đang lưu…' : 'Lưu'),
        ),
      ],
    ),
  );
}

Widget _passwordField(
  TextEditingController controller,
  String label,
  bool busy,
) => TextFormField(
  controller: controller,
  enabled: !busy,
  obscureText: true,
  autocorrect: false,
  enableSuggestions: false,
  decoration: InputDecoration(labelText: label),
  validator: (value) => value == null || value.length < 12 || value.length > 128
      ? 'Dùng mật khẩu từ 12 đến 128 ký tự.'
      : null,
);
