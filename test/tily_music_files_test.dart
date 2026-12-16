import 'dart:io';

import 'package:bumiti_expenses/src/tily_music_files_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'MP3 storage persists accepted bytes and discards failed imports',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'tily-music-test-',
      );
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => directory.path);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        final base = Directory.systemTemp.absolute.path;
        if (directory.absolute.path.startsWith(
          '$base${Platform.pathSeparator}tily-music-test-',
        )) {
          await directory.delete(recursive: true);
        }
      });

      const user = '10000000-0000-0000-0000-000000000000';
      const first = '00000000-0000-0000-0000-000000000001';
      const second = '00000000-0000-0000-0000-000000000002';
      final file = File(await localMusicPath(user, first));
      const payload = [73, 68, 51, 3, 0, 0, 0, 0, 0, 0];
      await storeMp3(
        user,
        first,
        Stream.fromIterable([
          payload.take(2).toList(),
          payload.skip(2).toList(),
        ]),
      );
      expect(await file.readAsBytes(), payload);

      final invalid = File(await localMusicPath(user, second));
      await expectLater(
        storeMp3(user, second, Stream.value([60, 104, 116, 109, 108])),
        throwsFormatException,
      );
      expect(await invalid.exists(), isFalse);
      expect(await File('${invalid.path}.part').exists(), isFalse);

      await removeMp3(user, first);
      expect(await file.exists(), isFalse);
    },
  );
}
