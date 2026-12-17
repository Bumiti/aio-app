import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'aio_ui.dart';
import 'app_preferences.dart';
import 'expense.dart';
import 'expense_categories.dart';
import 'tily_account.dart';
import 'tily_admin.dart';
import 'tily_files.dart';
import 'tily_music.dart';
import 'tily_profile.dart';
import 'tily_theme.dart';
import 'tily_update_ui.dart';
import 'tily_vault.dart';

class ExpenseSettings extends StatelessWidget {
  const ExpenseSettings({
    super.key,
    required this.preferences,
    required this.onRemoveSamples,
    required this.categories,
    required this.onCategoriesChanged,
    this.account,
    this.onSignOut,
    this.onProfileSaved,
    this.showTools = true,
  });

  final AppPreferences? preferences;
  final VoidCallback? onRemoveSamples;
  final TiLySession? account;
  final Future<void> Function()? onSignOut;
  final ValueChanged<TiLyUser>? onProfileSaved;
  final bool showTools;
  final List<ExpenseCategory> categories;
  final ValueChanged<List<ExpenseCategory>> onCategoriesChanged;

  Future<void> _change(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chưa lưu được. Bạn thử lại nhé.')),
        );
      }
    }
  }

  void _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final settings = preferences;
    final member = account;
    final signOut = onSignOut;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        if (member != null && showTools) ...[
          ListTile(
            leading: CircleAvatar(
              child: Text(member.user.name.characters.first.toUpperCase()),
            ),
            title: Text(member.user.name),
            subtitle: Text(member.user.roleLabel),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(
              context,
              TiLyProfile(session: member, onSaved: onProfileSaved!),
            ),
          ),
          const Divider(),
          const AioSection('Tiện ích'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.label_outline),
                  title: const Text('Danh mục chi tiêu'),
                  onTap: () => _open(
                    context,
                    ExpenseCategories(
                      initial: categories,
                      client: member.client,
                      onChanged: onCategoriesChanged,
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.password_outlined),
                  title: const Text('Kho mật khẩu'),
                  subtitle: kIsWeb
                      ? const Text('Mở All in one trên điện thoại để dùng kho')
                      : null,
                  onTap: kIsWeb
                      ? null
                      : () => _open(context, TiLyVault(session: member)),
                ),
                ListTile(
                  leading: const Icon(Icons.library_music_outlined),
                  title: const Text('Thư viện nhạc'),
                  onTap: () => _open(context, TiLyMusic(session: member)),
                ),
                ListTile(
                  leading: const Icon(Icons.folder_copy_outlined),
                  title: const Text('Tệp và ảnh'),
                  onTap: () => _open(context, TiLyFiles(user: member.user)),
                ),
              ],
            ),
          ),
        ],
        if (settings != null) ...[
          const AioSection('Giao diện'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.dark_mode_outlined),
                    title: const Text('Giao diện tối'),
                    value: Theme.of(context).brightness == Brightness.dark,
                    onChanged: (dark) => _change(
                      context,
                      () => settings.setThemeMode(
                        dark ? ThemeMode.dark : ThemeMode.light,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Màu chủ đạo',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  TiLySwatches(
                    selected: settings.accent,
                    onSelect: (color) =>
                        _change(context, () => settings.setAccent(color)),
                  ),
                ],
              ),
            ),
          ),
        ],
        const AioSection('Chi tiêu'),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Mở lịch trước'),
                value: settings?.openCalendar ?? false,
                onChanged: settings == null
                    ? null
                    : (value) => _change(
                        context,
                        () => settings.setOpenCalendar(value),
                      ),
              ),
              if (member?.user.isGuest != true)
                SwitchListTile(
                  title: const Text('Hiện tổng chi chung'),
                  value: settings?.showSharedTotal ?? true,
                  onChanged: settings == null
                      ? null
                      : (value) => _change(
                          context,
                          () => settings.setShowSharedTotal(value),
                        ),
                ),
            ],
          ),
        ),
        if (member != null) ...[
          const AioSection('Tài khoản'),
          Card(
            child: Column(
              children: [
                if (member.user.isAdmin)
                  ListTile(
                    leading: const Icon(Icons.admin_panel_settings_outlined),
                    title: const Text('Quản trị tài khoản'),
                    onTap: () => _open(context, TiLyAdmin(session: member)),
                  ),
                ListTile(
                  leading: const Icon(Icons.key_outlined),
                  title: const Text('Đổi mật khẩu đăng nhập'),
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
                if (signOut != null)
                  ListTile(
                    textColor: Theme.of(context).colorScheme.error,
                    iconColor: Theme.of(context).colorScheme.error,
                    leading: const Icon(Icons.logout),
                    title: const Text('Đăng xuất'),
                    onTap: () => _change(context, signOut),
                  ),
                const TiLyUpdateTile(),
              ],
            ),
          ),
        ],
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
