import 'package:material_ui/material_ui.dart';

import 'app_preferences.dart';
import 'cloud_expense_store.dart';

class ExpenseSettings extends StatelessWidget {
  const ExpenseSettings({
    super.key,
    required this.preferences,
    required this.onRemoveSamples,
    this.onWebSignOut,
  });

  final AppPreferences? preferences;
  final VoidCallback? onRemoveSamples;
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
    final connecting = settings?.connection;
    final cloud = connecting != null || onWebSignOut != null;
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
        Text('Dữ liệu', style: Theme.of(context).textTheme.titleLarge),
        ListTile(
          leading: Icon(
            !cloud ? Icons.phone_android_rounded : Icons.cloud_done_outlined,
          ),
          title: Text(cloud ? 'Sổ gia đình' : 'Lưu trên thiết bị'),
          subtitle: Text(
            cloud ? 'Đồng bộ qua máy chủ' : 'Chỉ xem được trên máy này',
          ),
        ),
        if (settings?.allowCloud == true)
          ListTile(
            leading: const Icon(Icons.link_rounded),
            title: Text(
              connecting == null ? 'Kết nối sổ gia đình' : 'Đổi kết nối',
            ),
            onTap: () => showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => _ConnectionDialog(preferences: settings!),
            ),
          ),
        if (connecting != null)
          ListTile(
            leading: const Icon(Icons.link_off_rounded),
            title: const Text('Quay về sổ trên thiết bị'),
            subtitle: const Text('Các khoản trên máy chủ vẫn được giữ'),
            onTap: () => _change(context, settings!.disconnect),
          ),
        if (onWebSignOut != null)
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Đăng xuất'),
            onTap: () => _change(context, onWebSignOut!),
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

class _ConnectionDialog extends StatefulWidget {
  const _ConnectionDialog({required this.preferences});
  final AppPreferences preferences;

  @override
  State<_ConnectionDialog> createState() => _ConnectionDialogState();
}

class _ConnectionDialogState extends State<_ConnectionDialog> {
  late final _url = TextEditingController(
    text: widget.preferences.connection?.url,
  );
  final _key = TextEditingController();
  bool _waiting = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _waiting = true;
      _error = null;
    });
    try {
      await widget.preferences.connect(
        CloudConnection.parse(_url.text, _key.text),
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _waiting = false;
        _error = error is FormatException
            ? error.message
            : 'Chưa kết nối được. Kiểm tra địa chỉ và mạng rồi thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_waiting,
    child: AlertDialog(
      title: const Text('Kết nối sổ gia đình'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Dùng cùng địa chỉ và mã gia đình trên các điện thoại. Sổ đang lưu trên máy vẫn được giữ riêng.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _url,
              enabled: !_waiting,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Địa chỉ máy chủ'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _key,
              enabled: !_waiting,
              obscureText: true,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Mã gia đình'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _waiting ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _waiting ? null : _connect,
          child: Text(_waiting ? 'Đang kết nối…' : 'Kết nối'),
        ),
      ],
    ),
  );
}
