import 'package:material_ui/material_ui.dart';

import 'aio_entrance.dart';

Future<String?> editTiLyName(
  BuildContext context, {
  required String title,
  String initial = '',
  String? Function(String)? validate,
}) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(title, initial, validate),
);

Future<bool> confirmTiLyDelete(
  BuildContext context,
  String name, {
  String? detail,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Xóa “$name”?'),
        content: detail == null ? null : Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    ) ??
    false;

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.title, this.initial, this.validate);
  final String title;
  final String initial;
  final String? Function(String)? validate;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _name.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: AioEntrance(
      child: Form(
        key: _form,
        child: TextFormField(
          controller: _name,
          autofocus: true,
          maxLength: 160,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _save(),
          decoration: const InputDecoration(labelText: 'Tên', counterText: ''),
          validator: (value) {
            final name = value!.trim();
            return name.isEmpty ? 'Nhập tên.' : widget.validate?.call(name);
          },
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(onPressed: _save, child: const Text('Lưu')),
    ],
  );
}
