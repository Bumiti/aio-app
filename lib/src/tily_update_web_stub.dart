import 'tily_update_feed.dart';

Future<TiLyVersion> runningVersion() async =>
    throw UnsupportedError('TiLy Update');

Future<void> downloadUpdate(
  TiLyRelease release,
  void Function(double) onProgress,
) async => throw UnsupportedError('TiLy Update');

Future<bool> installUpdate(TiLyRelease release) async =>
    throw UnsupportedError('TiLy Update');

Future<void> grantUpdatePermission() async =>
    throw UnsupportedError('TiLy Update');

Future<void> reloadWebApp() async => throw UnsupportedError('TiLy Update');
