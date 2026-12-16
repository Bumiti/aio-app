import 'package:material_ui/material_ui.dart';

import 'cloud_expense_store.dart';
import 'tily_account.dart';

class TiLySignIn extends StatefulWidget {
  const TiLySignIn({
    super.key,
    required this.onSignIn,
    this.initialUrl,
    this.web = false,
  });

  final Future<void> Function(TiLySession) onSignIn;
  final String? initialUrl;
  final bool web;

  @override
  State<TiLySignIn> createState() => _TiLySignInState();
}

class _TiLySignInState extends State<TiLySignIn> {
  late final _url = TextEditingController(text: widget.initialUrl);
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final url = widget.web ? null : CloudConnection.validateUrl(_url.text);
      final session = await TiLyAccountClient(url: url)
          .login(_username.text.trim(), _password.text);
      if (!mounted) return;
      _password.clear();
      await widget.onSignIn(session);
    } on TiLyAccountError catch (error) {
      if (!mounted) return;
      setState(
        () => _error = switch (error.status) {
          401 => 'Tên đăng nhập hoặc mật khẩu chưa đúng.',
          429 => 'Bạn thử đăng nhập nhiều lần. Thử lại sau một phút.',
          _ => 'Chưa đăng nhập được. Bạn thử lại nhé.',
        },
      );
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Chưa kết nối được với All in one. Bạn thử lại nhé.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.web ? null : AppBar(title: const Text('Đăng nhập')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: AutofillGroup(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.asset(
                          'assets/tily-logo.png',
                          width: 74,
                          height: 74,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'All in one',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _username,
                      enabled: !_busy,
                      autofillHints: const [AutofillHints.username],
                      autocorrect: false,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Tên đăng nhập',
                      ),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? 'Nhập tên đăng nhập.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _signIn(),
                      decoration: const InputDecoration(labelText: 'Mật khẩu'),
                      validator: (value) =>
                          (value ?? '').isEmpty ? 'Nhập mật khẩu.' : null,
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: _busy ? null : _signIn,
                      child: Text(_busy ? 'Đang đăng nhập…' : 'Đăng nhập'),
                    ),
                    if (!widget.web)
                      ExpansionTile(
                        title: const Text('Cài đặt máy chủ'),
                        childrenPadding: const EdgeInsets.only(bottom: 8),
                        maintainState: true,
                        children: [
                          TextFormField(
                            controller: _url,
                            enabled: !_busy,
                            autocorrect: false,
                            keyboardType: TextInputType.url,
                            decoration: const InputDecoration(
                              labelText: 'Địa chỉ All in one',
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
