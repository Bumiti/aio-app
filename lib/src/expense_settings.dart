import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app_preferences.dart';
import 'expense.dart';
import 'expense_categories.dart';
import 'tily_account.dart';
import 'tily_admin.dart';
import 'tily_music.dart';
import 'tily_files.dart';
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
  });

  final AppPreferences? preferences;
  final VoidCallback? onRemoveSamples;
  final TiLySession? account;
  final Future<void> Function()? onSignOut;
  final ValueChanged<TiLyUser>? onProfileSaved;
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
    final heading = Theme.of(context).textTheme.titleLarge;
    final signOut = onSignOut;
    final compact =
        MediaQuery.sizeOf(context).width < 380 ||
        MediaQuery.textScalerOf(context).scale(14) > 17;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        if (member != null) ...[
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
          Text('Tiện ích', style: heading),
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
          const Divider(),
        ],
        Text('Giao diện', style: heading),
        if (settings != null) ...[
          const SizedBox(height: 12),
          if (compact)
            DropdownButtonFormField<ThemeMode>(
              initialValue: settings.themeMode,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Chế độ hiển thị'),
              items: const [
                DropdownMenuItem(
                  value: ThemeMode.system,
                  child: Text('Hệ thống'),
                ),
                DropdownMenuItem(value: ThemeMode.light, child: Text('Sáng')),
                DropdownMenuItem(value: ThemeMode.dark, child: Text('Tối')),
              ],
              onChanged: (mode) {
                if (mode != null) {
                  _change(context, () => settings.setThemeMode(mode));
                }
              },
            )
          else
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Hệ thống')),
                ButtonSegment(value: ThemeMode.light, label: Text('Sáng')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Tối')),
              ],
              selected: {settings.themeMode},
              onSelectionChanged: (value) =>
                  _change(context, () => settings.setThemeMode(value.single)),
            ),
          const SizedBox(height: 16),
          const Text('Màu chủ đạo'),
          const SizedBox(height: 8),
          TiLySwatches(
            selected: settings.accent,
            onSelect: (color) =>
                _change(context, () => settings.setAccent(color)),
          ),
        ],
        SwitchListTile(
          title: const Text('Mở app vào Lịch'),
          value: settings?.openCalendar ?? false,
          onChanged: settings == null
              ? null
              : (value) =>
                    _change(context, () => settings.setOpenCalendar(value)),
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
        if (member != null) ...[
          const Divider(),
          Text('Tài khoản', style: heading),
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
              leading: const Icon(Icons.logout),
              title: const Text('Đăng xuất'),
              onTap: () => _change(context, signOut),
            ),
        ],
        const TiLyUpdateTile(),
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
