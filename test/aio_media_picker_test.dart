import 'package:bumiti_expenses/src/aio_media_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('aio/media_picker');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const selection = {'handle': 7, 'name': 'Thử.MP3', 'video': false};
  final calls = <String>[];
  void mockPicker(Object? Function(MethodCall) reply) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method != 'pick') expect(call.arguments, 7);
      return reply(call);
    });
  }

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls.clear();
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('cancelling the picker does not start an import', () async {
    mockPicker((_) => null);
    await withPickedMedia((_, _, _) async => fail('unexpected import'));
    expect(calls, ['pick']);
  });

  test(
    'Android reads on demand without a length and closes after EOF',
    () async {
      final chunks = [
        Uint8List.fromList([73, 68]),
        Uint8List.fromList([51]),
      ];
      mockPicker(
        (call) => switch (call.method) {
          'pick' => selection,
          'read' when chunks.isNotEmpty => chunks.removeAt(0),
          _ => null,
        },
      );
      await withPickedMedia((name, video, bytes) async {
        expect(name, 'Thử.MP3');
        expect(video, isFalse);
        expect(calls, ['pick']);
        expect(await bytes.toList(), [
          [73, 68],
          [51],
        ]);
      });
      expect(calls, ['pick', 'read', 'read', 'read', 'close']);
    },
  );

  test('failed save closes the document without reading the rest', () async {
    mockPicker(
      (call) => switch (call.method) {
        'pick' => selection,
        'read' => Uint8List(4),
        _ => null,
      },
    );
    await expectLater(
      withPickedMedia((_, _, bytes) async {
        await bytes.first;
        throw const FormatException('invalid');
      }),
      throwsFormatException,
    );
    expect(calls, ['pick', 'read', 'close']);
  });

  test('a provider error cannot be mistaken for end of file', () async {
    mockPicker(
      (call) => switch (call.method) {
        'pick' => selection,
        'read' => throw PlatformException(code: 'read'),
        _ => null,
      },
    );
    await expectLater(
      withPickedMedia((_, _, bytes) => bytes.drain<void>()),
      throwsA(isA<PlatformException>()),
    );
    expect(calls, ['pick', 'read', 'close']);
  });
}
