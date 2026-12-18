import 'package:material_ui/material_ui.dart';

import 'aio_entrance.dart';
import 'cloud_expense_store.dart';
import 'email_access.dart';
import 'tily_account.dart';
import 'tily_theme.dart';

class TiLySignIn extends StatefulWidget {
  const TiLySignIn({
    super.key,
    required this.onSignIn,
    this.initialUrl,
    this.web = false,
  });

  final Future<void> Function(TiLySession, bool) onSignIn;
  final String? initialUrl;
  final bool web;

  @override
  State<TiLySignIn> createState() => _TiLySignInState();
}

class _TiLySignInState extends State<TiLySignIn> {
  late String _url = widget.initialUrl ?? '';
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _showPassword = false;
  bool _remember = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _emailFlow(String purpose) async {
    try {
      final client = TiLyAccountClient(
        url: widget.web ? null : CloudConnection.validateUrl(_url),
      );
      final name = await Navigator.push<String>(
        context,
        MaterialPageRoute(builder: (_) => EmailAccess(client, purpose)),
      );
      if (mounted && name != null) {
        _password.clear();
        if (name.isNotEmpty) _username.text = name;
        setState(() => _error = null);
      }
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _signIn() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final url = widget.web ? null : CloudConnection.validateUrl(_url);
      final session = await TiLyAccountClient(url: url)
          .login(_username.text.trim(), _password.text, remember: _remember);
      if (!mounted) return;
      _password.clear();
      await widget.onSignIn(session, _remember);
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

  Future<void> _configureServer(BuildContext context) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _ServerDialog(initialUrl: _url),
    );
    if (mounted && result != null) {
      setState(() {
        _url = result;
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final typography = theme.textTheme;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.center,
            colors: [
              Color.alphaBlend(
                colors.primary.withValues(alpha: 0.13),
                colors.surface,
              ),
              colors.surface,
            ],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 380;
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 16 : 24,
                        vertical: 24,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: _loginContent(context, typography, colors),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _loginContent(
    BuildContext context,
    TextTheme typography,
    ColorScheme colors,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: _LoginMark()),
        const SizedBox(height: 16),
        Text(
          'All in one',
          textAlign: TextAlign.center,
          style: typography.headlineLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 32),
        AioEntrance(
          delay: 0.22,
          child: Material(
            borderRadius: AioStyle.hero,
            color: colors.surfaceContainerLowest,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: AutofillGroup(
                onDisposeAction: AutofillContextAction.cancel,
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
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
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: !_showPassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _signIn(),
                        decoration: InputDecoration(
                          labelText: 'Mật khẩu',
                          suffixIcon: IconButton(
                            onPressed: _busy
                                ? null
                                : () => setState(
                                    () => _showPassword = !_showPassword,
                                  ),
                            tooltip: _showPassword
                                ? 'Ẩn mật khẩu'
                                : 'Hiện mật khẩu',
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                          ),
                        ),
                        validator: (value) =>
                            (value ?? '').isEmpty ? 'Nhập mật khẩu.' : null,
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text('Lưu đăng nhập'),
                        value: _remember,
                        onChanged: _busy
                            ? null
                            : (value) =>
                                  setState(() => _remember = value ?? false),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _error!,
                              style: TextStyle(color: colors.error),
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        iconAlignment: IconAlignment.end,
                        icon: _busy
                            ? null
                            : const Icon(Icons.arrow_forward_rounded),
                        onPressed: _busy ? null : _signIn,
                        label: Text(_busy ? 'Đang đăng nhập…' : 'Đăng nhập'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              onPressed: _busy ? null : () => _emailFlow('register'),
              child: const Text('Đăng ký'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _emailFlow('reset'),
              child: const Text('Quên mật khẩu?'),
            ),
          ],
        ),
        if (!widget.web) ...[
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: _busy ? null : () => _configureServer(context),
              icon: const Icon(Icons.dns_outlined, size: 18),
              label: const Text('Cài đặt máy chủ'),
            ),
          ),
        ],
      ],
    );
  }
}

class _LoginMark extends StatelessWidget {
  const _LoginMark();

  @override
  Widget build(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: AioStyle.hero,
          child: Image.asset('assets/tily-logo.png', width: 100, height: 100),
        ),
        if (animate)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 540),
                  builder: (_, t, child) {
                    final distance = Curves.easeOutCubic.transform(t);
                    final opacity = t < 0.18 ? t / 0.18 : (1 - t) / 0.82;
                    return Align(
                      alignment: Alignment.center,
                      child: Transform.translate(
                        offset: Offset(12 + 61 * distance, -9 - 55 * distance),
                        child: Opacity(opacity: opacity, child: child),
                      ),
                    );
                  },
                  child: const Icon(
                    Icons.north_east_rounded,
                    size: 37,
                    color: Color(0xffffc363),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ServerDialog extends StatefulWidget {
  const _ServerDialog({required this.initialUrl});

  final String initialUrl;

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  final _form = GlobalKey<FormState>();
  late final _address = TextEditingController(text: widget.initialUrl);

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _save() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _address.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.all(12),
    constraints: const BoxConstraints(maxWidth: 440),
    scrollable: true,
    title: const Text('Cài đặt máy chủ'),
    content: AioEntrance(
      child: Form(
        key: _form,
        child: TextFormField(
          controller: _address,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _save(),
          decoration: const InputDecoration(
            labelText: 'Địa chỉ máy chủ',
            hintText: 'https://…',
            errorMaxLines: 4,
          ),
          validator: (value) {
            try {
              CloudConnection.validateUrl(value ?? '');
              return null;
            } on FormatException catch (error) {
              return error.message;
            }
          },
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(onPressed: _save, child: const Text('Áp dụng')),
    ],
  );
}
