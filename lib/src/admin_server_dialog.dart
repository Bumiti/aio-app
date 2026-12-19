import 'package:material_ui/material_ui.dart';

import 'aio_entrance.dart';
import 'app_preferences.dart';
import 'cloud_expense_store.dart';
import 'tily_account.dart';

class AdminServerDialog extends StatefulWidget {
  const AdminServerDialog({
    super.key,
    required this.preferences,
    required this.session,
  });

  final AppPreferences preferences;
  final TiLySession session;

  @override
  State<AdminServerDialog> createState() => AdminServerDialogState();
}

class AdminServerDialogState extends State<AdminServerDialog> {
  final _form = GlobalKey<FormState>();
  late final _address = TextEditingController(text: widget.preferences.server);

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  String? error;
  bool saving = false;
  Future<void> _save() async {
    if (saving || !_form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.preferences.setAdminServer(widget.session, _address.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e is TiLyAccountError && e.status == 403
              ? 'Chỉ quản trị viên được đổi máy chủ.'
              : 'Chưa xác minh được máy chủ hoặc quyền quản trị. Hãy kiểm tra lại.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      insetPadding: const EdgeInsets.all(12),
      constraints: const BoxConstraints(maxWidth: 440),
      scrollable: true,
      title: const Text('Cài đặt máy chủ'),
      content: AioEntrance(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Áp dụng từ lần đăng nhập sau trên thiết bị này. Chỉ dùng máy chủ bạn tin cậy.",
              ),
              const SizedBox(height: 12),
              TextFormField(
                enabled: !saving,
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
              TextButton(
                onPressed: saving
                    ? null
                    : () => _address.text = AppPreferences.defaultServer,
                child: const Text('Dùng mặc định'),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: saving ? null : _save,
          child: Text(saving ? 'Đang kiểm tra…' : 'Áp dụng'),
        ),
      ],
    ),
  );
}
