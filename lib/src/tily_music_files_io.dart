import 'dart:io';

import 'package:video_player/video_player.dart';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

const musicFilesAvailable = true;
VideoPlayerController videoAt(String path) =>
    VideoPlayerController.file(File(path));
const _maxMp3Bytes = 50 * 1024 * 1024;
final _uuid = RegExp(r'^[0-9a-f-]{36}$');

Future<String> localMusicPath(String userId, String fileId) async {
  if (!_uuid.hasMatch(userId) ||
      !_uuid.hasMatch(
        fileId.endsWith(".mp4")
            ? fileId.substring(0, fileId.length - 4)
            : fileId,
      )) {
    throw const FormatException('Tên tệp nhạc chưa hợp lệ.');
  }
  final base = await getApplicationDocumentsDirectory();
  return path.join(
    base.path,
    'tily-music',
    userId,
    fileId.endsWith('.mp4') ? fileId : '$fileId.mp3',
  );
}

Future<void> storeMp3(String userId, String id, Stream<List<int>> chunks) =>
    _storeMedia(
      userId,
      id,
      chunks,
      maxBytes: (id.endsWith('.mp4') ? 3 : 1) * _maxMp3Bytes,
    );

Future<void> storeImportedMedia(
  String userId,
  String id,
  Stream<List<int>> chunks,
) => _storeMedia(
  userId,
  id,
  chunks,
  maxBytes: id.endsWith('.mp4') ? 3 * _maxMp3Bytes : null,
);

Future<void> _storeMedia(
  String userId,
  String id,
  Stream<List<int>> chunks, {
  required int? maxBytes,
}) async {
  final video = id.endsWith('.mp4');
  final file = File(await localMusicPath(userId, id));
  await file.parent.create(recursive: true);
  final staged = File('${file.path}.part');
  var bytes = 0;
  final header = <int>[];
  final output = await staged.open(mode: FileMode.write);
  try {
    try {
      await for (final chunk in chunks.timeout(const Duration(seconds: 25))) {
        bytes += chunk.length;
        if (maxBytes != null && bytes > maxBytes) {
          throw FormatException(
            video ? 'Giới hạn MP4 150 MB.' : 'Giới hạn tải MP3 50 MB.',
          );
        }
        header.addAll(chunk.take((video ? 12 : 3) - header.length));
        await output.writeFrom(chunk);
      }
      final id3 =
          header.length == 3 &&
          header[0] == 73 &&
          header[1] == 68 &&
          header[2] == 51;
      final frame =
          header.length == 3 && header[0] == 255 && header[1] & 0xe6 == 0xe2;
      if (video
          ? header.length < 12 ||
                String.fromCharCodes(header.sublist(4, 8)) != 'ftyp'
          : !id3 && !frame) {
        throw const FormatException('Tệp tải về sai định dạng.');
      }
    } finally {
      await output.close();
    }
    await staged.rename(file.path);
  } finally {
    if (await staged.exists()) await staged.delete();
  }
}

Future<void> removeMp3(String userId, String id) async {
  final file = File(await localMusicPath(userId, id));
  if (await file.exists()) await file.delete();
}
