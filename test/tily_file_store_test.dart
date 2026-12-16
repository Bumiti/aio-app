import 'dart:io';

import 'package:bumiti_expenses/src/tily_file_store.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as paths;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'imports, renames, moves and deletes files within their account folders',
    () async {
      final temporary = await Directory.systemTemp.createTemp(
        'tily-file-store-',
      );
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => temporary.path);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        if (paths.isWithin(
          Directory.systemTemp.absolute.path,
          temporary.absolute.path,
        )) {
          await temporary.delete(recursive: true);
        }
      });

      final library = TiLyFileStore('10000000-0000-0000-0000-000000000000');
      final other = TiLyFileStore('20000000-0000-0000-0000-000000000000');
      await library.createFolder([], 'Ảnh');
      await library.createFolder(['Ảnh'], '2026');
      final content = Uint8List.fromList([1, 2, 3, 4]);
      final source = File(paths.join(temporary.path, 'Ảnh.jpg'));
      await source.writeAsBytes(content);
      final photo = XFile(source.path);
      await library.importFile(['Ảnh'], photo);
      await expectLater(
        library.importFile(['Ảnh'], photo),
        throwsFormatException,
      );
      await expectLater(
        library.move(['Ảnh'], ['Ảnh', '2026'], 'Ảnh'),
        throwsFormatException,
      );
      await expectLater(library.createFolder([], '..'), throwsFormatException);

      await library.move(['Ảnh', 'Ảnh.jpg'], ['Ảnh', '2026'], 'Hình.jpg');
      final image = (await library.entries(['Ảnh', '2026'])).single as File;
      expect(paths.basename(image.path), 'Hình.jpg');
      expect(await image.readAsBytes(), content);
      expect(await other.entries([]), isEmpty);

      await library.remove(['Ảnh']);
      expect(await library.entries([]), isEmpty);
      expect(await image.exists(), isFalse);
    },
  );
}
