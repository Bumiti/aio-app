import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

export 'tily_music_files_stub.dart' hide storeMp3;

// Browser downloads belong to the device, not to the app's local album.
Future<void> storeMp3(
  String userId,
  String name,
  Stream<List<int>> chunks,
) async {
  final video = name.endsWith('.mp4');
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in chunks.timeout(const Duration(seconds: 25))) {
    if (bytes.length + chunk.length > (video ? 150 : 50) * 1024 * 1024) {
      throw const FormatException('Giới hạn MP3 50 MB và MP4 150 MB.');
    }
    bytes.add(chunk);
  }
  final data = bytes.takeBytes();
  if (video
      ? data.length < 12 || String.fromCharCodes(data.sublist(4, 8)) != 'ftyp'
      : data.length < 3 ||
            !(data[0] == 73 && data[1] == 68 && data[2] == 51 ||
                data[0] == 255 && data[1] & 0xe6 == 0xe2)) {
    throw const FormatException('Tệp tải về sai định dạng.');
  }
  final file = web.Blob(
    [data.toJS].toJS,
    web.BlobPropertyBag(type: video ? 'video/mp4' : 'audio/mpeg'),
  );
  final url = web.URL.createObjectURL(file);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = video ? name : '$name.mp3';
  web.document.body!.appendChild(link);
  link.click();
  link.remove();
  Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
}
