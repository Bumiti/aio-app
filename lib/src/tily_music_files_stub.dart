import 'package:video_player/video_player.dart';

VideoPlayerController videoAt(String path) =>
    throw UnsupportedError('Chỉ hỗ trợ phát tệp cục bộ trên điện thoại.');
const musicFilesAvailable = false;

Future<String> localMusicPath(String userId, String fileId) async =>
    throw UnsupportedError('Cần ứng dụng All in one trên điện thoại.');

Future<void> storeMp3(
  String userId,
  String id,
  Stream<List<int>> chunks,
) async => throw UnsupportedError('Cần ứng dụng All in one trên điện thoại.');

Future<void> removeMp3(String userId, String id) async {}

Future<void> storeImportedMedia(
  String userId,
  String id,
  Stream<List<int>> chunks,
) async => throw UnsupportedError('Cần ứng dụng All in one trên điện thoại.');
