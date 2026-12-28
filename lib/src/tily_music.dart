import 'dart:async';

import 'package:video_player/video_player.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import 'aio_media_picker.dart';
import 'aio_phone_folders.dart';
import 'aio_ui.dart';
import 'tily_account.dart';
import 'tily_item_dialogs.dart';
import 'tily_music_files.dart';
import 'tily_music_library.dart';
import 'tily_theme.dart';

class TiLyMusic extends StatefulWidget {
  const TiLyMusic({super.key, required this.session});
  final TiLySession session;

  @override
  State<TiLyMusic> createState() => _TiLyMusicState();
}

class _TiLyMusicState extends State<TiLyMusic> {
  final _preferences = SharedPreferencesAsync();
  AudioPlayer? _player;
  StreamSubscription<ProcessingState>? _playback;
  late final _key = 'tily.music.${widget.session.user.id}';
  MusicLibrary _library = const MusicLibrary();
  List<MusicTrack> get _tracks => _library.tracks;
  String? _album;
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;
  String? _playing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _playback?.cancel();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final raw = await _preferences.getString(_key);
      final library = MusicLibrary.fromJson(
        raw == null ? null : jsonDecode(raw),
      );
      if (mounted) setState(() => _library = library);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _write(
    List<MusicTrack> tracks, {
    List<MusicAlbum>? albums,
  }) async {
    final library = MusicLibrary(
      tracks: tracks,
      albums: albums ?? _library.albums,
    );
    await _preferences.setString(_key, jsonEncode(library.toJson()));
    if (mounted) {
      setState(() {
        _library = library;
        if (!library.albums.any((album) => album.id == _album)) _album = null;
      });
    }
  }

