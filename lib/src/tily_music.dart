import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart' as picker;
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import 'tily_account.dart';
import 'tily_music_files.dart';
import 'tily_music_library.dart';
import 'tily_item_dialogs.dart';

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

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on FormatException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('Chưa xử lý được tệp nhạc. Bạn thử lại nhé.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download(Uri url, String id) async {
    final client = http.Client();
    try {
      final request = http.Request('GET', url)..followRedirects = false;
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
    Future<void> Function(String) save,
  ) async {
    final id = const Uuid().v4();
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
    final url = await showDialog<Uri>(
      context: context,
      builder: (_) => const _LinkDialog(),
    );
    if (!mounted || url == null) return;
    await _perform(() async {
      final videoId = youTubeVideoId(url);
      if (_tracks.any(
        (item) => videoId != null ? item.videoId == videoId : item.link == url,
      )) {
        _message('Bài này đã có trong thư viện.');
        return;
      }

      final id = const Uuid().v4();
      if (videoId != null) {
        final draft = MusicTrack(
          id,
          'Video YouTube',
          Uri.https('www.youtube.com', '/watch', {'v': videoId}),
          null,
          thumbnail: Uri.https('i.ytimg.com', '/vi/$videoId/hqdefault.jpg'),
        );
        final track = await _youTubeInfo(draft);
        if (!mounted) return;
        await _write([track ?? draft, ..._tracks]);
        if (mounted) setState(() => _album = null);
        if (track == null) {
          _message(
            'Đã lưu link. Bạn có thể thử lấy lại thông tin trong menu của bài.',
          );
        }
        return;
      }
      final track = MusicTrack(id, directMusicTitle(url), url, null);
      if (musicFilesAvailable) {
        await _saveMedia(track, (file) => _download(url, file));
      } else {
        await _write([track, ..._tracks]);
      }
      if (mounted) setState(() => _album = null);
    });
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
      final file = await picker.openFile(
        acceptedTypeGroups: const [
          picker.XTypeGroup(
            label: 'MP3',
            extensions: ['mp3'],
            uniformTypeIdentifiers: ['public.mp3'],
          ),
        ],
      );
      if (file == null || !mounted) return;
      final track =
          existing ??
          MusicTrack(
            const Uuid().v4(),
            file.name.replaceFirst(RegExp(r'\.mp3$', caseSensitive: false), ''),
            null,
            null,
          );
      await _saveMedia(
        track,
        (id) => storeMp3(widget.session.user.id, id, file.openRead()),
      );
    });
  }

  Future<void> _open(MusicTrack track) async {
    final url = track.link!;
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      _message('Chưa mở được liên kết.');
    }
  }

  Future<void> _play(MusicTrack track) async {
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
          files: [XFile(file, mimeType: 'audio/mpeg')],
          fileNameOverrides: ['${track.title}.mp3'],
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
      appBar: AppBar(title: const Text('Thư viện nhạc')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _failed
              ? TextButton(
                  onPressed: _load,
                  child: const Text('Thử tải lại thư viện'),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy ? null : _addLink,
                          icon: const Icon(Icons.link),
                          label: const Text('Dán liên kết'),
                        ),
                        if (musicFilesAvailable)
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _import,
                            icon: const Icon(Icons.file_open_outlined),
                            label: const Text('Nhập MP3'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            key: ValueKey(_album),
                            initialValue: _album ?? '',
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Album',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('Tất cả bài'),
                              ),
                              for (final album in _library.albums)
                                DropdownMenuItem(
                                  value: album.id,
                                  child: Text(
                                    album.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (value) => setState(
                                    () => _album = value == '' ? null : value,
                                  ),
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
                            onSelected: (action) => action == 'rename'
                                ? _editAlbum(current)
                                : _deleteAlbum(current),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text('Đổi tên album'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Xóa album'),
                              ),
                            ],
                          ),
                      ],
                    ),
                    if (_busy) const LinearProgressIndicator(),
                    const SizedBox(height: 12),
                    if (visible.isEmpty)
                      Text(
                        current == null
                            ? 'Dán link YouTube hoặc nhập tệp MP3.'
                            : 'Album chưa có bài.',
                      ),
                    for (final track in visible) _trackTile(track),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _trackTile(MusicTrack track) => Card(
    child: ListTile(
      leading: track.thumbnail == null
          ? Icon(track.file == null ? Icons.link : Icons.audiotrack)
          : ClipRRect(
              borderRadius: BorderRadius.circular(6),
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
      title: Text(track.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        track.channel.isNotEmpty
            ? track.channel
            : track.file != null
            ? 'MP3 trên thiết bị'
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
            'open' => _open(track),
            'import' => _import(track),
            'export' => _export(anchor, track),
            _ => _delete(track),
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'rename', child: Text('Đổi tên bài')),
            const PopupMenuItem(value: 'album', child: Text('Xếp vào album')),
            if (track.videoId != null && track.channel.isEmpty)
              const PopupMenuItem(
                value: 'metadata',
                child: Text('Lấy thông tin YouTube'),
              ),
            if (track.link != null && track.file != null)
              const PopupMenuItem(value: 'open', child: Text('Mở liên kết')),
            if (musicFilesAvailable && track.file == null)
              const PopupMenuItem(value: 'import', child: Text('Gắn tệp MP3')),
            if (track.file != null)
              const PopupMenuItem(value: 'export', child: Text('Chia sẻ MP3')),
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
  final _url = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, musicLink(_url.text));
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
    title: const Text('Thêm liên kết nhạc'),
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _url,
        autofocus: true,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          labelText: 'Link YouTube hoặc MP3',
          hintText: 'https://...',
        ),
        onFieldSubmitted: (_) => _submit(),
        validator: (value) {
          final link = musicLink(value ?? '');
          if (link == null) return 'Dán một liên kết HTTPS hợp lệ.';
          if (isYouTubeLink(link) && youTubeVideoId(link) == null) {
            return 'Dán link một video YouTube.';
          }
          return null;
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      TextButton(onPressed: _paste, child: const Text('Dán và thêm')),
      FilledButton(onPressed: _submit, child: const Text('Thêm')),
    ],
  );
}
