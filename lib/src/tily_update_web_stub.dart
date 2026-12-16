import 'tily_update_feed.dart';

Future<TiLyVersion> runningVersion() async =>
    throw UnsupportedError('All in one Update');

Future<void> downloadUpdate(
  TiLyRelease release,
  void Function(double) onProgress,
) async => throw UnsupportedError('All in one Update');

Future<bool> installUpdate(TiLyRelease release) async =>
    throw UnsupportedError('All in one Update');

Future<void> grantUpdatePermission() async =>
    throw UnsupportedError('All in one Update');

Future<void> reloadWebApp() async =>
    throw UnsupportedError('All in one Update');
