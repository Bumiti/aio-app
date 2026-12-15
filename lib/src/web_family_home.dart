import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'app_preferences.dart';
import 'cloud_expense_store.dart';
import 'expense_home.dart';
import 'legacy_family_home.dart';
import 'tily_account.dart';
import 'tily_sign_in.dart';

class WebFamilyHome extends StatefulWidget {
  const WebFamilyHome({super.key, required this.preferences});
  final AppPreferences preferences;

  @override
  State<WebFamilyHome> createState() => _WebFamilyHomeState();
}

class _WebFamilyHomeState extends State<WebFamilyHome> {
  final _client = const TiLyAccountClient();
  final _store = CloudExpenseStore.web();
  TiLySession? _account;
  bool _loading = true;
  bool _legacy = false;
  bool _legacyAllowed = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final user = await _client.me();
      if (mounted) setState(() => _account = TiLySession(user, _client));
    } catch (_) {
      try {
        final response = await http
            .get(
              Uri.base.resolve('/api/web/session'),
              headers: {'X-Bumiti-Web': '1'},
            )
            .timeout(const Duration(seconds: 8));
        if (mounted) {
          setState(() {
            _legacyAllowed =
                response.statusCode == 204 || response.statusCode == 401;
            _legacy = response.statusCode == 204;
          });
        }
      } catch (_) {
        // Sign-in remains available after a connection error.
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signOut() async {
    await _client.logout();
    if (mounted) setState(() => _account = null);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final account = _account;
    if (account == null && _legacy) {
      return LegacyFamilyHome(
        preferences: widget.preferences,
        onExit: () => setState(() => _legacy = false),
      );
    }
    if (account == null) {
      return TiLySignIn(
        web: true,
        onLegacy: _legacyAllowed ? () => setState(() => _legacy = true) : null,
        onSignIn: (session) async {
          // Confirm Safari accepted the HttpOnly cookie.
          final user = await _client.me();
          if (mounted) setState(() => _account = TiLySession(user, _client));
        },
      );
    }
    return ExpenseHome(
      store: _store,
      preferences: widget.preferences,
      account: account,
      onWebSignOut: _signOut,
    );
  }
}