  List<MusicTrack> _replace(MusicTrack updated) => [
    for (final track in _tracks) track.id == updated.id ? updated : track,
  ];

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _perform(
    Future<void> Function() action, {
    Uri? source,
    bool video = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on MediaRefusal catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text('Chưa tải được ${video ? "MP4" : "MP3"}'),
          content: Text(error.message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
            if (musicFilesAvailable)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'import'),
                child: const Text('Nhập tệp có sẵn'),
              ),
            if (source != null)
              FilledButton(
                onPressed: () => Navigator.pop(ctx, 'open'),
                child: const Text('Mở YouTube'),
              ),
          ],
        ),
      );
      if (!mounted) return;
      if (choice == 'open' && source != null) {
        try {
          if (!await launchUrl(source, mode: LaunchMode.externalApplication)) {
            _message('Chưa mở được YouTube.');
          }
        } catch (_) {
          _message('Chưa mở được YouTube.');
        }
      } else if (choice == 'import') {
        await _import();
      }
    } on TimeoutException {
      _message('Tải nhạc quá lâu. Kiểm tra kết nối và thử lại.');
    } on http.ClientException {
      _message(
        'Không thể tải từ nguồn này. Kiểm tra mạng hoặc quyền tải của trình duyệt.',
      );
    } on FormatException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('Chưa xử lý được tệp nhạc. Bạn thử lại nhé.');
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  Future<void> _download(Uri url, String id) async {
    final client = http.Client();
    try {
      final request = http.Request('GET', url)..maxRedirects = 3;
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 25));
      if (response.statusCode != 200) {
        throw const FormatException(
          'Cần đường dẫn HTTPS trực tiếp trả về tệp MP3.',
        );
      }
      await storeMp3(widget.session.user.id, id, response.stream);
    } finally {
      client.close();
    }
  }

  Future<void> _saveMedia(
    MusicTrack track,
    Future<void> Function(String) save, {
    bool video = false,
  }) async {
    final id = const Uuid().v4() + (video ? '.mp4' : '');
    await save(id);
    try {
      await _write([
        track.edited(file: id),
        ..._tracks.where((old) => old.id != track.id),
      ]);
    } catch (_) {
      await removeMp3(widget.session.user.id, id);
      rethrow;
    }
    if (track.file != null) {
      try {
        await removeMp3(widget.session.user.id, track.file!);
      } catch (_) {
        _message('Đã lưu bản mới. Tệp cũ chưa dọn được.');
      }
    }
  }

  Future<void> _addLink() async {
    final choice = await showDialog<(Uri, bool)>(
      context: context,
      builder: (_) => const _LinkDialog(),
    );
    if (!mounted || choice == null) return;
    final (url, video) = choice;
    final format = video ? "mp4" : "mp3";
    final videoId = youTubeVideoId(url);
    final source = videoId == null
        ? null
        : Uri.https('www.youtube.com', '/watch', {'v': videoId});
    await _perform(
      () async {
        if (!musicFilesAvailable) {
          if (videoId == null) {
            await _download(url, _fileName(directMusicTitle(url), 'Bài hát'));
          } else {
            final info = await _youTubeInfo(
              MusicTrack(videoId, 'YouTube', url, null),
            );
            await widget.session.client.downloadMedia(
              format,
              videoId,
              (stream) => storeMp3(
                widget.session.user.id,
                _fileName(info?.title ?? videoId, 'Bài hát') +
                    (video ? '.mp4' : ''),
                stream,
              ),
            );
          }
          _message('Đã gửi tệp tới trình duyệt. Kiểm tra mục Tải về.');
          return;
        }
        final existing = _tracks
            .where(
              (item) => videoId != null
                  ? item.videoId == videoId && item.video == video
                  : item.link == url,
            )
            .firstOrNull;
        if (existing?.file != null) {
          _message('Tệp đã có trong thư viện.');
          return;
        }

        final id = const Uuid().v4();
        if (videoId != null) {
          final draft =
              existing ??
              MusicTrack(
                id,
                'Video YouTube',
                source,
                null,
                thumbnail: Uri.https(
                  'i.ytimg.com',
                  '/vi/$videoId/hqdefault.jpg',
                ),
              );
          await _saveYouTube(draft, video: video);
        } else {
          final track =
              existing ??
              MusicTrack(
                id,
                directMusicTitle(url),
                url,
                null,
                albumIds: {?_album},
              );
          await _saveMedia(track, (file) => _download(url, file));
        }
        _message('Đã lưu tệp vào máy.');
      },
      source: source,
      video: video,
    );
  }

  Future<void> _saveYouTube(MusicTrack draft, {bool video = false}) async {
    final track = (await _youTubeInfo(draft) ?? draft).edited(
      albumIds: {...draft.albumIds, ?_album},
    );
    await _saveMedia(
      track,
      (id) => widget.session.client.downloadMedia(
        video ? 'mp4' : 'mp3',
        track.videoId!,
        (stream) => storeMp3(widget.session.user.id, id, stream),
      ),
      video: video,
    );
  }

  Future<MusicTrack?> _youTubeInfo(MusicTrack track) async {
    final id = track.videoId!;
    Map<String, dynamic>? data;
    try {
      data = await widget.session.client
          .youtubePreview(id)
          .timeout(const Duration(seconds: 12));
    } on TiLyAccountError catch (error) {
      if (error.status == 401) rethrow;
    } catch (_) {
      // On mobile, try YouTube directly when the TiLy endpoint is unavailable.
    }
    if (data == null && musicFilesAvailable) {
      data = await _directYouTubeInfo(id);
    }
    final title = data?['title'] as String?;
    if (title == null || title.trim().isEmpty) return null;
    return track.edited(
      title: title,
      channel: data?['channel'] as String? ?? '',
      thumbnail: musicLink(data?['thumbnail'] as String? ?? ''),
    );
  }

  Future<Map<String, dynamic>?> _directYouTubeInfo(String id) async {
    final client = http.Client();
    try {
      final url = Uri.https('www.youtube.com', '/oembed', {
        'format': 'json',
        'url': Uri.https('www.youtube.com', '/watch', {'v': id}).toString(),
      });
      final response = await client
          .get(url)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final preview =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return {'title': preview['title'], 'channel': preview['author_name']};
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  Future<void> _rename(MusicTrack track) async {
    final title = await editTiLyName(
      context,
      title: 'Đổi tên bài',
      initial: track.title,
    );
    if (mounted && title != null) {
      await _perform(() => _write(_replace(track.edited(title: title))));
    }
  }

  Future<void> _refreshTrack(MusicTrack track) => _perform(() async {
    final updated = await _youTubeInfo(track);
    if (updated == null) {
      _message('Chưa lấy được thông tin YouTube cho bài này.');
    } else if (mounted) {
      await _write(_replace(updated));
    }
  });

  Future<void> _editAlbum([MusicAlbum? current]) async {
    final name = await editTiLyName(
      context,
      title: current == null ? 'Tạo album' : 'Đổi tên album',
      initial: current?.name ?? '',
      validate: (name) =>
          _library.albums.any(
            (album) =>
                album.id != current?.id &&
                album.name.toLowerCase() == name.toLowerCase(),
          )
          ? 'Tên album đã có.'
          : null,
    );
    if (!mounted || name == null) return;
    final album = MusicAlbum(current?.id ?? const Uuid().v4(), name);
    await _perform(
      () => _write(
        _tracks,
        albums: [
          ..._library.albums.where((item) => item.id != album.id),
          album,
        ],
      ),
    );
    if (mounted && _library.albums.any((item) => item.id == album.id)) {
      setState(() => _album = album.id);
    }
  }

  Future<void> _assignAlbum(MusicTrack track) async {
    if (_library.albums.isEmpty) await _editAlbum();
    if (!mounted || _library.albums.isEmpty) return;
    final selected = track.albumIds.toSet();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Xếp vào album'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final album in _library.albums)
                CheckboxListTile(
                  title: Text(album.name),
                  value: selected.contains(album.id),
                  contentPadding: EdgeInsets.zero,
                  onChanged: (checked) => update(() {
                    if (checked == true) {
                      selected.add(album.id);
                    } else {
                      selected.remove(album.id);
                    }
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (mounted && confirmed == true) {
      await _perform(() => _write(_replace(track.edited(albumIds: selected))));
    }
  }

  Future<void> _deleteAlbum(MusicAlbum album) async {
    final confirmed = await confirmTiLyDelete(
      context,
      album.name,
      detail: 'Các bài vẫn nằm trong thư viện.',
    );
    if (!mounted || !confirmed) return;
    await _perform(
      () => _write([
        for (final track in _tracks)
          track.edited(albumIds: {...track.albumIds}..remove(album.id)),
      ], albums: _library.albums.where((item) => item.id != album.id).toList()),
    );
  }

  Future<void> _import([MusicTrack? existing]) async {
    await _perform(() async {
      try {
        await withPickedMedia((name, video, bytes) async {
          if (!mounted) return;
          final track =
              existing ??
              MusicTrack(
                const Uuid().v4(),
                _fileName(name, video ? 'Video MP4' : 'Bài hát MP3'),
                null,
                null,
                albumIds: {?_album},
              );
          await _saveMedia(
            track,
            (id) => storeImportedMedia(widget.session.user.id, id, bytes),
            video: video,
          );
          _message('Đã lưu tệp vào thư viện.');
        });
      } on PlatformException catch (error) {
        _message(
          error.code == 'open' || error.code == 'read' || error.code == 'picker'
              ? error.message ?? 'Không đọc được tệp.'
              : 'Không thể nhập tệp. Kiểm tra dung lượng trống rồi thử lại.',
        );
      } on TimeoutException {
        _message('Đọc tệp quá lâu. Hãy lưu tệp vào máy rồi chọn lại.');
      }
    });
  }

  String _fileName(String value, String fallback) {
    final clean = value
        .replaceFirst(RegExp(r'\.(mp3|mp4)$', caseSensitive: false), '')
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .trim();
    return clean.isEmpty
        ? fallback
        : String.fromCharCodes(clean.runes.take(110));
  }

  Future<void> _saveToPhone(MusicTrack track) => _perform(() async {
    final tree = await AioPhoneFolders.pick();
    if (tree == null) return;
    await AioPhoneFolders.exportMp3(
      tree,
      await localMusicPath(widget.session.user.id, track.file!),
      '${_fileName(track.title, 'Bài hát')}.${track.extension}',
    );
    _message('Đã lưu tệp vào thư mục điện thoại.');
  });

  Future<void> _exportAlbum(MusicAlbum album) => _perform(() async {
    final songs = _tracks.where(
      (track) => track.file != null && track.albumIds.contains(album.id),
    );
    if (songs.isEmpty) {
      _message('Album chưa có tệp.');
      return;
    }
    final tree = await AioPhoneFolders.pick();
    if (tree == null) return;
    final folder = await AioPhoneFolders.createAlbum(
      tree,
      _fileName(album.name, 'Album'),
    );
    if (folder == null) {
      throw const FormatException('Chưa tạo được thư mục album.');
    }
    var written = 0;
    for (final track in songs) {
      try {
        await AioPhoneFolders.exportMp3(
          tree,
          await localMusicPath(widget.session.user.id, track.file!),
          '${_fileName(track.title, 'Bài hát')}.${track.extension}',
          folder: folder,
        );
        written++;
      } catch (_) {
        // Keep successful exports if another track could not be read.
      }
    }
    _message('Đã lưu $written/${songs.length} tệp vào thư mục album.');
  });

  Future<void> _open(MusicTrack track) async {
    final url = track.link!;
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      _message('Chưa mở được liên kết.');
    }
  }

  Future<void> _play(MusicTrack track) async {
    if (track.video) {
      await _player?.pause();
      final path = await localMusicPath(widget.session.user.id, track.file!);
      if (mounted) {
        setState(() => _playing = null);
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _Movie(path, track.title)),
        );
      }
      return;
    }
    await _perform(() async {
      final player = _player ??= AudioPlayer();
      _playback ??= player.processingStateStream.listen((state) {
        if (mounted && state == ProcessingState.completed) {
          setState(() => _playing = null);
        }
      });
      if (_playing == track.id) {
        await player.stop();
        if (mounted) setState(() => _playing = null);
        return;
      }
      await player.setFilePath(
        await localMusicPath(widget.session.user.id, track.file!),
      );
      if (!mounted) return;
      setState(() => _playing = track.id);
      unawaited(
        player.play().catchError((Object _) {
          if (mounted) {
            setState(() => _playing = null);
            _message('Chưa phát được tệp MP3.');
          }
        }),
      );
    });
  }

  Future<void> _export(BuildContext anchor, MusicTrack track) async {
    final box = anchor.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    await _perform(() async {
      final file = await localMusicPath(widget.session.user.id, track.file!);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(file, mimeType: track.video ? 'video/mp4' : 'audio/mpeg'),
          ],
          fileNameOverrides: [
            '${_fileName(track.title, "Bài hát")}.${track.extension}',
          ],
          sharePositionOrigin: origin,
        ),
      );
    });
  }

  Future<void> _delete(MusicTrack track) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Xóa “${track.title}”?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _perform(() async {
      if (_playing == track.id) {
        await _player?.stop();
        if (mounted) setState(() => _playing = null);
      }
      await _write(_tracks.where((item) => item.id != track.id).toList());
      if (track.file != null) {
        await removeMp3(widget.session.user.id, track.file!);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = _tracks.where(
      (track) => _album == null || track.albumIds.contains(_album),
    );
    final current = _library.albums
        .where((item) => item.id == _album)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Nhạc và video')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: _loading
              ? const AioLoading(label: 'Đang tải thư viện…')
              : _failed
              ? Center(
                  child: SingleChildScrollView(
                    child: AioStateView(
                      'Chưa tải được thư viện',
                      onRetry: _load,
                    ),
                  ),
                )
              : ListView(
                  padding: AioStyle.content,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy ? null : _addLink,
                          icon: const Icon(Icons.link),
                          label: const Text('Tải MP3 / MP4'),
                        ),
                        if (musicFilesAvailable)
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _import,
                            icon: const Icon(Icons.file_open_outlined),
                            label: const Text('Nhập tệp'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Album',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Tạo album',
                          onPressed: _busy ? null : _editAlbum,
                          icon: const Icon(Icons.create_new_folder_outlined),
                        ),
                        if (current != null)
                          PopupMenuButton<String>(
                            enabled: !_busy,
                            tooltip: 'Quản lý album',
                            onSelected: (action) => switch (action) {
                              'rename' => _editAlbum(current),
                              'export' => _exportAlbum(current),
                              _ => _deleteAlbum(current),
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'rename',
                                child: Text('Đổi tên album'),
                              ),
                              if (phoneFoldersAvailable)
                                const PopupMenuItem(
                                  value: 'export',
                                  child: Text('Lưu album vào máy'),
                                ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Xóa album'),
                              ),
                            ],
                          ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        ChoiceChip(
                          label: const Text('Tất cả bài'),
                          selected: current == null,
                          onSelected: _busy
                              ? null
                              : (_) => setState(() => _album = null),
                        ),
                        for (final album in _library.albums)
                          ChoiceChip(
                            avatar: const Icon(Icons.folder_outlined, size: 18),
                            label: Text(
                              album.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: album.id == _album,
                            onSelected: _busy
                                ? null
                                : (_) => setState(() => _album = album.id),
                          ),
                      ],
                    ),
                    if (_busy) const LinearProgressIndicator(),
                    const SizedBox(height: 12),
                    if (visible.isEmpty)
                      Card(
                        child: AioStateView(
                          current == null
                              ? 'Thư viện chưa có nhạc'
                              : 'Album chưa có bài',
                          icon: Icons.library_music_outlined,
                          detail: current == null
                              ? (musicFilesAvailable
                                    ? 'Dán link YouTube hoặc nhập tệp MP3, MP4.'
                                    : 'Tệp được lưu trong mục Tải về của trình duyệt.')
                              : null,
                        ),
                      ),
                    for (final track in visible) _trackTile(track),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _trackTile(MusicTrack track) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      leading: track.thumbnail == null
          ? AioIcon(track.file == null ? Icons.link : Icons.audiotrack)
          : ClipRRect(
              borderRadius: AioStyle.field,
              child: Image.network(
                track.thumbnail.toString(),
                width: 48,
                height: 42,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox(
                  width: 48,
                  child: Icon(Icons.ondemand_video),
                ),
              ),
            ),
      title: Text(
        track.video ? 'MP4 · ${track.title}' : track.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        track.channel.isNotEmpty
            ? track.channel
            : track.file != null
            ? '${track.extension.toUpperCase()} trên thiết bị'
            : track.videoId != null
            ? 'YouTube'
            : 'Liên kết MP3',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: _busy
          ? null
          : () => track.file == null ? _open(track) : _play(track),
      selected: _playing == track.id,
      trailing: Builder(
        builder: (anchor) => PopupMenuButton<String>(
          enabled: !_busy,
          onSelected: (action) => switch (action) {
            'rename' => _rename(track),
            'album' => _assignAlbum(track),
            'metadata' => _refreshTrack(track),
            'download' => _perform(() async {
              await _saveYouTube(track);
              _message('Đã lưu tệp vào máy.');
            }, source: track.link),
            'open' => _open(track),
            'import' => _import(track),
            'export' => _export(anchor, track),
            'save-to-phone' => _saveToPhone(track),
            _ => _delete(track),
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'rename', child: Text('Đổi tên bài')),
            const PopupMenuItem(value: 'album', child: Text('Xếp vào album')),
            if (musicFilesAvailable &&
                track.videoId != null &&
                track.file == null)
              const PopupMenuItem(
                value: 'download',
                child: Text('Tải tệp MP3'),
              ),
            if (track.videoId != null && track.channel.isEmpty)
              const PopupMenuItem(
                value: 'metadata',
                child: Text('Lấy thông tin YouTube'),
              ),
            if (track.link != null && track.file != null)
              const PopupMenuItem(value: 'open', child: Text('Mở liên kết')),
            if (musicFilesAvailable && track.file == null)
              const PopupMenuItem(
                value: 'import',
                child: Text('Gắn tệp MP3 / MP4'),
              ),
            if (track.file != null)
              const PopupMenuItem(value: 'export', child: Text('Chia sẻ tệp')),
            if (track.file != null && phoneFoldersAvailable)
              const PopupMenuItem(
                value: 'save-to-phone',
                child: Text('Lưu vào thư mục điện thoại'),
              ),
            const PopupMenuItem(value: 'delete', child: Text('Xóa')),
          ],
        ),
      ),
    ),
  );
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog();
  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  bool _video = false;
  final _url = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, (musicLink(_url.text)!, _video));
    }
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted || data?.text == null) return;
      _url.text = data!.text!.trim();
      _submit();
    } catch (_) {
      // The keyboard's paste action is also available.
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Tải từ liên kết'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final video in [false, true])
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(video ? 'MP4 · 720p' : 'MP3 · 320 kbps'),
                  selected: video == _video,
                  onSelected: (_) => setState(() => _video = video),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _url,
            autofocus: true,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Link YouTube hoặc MP3',
              hintText: 'https://...',
              helperText: 'Dùng nguồn được phép tải. MP3 tối đa 50 MB, MP4 tối đa 150 MB. Chất lượng tùy nguồn.',
              helperMaxLines: 5,
            ),
            onFieldSubmitted: (_) => _submit(),
            validator: (value) {
              final link = musicLink(value ?? '');
              if (link == null) return 'Dán một liên kết HTTPS hợp lệ.';
              if (_video && !isYouTubeLink(link)) {
                return 'MP4 cần liên kết video YouTube.';
              }
              if (isYouTubeLink(link) && youTubeVideoId(link) == null) {
                return 'Dán link một video YouTube.';
              }
              return null;
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      TextButton(onPressed: _paste, child: const Text('Dán và tải')),
      FilledButton(onPressed: _submit, child: const Text('Tải')),
    ],
  );
}

