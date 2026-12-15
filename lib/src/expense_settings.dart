import 'package:material_ui/material_ui.dart';

import 'app_preferences.dart';
import 'tily_account.dart';
import 'tily_admin.dart';
import 'tily_sign_in.dart';

class ExpenseSettings extends StatelessWidget {
  const ExpenseSettings({
    super.key,
    required this.preferences,
    required this.onRemoveSamples,
    this.account,
    this.onWebSignOut,
  });

  final AppPreferences? preferences;
  final VoidCallback? onRemoveSamples;
  final TiLySession? account;
  final Future<void> Function()? onWebSignOut;

  Future<void> _change(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Chưa lưu được cài đặt.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = preferences;
    final member = account;
    final connection = settings?.connection;
    final cloud = connection != null || member != null || onWebSignOut != null;
    final signOut = onWebSignOut ?? (settings?.disconnect);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Text('Hiển thị', style: Theme.of(context).textTheme.titleLarge),
        SwitchListTile(
          title: const Text('Mở app vào Lịch'),
          value: settings?.openCalendar ?? false,
          onChanged: settings == null
              ? null
              : (value) =>
                    _change(context, () => settings.setOpenCalendar(value)),
        ),
        SwitchListTile(
          title: const Text('Hiện tổng chi chung'),
          value: settings?.showSharedTotal ?? true,
          onChanged: settings == null
              ? null
              : (value) =>
                    _change(context, () => settings.setShowSharedTotal(value)),
        ),
        const Divider(),
        Text(
          'Tài khoản và dữ liệu',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        ListTile(
          leading: Icon(
            cloud ? Icons.cloud_done_outlined : Icons.phone_android_rounded,
          ),
          title: Text(
            member?.user.username ??
                (cloud ? 'Sổ gia đình' : 'Lưu trên thiết bị'),
          ),
          subtitle: Text(
            member != null
                ? (member.user.isAdmin ? 'Quản trị viên' : 'Thành viên')
                : (cloud
                      ? 'Đang dùng mã gia đình cũ'
                      : 'Chỉ xem được trên máy này'),
          ),
        ),
        if (settings?.allowCloud == true)
          ListTile(
            leading: const Icon(Icons.login),
            title: Text(member == null ? 'Đăng nhập TiLy' : 'Đổi tài khoản'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (routeContext) => TiLySignIn(
                  initialUrl: connection?.url,
                  onSignIn: (session) async {
                    await settings!.signIn(session);
                    if (routeContext.mounted) Navigator.pop(routeContext);
                  },
                ),
              ),
            ),
          ),
        if (member != null) ...[
          if (member.user.isAdmin)
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('Quản trị tài khoản'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => TiLyAdmin(session: member),
                ),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.key_outlined),
            title: const Text('Đổi mật khẩu'),
            onTap: () async {
              final changed = await showDialog<bool>(
                context: context,
                builder: (_) => TiLyChangePassword(client: member.client),
              );
              if (changed == true && context.mounted && signOut != null) {
                await _change(context, signOut);
              }
            },
          ),
        ],
        if (cloud && signOut != null)
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(
              member == null && onWebSignOut == null
                  ? 'Quay về sổ trên thiết bị'
                  : 'Đăng xuất',
            ),
            onTap: () => _change(context, signOut),
          ),
        if (onRemoveSamples != null)
          ListTile(
            leading: const Icon(Icons.delete_sweep_outlined),
            title: const Text('Xóa dữ liệu mẫu'),
            onTap: onRemoveSamples,
          ),
      ],
    );
  }
}
