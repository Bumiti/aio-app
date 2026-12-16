import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as paths;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

class TiLyFileStore {
  TiLyFileStore(this.userId);
  final String userId;
  late final Future<Directory> _root = _open();

  Future<Directory> _open() async {
    if (!RegExp(
      r'^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$',
    ).hasMatch(userId)) {
      throw const FormatException('Tài khoản không hợp lệ.');
    }
    final documents = await getApplicationDocumentsDirectory();
    final root = Directory(paths.join(documents.path, 'tily-files', userId));
    await root.create(recursive: true);
    return root;
  }

  static String? nameError(String name) =>
      name.isEmpty ||
          name.length > 160 ||
          name.startsWith('.') ||
          name.endsWith('.') ||
          name.trim() != name ||
          RegExp(r'[<>:"/\\|?*\x00-\x1f]').hasMatch(name) ||
          RegExp(
            r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)',
            caseSensitive: false,
          ).hasMatch(name)
      ? 'Tên tệp hoặc thư mục không hợp lệ.'
      : null;

  Future<String> _path(List<String> parts) async {
    if (parts.any((part) => nameError(part) != null)) {
      throw const FormatException('Đường dẫn không hợp lệ.');
    }
    var current = (await _root).path;
    for (final part in parts) {
      current = paths.join(current, part);
      if (await FileSystemEntity.type(current, followLinks: false) ==
          FileSystemEntityType.link) {
        throw const FormatException(
          'All in one chỉ mở tệp trong thư mục của ứng dụng.',
        );
      }
    }
    return current;
  }

  Future<List<FileSystemEntity>> entries(List<String> folder) async {
    final directory = Directory(await _path(folder));
    final items = await directory
        .list(followLinks: false)
        .where(
          (item) =>
              item is Directory ||
              (item is File && nameError(paths.basename(item.path)) == null),
        )
        .toList();
    items.sort((a, b) {
      if ((a is Directory) != (b is Directory)) return a is Directory ? -1 : 1;
      return paths
          .basename(a.path)
          .toLowerCase()
          .compareTo(paths.basename(b.path).toLowerCase());
    });
    return items;
  }

  Future<List<List<String>>> folders() async {
    final root = await _root;
    final entries = await root
        .list(followLinks: false, recursive: true)
        .where((entry) => entry is Directory)
        .toList();
    final folders = entries
        .map(
          (entry) => paths.split(paths.relative(entry.path, from: root.path)),
        )
        .toList();
    folders.sort(
      (a, b) => a.join('/').toLowerCase().compareTo(b.join('/').toLowerCase()),
    );
    return [const <String>[], ...folders];
  }

  Future<void> _ensureAvailable(String target) async {
    if (await FileSystemEntity.type(target, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw const FormatException('Thư mục này đã có mục trùng tên.');
    }
  }

  Future<void> createFolder(List<String> parent, String name) async {
    final target = await _path([...parent, name]);
    await _ensureAvailable(target);
    await Directory(target).create();
  }

  Future<void> importFile(List<String> folder, XFile input) async {
    final name = input.name.trim();
    final target = await _path([...folder, name]);
    await _ensureAvailable(target);
    final temporary = File(
      paths.join(paths.dirname(target), '.tily-${const Uuid().v4()}.part'),
    );
    try {
      final output = temporary.openWrite();
      try {
        await output.addStream(input.openRead());
      } finally {
        await output.close();
      }
      await _ensureAvailable(target);
      await temporary.rename(target);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  Future<void> move(List<String> from, List<String> parent, String name) async {
    if (from.isEmpty) {
      throw const FormatException('Không thể di chuyển thư mục gốc.');
    }
    final source = await _path(from);
    final target = await _path([...parent, name]);
    if (paths.equals(source, target)) return;
    if (paths.isWithin(source, target)) {
      throw const FormatException(
        'Không thể chuyển thư mục vào bên trong chính nó.',
      );
    }
    await _ensureAvailable(target);
    if (await FileSystemEntity.isDirectory(source)) {
      await Directory(source).rename(target);
    } else {
      await File(source).rename(target);
    }
  }

  Future<void> remove(List<String> item) async {
    if (item.isEmpty) throw const FormatException('Không thể xóa thư mục gốc.');
    final target = await _path(item);
    final root = (await _root).path;
    if (!paths.isWithin(root, target)) {
      throw const FormatException('Đường dẫn không hợp lệ.');
    }
    if (await FileSystemEntity.isDirectory(target)) {
      await Directory(target).delete(recursive: true);
    } else {
      await File(target).delete();
    }
  }
}
