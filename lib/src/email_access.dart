import 'package:material_ui/material_ui.dart';

import 'aio_ui.dart';
import 'tily_account.dart';

class EmailAccess extends StatefulWidget {
  const EmailAccess(this.client, this.purpose, {super.key, this.email = ''});
  final TiLyAccountClient client;
  final String purpose, email;
  @override
  State<EmailAccess> createState() => _EmailAccessState();
}

class _EmailAccessState extends State<EmailAccess> {
  late final email = TextEditingController(text: widget.email);
  final code = TextEditingController(),
      username = TextEditingController(),
      password = TextEditingController();
  bool sent = false, busy = false, visible = false;
  String? error;
  bool get register => widget.purpose == 'register';
  bool get bind => widget.purpose == 'bind';
  @override
  void dispose() {
    for (final c in [email, code, username, password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit(bool confirm) async {
    if (busy) return;
    final address = email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
      setState(() => error = 'Kiểm tra địa chỉ email.');
      return;
    }
    if (confirm &&
        (code.text.trim().length != 8 ||
            password.text.length < 12 ||
            (register &&
                !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{2,31}$')
                    .hasMatch(username.text.trim())))) {
      setState(
        () => error =
            'Nhập đủ mã 8 số, mật khẩu từ 12 ký tự và kiểm tra tên đăng nhập.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.client.emailAccess(confirm ? 'confirm' : 'send', {
        'email': address,
        'purpose': widget.purpose,
        if (confirm) ...{
          'code': code.text.trim(),
          'username': username.text.trim(),
          'password': password.text,
        },
      });
      if (!mounted) return;
      if (confirm) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              bind
                  ? 'Đã xác minh email.'
                  : register
                  ? 'Đã tạo tài khoản. Mời bạn đăng nhập.'
                  : 'Đã đổi mật khẩu và đăng xuất các thiết bị.',
            ),
          ),
        );
        Navigator.pop(context, bind ? address : username.text.trim());
      } else {
        setState(() {
          sent = true;
          code.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = switch (e) {
            TiLyAccountError(status: 429) =>
              'Vui lòng chờ một phút trước khi gửi lại.',
            TiLyAccountError(status: 409) => 'Tên hoặc email đã được sử dụng.',
            TiLyAccountError(status: 404) =>
              'Máy chủ cần nâng cấp lên 2.0.1 để xác minh email.',
            TiLyAccountError(status: 503) => 'Máy chủ chưa cấu hình gửi email.',
            TiLyAccountError(status: 400) => 'Kiểm tra mã, email và thông tin tài khoản. Mã hết hạn sau 10 phút.',
            _ => 'Chưa kết nối được dịch vụ email. Thử lại sau.',
          },
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        bind
            ? 'Xác minh email'
            : register
            ? 'Đăng ký'
            : 'Quên mật khẩu',
      ),
    ),
    body: AioColumn(
      width: 480,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: AioIcon(Icons.mark_email_unread_outlined, size: 56),
          ),
          const SizedBox(height: 16),
          Text(
            sent
                ? 'Mã xác minh có hiệu lực 10 phút'
                : register
                ? 'Tạo sổ chi tiêu riêng'
                : bind
                ? 'Bảo vệ tài khoản'
                : 'Khôi phục tài khoản',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            sent
                ? 'Kiểm tra cả thư mục spam. Giữ kín mã này.'
                : register
                ? 'Nhập email để nhận mã đăng ký.'
                : bind
                ? 'Email đã xác minh sẽ dùng để khôi phục mật khẩu.'
                : 'Nhập email bạn đã xác minh với tài khoản.',
          ),
          const SizedBox(height: 20),
          TextField(
            controller: email,
            readOnly: busy || sent,
            maxLength: 120,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Email',
              suffixIcon: sent
                  ? IconButton(
                      tooltip: 'Đổi email',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              sent = false;
                              error = null;
                              code.clear();
                            }),
                    )
                  : null,
            ),
          ),
          if (sent) ...[
            TextField(
              controller: code,
              maxLength: 8,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              decoration: const InputDecoration(labelText: 'Mã xác minh'),
            ),
            if (register)
              TextField(
                controller: username,
                maxLength: 32,
                decoration: const InputDecoration(
                  labelText: 'Tên đăng nhập',
                  helperText: '3–32 ký tự gồm chữ không dấu, số, dấu . _ -',
                  helperMaxLines: 3,
                ),
              ),
            TextField(
              controller: password,
              obscureText: !visible,
              maxLength: 128,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: bind ? 'Mật khẩu hiện tại' : 'Mật khẩu mới',
                helperText: 'Từ 12 ký tự',
                suffixIcon: IconButton(
                  tooltip: 'Ẩn hoặc hiện mật khẩu',
                  onPressed: () => setState(() => visible = !visible),
                  icon: Icon(visible ? Icons.visibility_off : Icons.visibility),
                ),
              ),
            ),
          ],
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : () => submit(sent),
            child: Text(
              busy
                  ? 'Đang xử lý…'
                  : !sent
                  ? 'Gửi mã xác minh'
                  : register
                  ? 'Tạo tài khoản'
                  : bind
                  ? 'Xác minh'
                  : 'Đặt lại mật khẩu',
            ),
          ),
          if (sent)
            TextButton(
              onPressed: busy ? null : () => submit(false),
              child: const Text('Gửi lại mã'),
            ),
        ],
      ),
    ),
  );
}
