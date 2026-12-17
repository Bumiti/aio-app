import 'package:material_ui/material_ui.dart';

import 'aio_entrance.dart';
import 'tily_account.dart';
import 'tily_theme.dart';

class TiLyProfile extends StatefulWidget {
  const TiLyProfile({super.key, required this.session, required this.onSaved});
  final TiLySession session;
  final ValueChanged<TiLyUser> onSaved;

  @override
  State<TiLyProfile> createState() => _TiLyProfileState();
}

class _TiLyProfileState extends State<TiLyProfile> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.session.user.name);
  late final _email = TextEditingController(text: widget.session.user.email);
  late final _bio = TextEditingController(text: widget.session.user.bio);
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final user = await widget.session.client.updateProfile(
        _name.text.trim(),
        _email.text.trim(),
        _bio.text.trim(),
      );
      if (mounted) {
        widget.onSaved(user);
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa lưu được hồ sơ. Kiểm tra lại thông tin.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Hồ sơ')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: AioEntrance(
          child: Form(
            key: _form,
            child: ListView(
              padding: AioStyle.content,
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 32,
                    child: Text(
                      widget.session.user.name.characters.first.toUpperCase(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    '@${widget.session.user.username}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Center(
                  child: Text(
                    widget.session.user.roleLabel,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _name,
                  readOnly: _saving,
                  maxLength: 60,
                  decoration: const InputDecoration(labelText: 'Tên hiển thị'),
                  textCapitalization: TextCapitalization.words,
                  validator: (value) =>
                      value!.trim().isEmpty ? 'Nhập tên hiển thị.' : null,
                ),
                TextFormField(
                  controller: _email,
                  readOnly: _saving,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Email (không bắt buộc)',
                  ),
                  keyboardType: TextInputType.emailAddress,
                  validator: (value) =>
                      value!.trim().isNotEmpty &&
                          !RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(value.trim())
                      ? 'Nhập địa chỉ email hợp lệ.'
                      : null,
                ),
                TextFormField(
                  controller: _bio,
                  readOnly: _saving,
                  maxLength: 240,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Giới thiệu'),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Lưu hồ sơ'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
