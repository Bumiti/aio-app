import 'dart:io';

import 'package:bumiti_expenses/src/tily_music_files_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'local MP3 over 50 MiB persists while downloads remain bounded',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'tily-large-mp3-',
      );
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => directory.path);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        await directory.delete(recursive: true);
      });
      const user = '10000000-0000-0000-0000-000000000000';
      const imported = '00000000-0000-0000-0000-000000000001';
      const downloaded = '00000000-0000-0000-0000-000000000002';
      const interrupted = '00000000-0000-0000-0000-000000000003';
      const video = '00000000-0000-0000-0000-000000000004.mp4';
      Stream<List<int>> payload(int megabytes, {bool mp4 = false}) async* {
        yield mp4
            ? [0, 0, 0, 12, 102, 116, 121, 112, 0, 0, 0, 0]
            : [73, 68, 51];
        final chunk = Uint8List(1024 * 1024);
        for (var i = 0; i < megabytes; i++) {
          yield chunk;
        }
      }

      await storeImportedMedia(user, imported, payload(60));
      final file = File(await localMusicPath(user, imported));
      expect(await file.length(), 60 * 1024 * 1024 + 3);
      expect(await file.openRead(0, 3).expand((chunk) => chunk).toList(), [
        73,
        68,
        51,
      ]);
      await expectLater(
        storeMp3(user, downloaded, payload(60)),
        throwsFormatException,
      );
      await expectLater(
        storeImportedMedia(user, video, payload(151, mp4: true)),
        throwsFormatException,
      );
      await expectLater(
        storeImportedMedia(
          user,
          interrupted,
          Stream<List<int>>.error(
            const FileSystemException('read interrupted'),
          ),
        ),
        throwsA(isA<FileSystemException>()),
      );
      for (final id in [downloaded, interrupted, video]) {
        final path = await localMusicPath(user, id);
        expect(await File(path).exists(), isFalse);
        expect(await File('$path.part').exists(), isFalse);
      }
      expect(await file.length(), 60 * 1024 * 1024 + 3);
      expect(await File('${file.path}.part').exists(), isFalse);
    },
  );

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