class _Movie extends StatefulWidget {
  const _Movie(this.path, this.title);
  final String path, title;
  @override
  State<_Movie> createState() => _MovieState();
}

class _MovieState extends State<_Movie> {
  late final player = videoAt(widget.path);
  late final Future<void> ready = player.initialize().then((_) {
    if (mounted) player.play();
  });
  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Center(
      child: FutureBuilder(
        future: ready,
        builder: (context, s) {
          if (s.hasError) return const AioStateView('Không phát được video.');
          if (s.connectionState != ConnectionState.done) {
            return const AioLoading();
          }
          return Column(
            children: [
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: player.value.aspectRatio,
                    child: VideoPlayer(player),
                  ),
                ),
              ),
              SafeArea(
                child: Row(
                  children: [
                    ValueListenableBuilder(
                      valueListenable: player,
                      builder: (_, v, child) => IconButton(
                        tooltip: v.isPlaying ? 'Tạm dừng' : 'Phát',
                        onPressed: v.isPlaying ? player.pause : player.play,
                        icon: Icon(
                          v.isPlaying ? Icons.pause : Icons.play_arrow,
                        ),
                      ),
                    ),
                    Expanded(
                      child: VideoProgressIndicator(
                        player,
                        allowScrubbing: true,
                        padding: const EdgeInsets.symmetric(vertical: 20),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
