import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aio_ui.dart';
import 'tily_item_dialogs.dart';
import 'tily_theme.dart';

bool get phoneFoldersAvailable =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

class AioPhoneFolders {
  static const _channel = MethodChannel('aio/phone_folders');

  static Future<String?> pick() => _channel.invokeMethod<String>('pick');

  static Future<String?> createAlbum(String tree, String name) =>
      _channel.invokeMethod<String>('create', {'tree': tree, 'name': name});

  static Future<void> exportMp3(
    String tree,
    String source,
    String name, {
    String? folder,
  }) async {
    await _channel.invokeMethod<String>('export', {
      'tree': tree,
      'source': source,
      'name': name,
      'id': folder,
    });
  }
}

class _PhoneEntry {
  _PhoneEntry(Map<Object?, Object?> row)
    : id = row['id'] as String,
      name = row['name'] as String,
      mime = row['mime'] as String,
      directory = row['directory'] as bool;

  final String id;
  final String name;
  final String mime;
  final bool directory;
}

class AioPhoneFolderPage extends StatefulWidget {
  const AioPhoneFolderPage({super.key, required this.userId});
  final String userId;

  @override
  State<AioPhoneFolderPage> createState() => _AioPhoneFolderPageState();
}

class _AioPhoneFolderPageState extends State<AioPhoneFolderPage> {
  final _prefs = SharedPreferencesAsync();
  late final _key = 'aio.phoneFolder.${widget.userId}';
  final _path = <_PhoneEntry>[];
  String? _tree;
  bool _working = false;
  List<_PhoneEntry> _entries = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _work(() async {
      _tree = await _prefs.getString(_key);
      await _refresh();
    });
  }

  Future<void> _work(Future<void> Function() task) async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await task();
    } on PlatformException catch (error) {
      _error = error.message ?? 'Không đọc được thư mục đã chọn.';
    } catch (_) {
      _error = 'Không đọc được thư mục đã chọn.';
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _refresh() async {
    if (_tree == null) return;
    final result = await AioPhoneFolders._channel
        .invokeListMethod<Map<Object?, Object?>>('list', {
          'tree': _tree,
          'id': _path.lastOrNull?.id,
        });
    _entries = (result ?? []).map(_PhoneEntry.new).toList()
      ..sort(
        (a, b) => a.directory == b.directory
            ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
            : (a.directory ? -1 : 1),
      );
  }

  Future<void> _pick() => _work(() async {
    final chosen = await AioPhoneFolders.pick();
    if (chosen == null) return;
    await _prefs.setString(_key, chosen);
    _tree = chosen;
    _path.clear();
    _entries = [];
    await _refresh();
  });

  Future<void> _open(_PhoneEntry entry) => _work(() async {
    if (!entry.directory) {
      await AioPhoneFolders._channel.invokeMethod<void>('open', {
        'tree': _tree,
        'id': entry.id,
        'mime': entry.mime,
      });
      return;
    }
    _path.add(entry);
    _entries = [];
    await _refresh();
  });

  Future<void> _edit([_PhoneEntry? entry]) async {
    final name = await editTiLyName(
      context,
      title: entry == null ? 'Thư mục mới' : 'Đổi tên',
      initial: entry?.name ?? '',
      validate: (name) =>
          name.length > 160 ||
              name == '.' ||
              name == '..' ||
              name.contains('/') ||
              name.contains(String.fromCharCode(0))
          ? 'Tên tệp hoặc thư mục không hợp lệ.'
          : null,
    );
    if (!mounted || name == null) return;
    await _work(() async {
      await AioPhoneFolders._channel.invokeMethod<String>(
        entry == null ? 'create' : 'rename',
        {'tree': _tree, 'id': entry?.id ?? _path.lastOrNull?.id, 'name': name},
      );
      await _refresh();
    });
  }

  Future<void> _delete(_PhoneEntry entry) async {
    if (!await confirmTiLyDelete(
      context,
      entry.name,
      detail: 'Mục này sẽ bị xóa khỏi thư mục điện thoại.',
    )) {
      return;
    }
    if (!mounted) return;
    await _work(() async {
      await AioPhoneFolders._channel.invokeMethod<void>('delete', {
        'tree': _tree,
        'id': entry.id,
      });
      await _refresh();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Thư mục điện thoại')),
    body: AioColumn(
      child: ListView(
        padding: AioStyle.content,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _working ? null : _pick,
                icon: const Icon(Icons.folder_open_outlined),
                label: Text(
                  _tree == null ? 'Chọn thư mục' : 'Chọn thư mục khác',
                ),
              ),
              if (_tree != null)
                OutlinedButton.icon(
                  onPressed: _working ? null : _edit,
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: const Text('Tạo thư mục'),
                ),
            ],
          ),
          if (_working) const LinearProgressIndicator(),
          if (_error != null) ListTile(title: Text(_error!)),
          if (_path.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.arrow_upward),
              title: Text(_path.map((entry) => entry.name).join(' / ')),
              onTap: _working
                  ? null
                  : () => _work(() async {
                      _path.removeLast();
                      _entries = [];
                      await _refresh();
                    }),
            ),
          if (_tree != null && _entries.isEmpty && !_working && _error == null)
            const AioStateView(
              'Thư mục trống',
              icon: Icons.folder_open_outlined,
            ),
          if (_tree == null && !_working && _error == null)
            const AioStateView(
              'Chưa chọn thư mục',
              icon: Icons.folder_open_outlined,
              detail: 'Chọn thư mục trên điện thoại để xem và sắp xếp tệp.',
            ),
          for (final entry in _entries)
            ListTile(
              leading: AioIcon(
                entry.directory
                    ? Icons.folder_outlined
                    : Icons.insert_drive_file_outlined,
              ),
              title: Text(entry.name),
              onTap: _working ? null : () => _open(entry),
              trailing: PopupMenuButton<String>(
                enabled: !_working,
                onSelected: (action) =>
                    action == 'rename' ? _edit(entry) : _delete(entry),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Đổi tên')),
                  PopupMenuItem(value: 'delete', child: Text('Xóa')),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
