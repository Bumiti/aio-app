import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'aio_home.dart';
import 'admin_monitor.dart';
import 'aio_ui.dart';
import 'app_preferences.dart';
import 'cloud_expense_store.dart';
import 'tily_account.dart';
import 'tily_sign_in.dart';
import 'water_reminders.dart';

class TiLySessionHome extends StatefulWidget {
  const TiLySessionHome({super.key, required this.preferences});
  final AppPreferences preferences;

  @override
  State<TiLySessionHome> createState() => _TiLySessionHomeState();
}

class _TiLySessionHomeState extends State<TiLySessionHome>
    with WidgetsBindingObserver {
  TiLySession? _session;
  CloudExpenseStore? _store;
  bool _starting = true;
  bool _failed = false;
  bool _checking = false;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _restore() async {
    setState(() {
      _starting = true;
      _failed = false;
    });
    try {
      final client = await widget.preferences.storedClient();
      if (client != null) {
        final user = await client.me();
        if (mounted) _start(TiLySession(user, client));
      }
    } on TiLyAccountError catch (error) {
      if (error.status == 401) {
        await widget.preferences.forget();
      } else if (mounted) {
        setState(() => _failed = true);
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _start(TiLySession session) {
    final client = TiLyAccountClient(
      url: session.client.url,
      token: session.client.token,
      expectedUser: session.user.id,
      onExpired: _expire,
    );
    final store = session.user.isAdmin
        ? null
        : kIsWeb
        ? CloudExpenseStore.web(onExpired: _expire)
        : CloudExpenseStore(
            CloudConnection(client.url!, client.token!),
            onExpired: _expire,
          );
    setState(() {
      _session = TiLySession(session.user, client);
      _store = store;
    });
  }

  void _expire() {
    if (_signingOut || !mounted || _session == null) return;
    _signOut(revoke: false);
  }

  Future<void> _signOut({bool revoke = true}) async {
    if (_signingOut) return;
    _signingOut = true;
    final client = _session?.client;
    try {
      if (revoke && client != null) {
        try {
          await client.logout();
        } catch (_) {
          if (kIsWeb) rethrow;
        }
      }
      await widget.preferences.forget();
      if (!mounted) return;
      final user = _session?.user.id;
      if (user != null) {
        try {
          await WaterReminders.clear(user);
        } catch (_) {
          /* Logout must still finish without notification permission. */
        }
      }
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      setState(() {
        _session = null;
        _store = null;
      });
    } finally {
      _signingOut = false;
    }
  }

  void _updateUser(TiLyUser user) {
    if (mounted && _session?.user.id == user.id) {
      setState(() => _session = TiLySession(user, _session!.client));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshSession();
  }

  Future<void> _refreshSession() async {
    final session = _session;
    if (session == null || _checking) return;
    _checking = true;
    try {
      final user = await session.client.me();
      if (identical(_session, session)) {
        if (user.id != session.user.id || user.role != session.user.role) {
          _expire();
        } else {
          _updateUser(user);
        }
      }
    } catch (_) {
      // The client handles expired sessions. A temporary outage can be retried.
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_starting) {
      return const Scaffold(
        body: AioLoading(label: 'Đang kiểm tra đăng nhập…'),
      );
    }
    if (_failed) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AioStateView(
                'Chưa kiểm tra được phiên All in one.',
                onRetry: _restore,
              ),
              TextButton(
                onPressed: () async {
                  await widget.preferences.forget();
                  if (mounted) setState(() => _failed = false);
                },
                child: const Text('Đăng nhập lại'),
              ),
            ],
          ),
        ),
      );
    }
    final session = _session;
    if (session == null) {
      return TiLySignIn(
        web: kIsWeb,
        initialUrl: widget.preferences.server,
        onSignIn: (session, remember) async {
          final user = await session.client.me();
          await widget.preferences.remember(
            session.client,
            keepSession: remember,
          );
          if (mounted) _start(TiLySession(user, session.client));
        },
      );
    }
    if (session.user.isAdmin) {
      return AdminMonitor(
        key: ValueKey(session.user.id),
        session: session,
        preferences: widget.preferences,
        onSignOut: _signOut,
      );
    }
    return AioHome(
      key: ValueKey((session.user.id, session.user.role)),
      store: _store!,
      preferences: widget.preferences,
      account: session,
      onSignOut: _signOut,
      onProfileSaved: _updateUser,
    );
  }
}
