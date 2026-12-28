import 'package:file_selector/file_selector.dart' as picker;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('aio/media_picker');

Stream<List<int>> _read(int handle) async* {
  while (true) {
    final chunk = await _channel.invokeMethod<Uint8List>('read', handle);
    if (chunk == null) return;
    yield chunk;
  }
}

/// Keep the Android document open only for the duration of the import.
Future<void> withPickedMedia(
  Future<void> Function(String name, bool video, Stream<List<int>> bytes) save,
) async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    final selection = await _channel.invokeMapMethod<String, Object?>('pick');
    if (selection == null) return;
    final handle = selection['handle'] as int;
    try {
      await save(
        selection['name'] as String,
        selection['video'] as bool,
        _read(handle),
      );
    } finally {
      await _channel.invokeMethod<void>('close', handle);
    }
    return;
  }

  final file = await picker.openFile(
    acceptedTypeGroups: const [
      picker.XTypeGroup(
        label: 'MP3 / MP4',
        extensions: ['mp3', 'mp4'],
        uniformTypeIdentifiers: ['public.mp3', 'public.mpeg-4'],
      ),
    ],
  );
  if (file == null) return;
  await save(
    file.name,
    file.name.toLowerCase().endsWith('.mp4'),
    file.openRead(),
  );
}
