import 'dart:io';

import 'package:file_selector/file_selector.dart' as picker;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as paths;
import 'package:share_plus/share_plus.dart';

import 'aio_phone_folders.dart';
import 'aio_ui.dart';
import 'tily_account.dart';
import 'tily_file_store.dart';
import 'tily_item_dialogs.dart';
import 'tily_theme.dart';

class TiLyFiles extends StatefulWidget {
  const TiLyFiles({super.key, required this.user, this.store});
  final TiLyFileStore? store;
  final TiLyUser user;

  @override
  State<TiLyFiles> createState() => _TiLyFilesState();
}

class _TiLyFilesState extends State<TiLyFiles> {
  late final _store = widget.store ?? TiLyFileStore(widget.user.id);
  List<String> _folder = [];
  late Future<List<FileSystemEntity>> _entries = _store.entries(_folder);
  bool _busy = false;

  void _openFolder(List<String> path) {
    if (_busy) return;
    setState(() {
      _folder = path;
      _entries = _store.entries(path);
    });
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on FormatException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('Chưa xử lý được mục này. Bạn thử lại nhé.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _entries = _store.entries(_folder);
        });
      }
    }
  }

  Future<void> _newFolder() async {
    final name = await editTiLyName(
      context,
      title: 'Thư mục mới',
      validate: TiLyFileStore.nameError,
    );
    if (mounted && name != null) {
      await _perform(() => _store.createFolder(_folder, name));
    }
  }

  Future<void> _import({bool images = false}) => _perform(() async {
    final items = await picker.openFiles(
      acceptedTypeGroups: images
          ? const [
              picker.XTypeGroup(
                label: 'Hình ảnh',
                mimeTypes: ['image/*'],
                uniformTypeIdentifiers: ['public.image'],
              ),
            ]
          : const [],
    );
    if (items.isEmpty || !mounted) return;
    var imported = 0;
    for (final item in items) {
      try {
        await _store.importFile(_folder, item);
        imported++;
      } catch (_) {
        // A duplicate or unavailable file should not cancel the rest of the selection.
      }
      if (!mounted) return;
    }
    _message(
      'Đã thêm $imported/${items.length} mục.${imported == items.length ? '' : ' Kiểm tra mục trùng tên hoặc tệp không đọc được.'}',
    );
  });

  Future<void> _rename(String name) async {
    final next = await editTiLyName(
      context,
      title: 'Đổi tên',
      initial: name,
      validate: TiLyFileStore.nameError,
    );
    if (mounted && next != null) {
      await _perform(() => _store.move([..._folder, name], _folder, next));
    }
  }

  Future<void> _move(String name) => _perform(() async {
    final source = [..._folder, name];
    final folders = (await _store.folders())
        .where(
          (folder) =>
              folder.length < source.length ||
              !List.generate(
                source.length,
                (i) => folder[i] == source[i],
              ).every((same) => same),
        )
        .toList();
    if (!mounted) return;
    final destination = await showDialog<List<String>>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Chuyển tới thư mục'),
        children: [
          for (final folder in folders)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, folder),
              child: Text(folder.isEmpty ? 'Tệp và ảnh' : folder.join(' / ')),
            ),
        ],
      ),
    );
    if (mounted && destination != null) {
      await _store.move(source, destination, name);
    }
  });

  Future<void> _delete(String name, bool directory) async {
    final confirmed = await confirmTiLyDelete(
      context,
      name,
      detail: directory
          ? 'Thao tác này xóa cả nội dung trong thư mục của All in one.'
          : null,
    );
    if (mounted && confirmed) {
      await _perform(() => _store.remove([..._folder, name]));
    }
  }

  Future<void> _share(BuildContext anchor, File file) async {
    final box = anchor.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    try {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], sharePositionOrigin: origin),
      );
    } catch (_) {
      _message('Chưa chia sẻ được tệp.');
    }
  }

  bool _isImage(String name) => const {
    '.jpg',
    '.jpeg',
    '.png',
    '.gif',
    '.webp',
    '.bmp',
    '.heic',
    '.heif',
  }.contains(paths.extension(name).toLowerCase());

  void _preview(File file, String name) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(
          title: Text(name, overflow: TextOverflow.ellipsis),
          actions: [
            Builder(
              builder: (anchor) => IconButton(
                tooltip: 'Chia sẻ',
                onPressed: () => _share(anchor, file),
                icon: const Icon(Icons.share_outlined),
              ),
            ),
          ],
        ),
        body: Center(
          child: InteractiveViewer(
            child: Image.file(
              file,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Text('Thiết bị chưa xem được định dạng ảnh này.'),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy && _folder.isEmpty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_busy && _folder.isNotEmpty) {
        _openFolder(_folder.sublist(0, _folder.length - 1));
      }
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Tệp và ảnh')),
      body: AioColumn(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          FilledButton.icon(
                            onPressed: _busy ? null : () => _import(),
                            icon: const Icon(Icons.upload_file),
                            label: const Text('Thêm tệp'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _import(images: true),
                            icon: const Icon(
                              Icons.add_photo_alternate_outlined,
                            ),
                            label: const Text('Thêm ảnh'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _newFolder,
                            icon: const Icon(Icons.create_new_folder_outlined),
                            label: const Text('Thư mục mới'),
                          ),
                          if (phoneFoldersAvailable)
                            OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) => AioPhoneFolderPage(
                                          userId: widget.user.id,
                                        ),
                                      ),
                                    ),
                              icon: const Icon(Icons.phone_android_outlined),
                              label: const Text('Thư mục điện thoại'),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (_folder.isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.arrow_upward),
                      title: Text(
                        _folder.join(' / '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: const Text('Về thư mục cha'),
                      onTap: _busy
                          ? null
                          : () => _openFolder(
                              _folder.sublist(0, _folder.length - 1),
                            ),
                    ),
                  if (_busy) const LinearProgressIndicator(),
                ],
              ),
            ),
            FutureBuilder<List<FileSystemEntity>>(
              future: _entries,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const SliverToBoxAdapter(
                    child: AioLoading(label: 'Đang mở thư mục…'),
                  );
                }
                if (snapshot.hasError) {
                  return SliverToBoxAdapter(
                    child: AioStateView(
                      'Chưa mở được thư mục',
                      onRetry: () => _openFolder(_folder),
                    ),
                  );
                }
                final items = snapshot.data ?? const [];
                if (items.isEmpty) {
                  return const SliverToBoxAdapter(
                    child: AioStateView(
                      'Thư mục trống',
                      icon: Icons.folder_open_outlined,
                      detail: 'Thêm tệp, ảnh hoặc tạo thư mục mới.',
                    ),
                  );
                }
                return SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (_, index) => _item(items[index]),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );

  Widget _item(FileSystemEntity item) {
    final name = paths.basename(item.path);
    final directory = item is Directory;
    final image = !directory && _isImage(name);
    return Builder(
      builder: (anchor) => ListTile(
        leading: image
            ? ClipRRect(
                borderRadius: AioStyle.field,
                child: Image.file(
                  item as File,
                  width: 42,
                  height: 42,
                  fit: BoxFit.cover,
                  cacheWidth: 126,
                  errorBuilder: (_, _, _) => const SizedBox(
                    width: 42,
                    child: Icon(Icons.image_outlined),
                  ),
                ),
              )
            : AioIcon(
                directory
                    ? Icons.folder_outlined
                    : Icons.insert_drive_file_outlined,
              ),
        title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: _busy
            ? null
            : () {
                if (directory) {
                  _openFolder([..._folder, name]);
                } else if (image) {
                  _preview(item as File, name);
                } else {
                  _share(anchor, item as File);
                }
              },
        trailing: PopupMenuButton<String>(
          enabled: !_busy,
          tooltip: 'Thao tác với $name',
          onSelected: (action) => switch (action) {
            'rename' => _rename(name),
            'move' => _move(name),
            'share' => _share(anchor, item as File),
            _ => _delete(name, directory),
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'rename', child: Text('Đổi tên')),
            const PopupMenuItem(value: 'move', child: Text('Chuyển thư mục')),
            if (!directory)
              const PopupMenuItem(value: 'share', child: Text('Chia sẻ')),
            const PopupMenuItem(value: 'delete', child: Text('Xóa')),
          ],
        ),
      ),
    );
  }
}
