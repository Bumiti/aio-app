import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'app_preferences.dart';
import 'cloud_expense_store.dart';
import 'expense_home.dart';

class LegacyFamilyHome extends StatefulWidget {
  const LegacyFamilyHome({
    super.key,
    required this.preferences,
    required this.onExit,
  });

  final AppPreferences preferences;
  final VoidCallback onExit;

  @override
  State<LegacyFamilyHome> createState() => _LegacyFamilyHomeState();
}

class _LegacyFamilyHomeState extends State<LegacyFamilyHome> {
  final _code = TextEditingController();
  final _store = CloudExpenseStore.web();
  bool _signedIn = false;
  bool _waiting = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<int> _session(String method, {String? key}) async {
    final client = http.Client();
    try {
      final request = http.Request(method, Uri.base.resolve('/api/web/session'))
        ..followRedirects = false
        ..headers['X-Bumiti-Web'] = '1';
      if (key != null) request.headers['Authorization'] = 'Bearer $key';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 90));
      await response.stream.drain<void>().timeout(const Duration(seconds: 10));
      return response.statusCode;
    } finally {
      client.close();
    }
  }

  Future<void> _checkSession() async {
    try {
      final status = await _session('GET');
      if (!mounted) return;
      setState(() {
        _signedIn = status == 204;
        _waiting = false;
        _error = status == 204 || status == 401
            ? null
            : 'Chưa kết nối được với sổ gia đình.';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _waiting = false;
          _error = 'Chưa kết nối được với sổ gia đình.';
        });
      }
    }
  }

  Future<void> _signIn() async {
    if (_waiting) return;
    final key = _code.text.trim();
    if (key.isEmpty) {
      setState(() => _error = 'Nhập mã gia đình để mở sổ.');
      return;
    }
    setState(() {
      _waiting = true;
      _error = null;
    });
    try {
      final status = await _session('POST', key: key);
      if (!mounted) return;
      if (status == 401) {
        setState(() => _error = 'Mã gia đình chưa đúng.');
      } else if (status == 204 && await _session('GET') == 204) {
        if (!mounted) return;
        _code.clear();
        setState(() => _signedIn = true);
      } else if (mounted) {
        setState(
          () => _error =
              'Chưa mở được sổ. Hãy kiểm tra kết nối và cho phép cookie.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa kết nối được. Bạn thử lại nhé.');
      }
    } finally {
      if (mounted) setState(() => _waiting = false);
    }
  }

  Future<void> _signOut() async {
    if (await _session('DELETE') != 204) throw StateError('Unable to sign out');
    if (mounted) widget.onExit();
  }

  @override
  Widget build(BuildContext context) {
    if (_signedIn) {
      return ExpenseHome(
        store: _store,
        preferences: widget.preferences,
        onWebSignOut: _signOut,
      );
    }
    return Scaffold(
      appBar: AppBar(leading: BackButton(onPressed: widget.onExit)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 44,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'TiLy',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Nhập mã để mở sổ chi tiêu gia đình.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _code,
                      enabled: !_waiting,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) => _signIn(),
                      decoration: InputDecoration(
                        labelText: 'Mã gia đình',
                        errorText: _error,
                        errorMaxLines: 3,
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: _waiting ? null : _signIn,
                      child: Text(
                        _waiting ? 'Đang kết nối…' : 'Mở sổ gia đình',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
