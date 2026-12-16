import 'dart:async';
import 'dart:convert';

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

class TiLyMusic extends StatefulWidget {
  const TiLyMusic({super.key, required this.user});
  final TiLyUser user;

  @override
  State<TiLyMusic> createState() => _TiLyMusicState();
}

class _TiLyMusicState extends State<TiLyMusic> {
  final _preferences = SharedPreferencesAsync();
  AudioPlayer? _player;
  StreamSubscription<ProcessingState>? _playback;
  late final _key = 'tily.music.${widget.user.id}';
  List<_Track> _tracks = [];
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
      final tracks = raw == null
          ? <_Track>[]
          : (jsonDecode(raw) as List<dynamic>)
                .cast<Map<String, dynamic>>()
                .map(_Track.fromJson)
                .toList();
      if (mounted) setState(() => _tracks = tracks);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _write(List<_Track> tracks) async {
    await _preferences.setString(
      _key,
      jsonEncode(tracks.map((track) => track.toJson()).toList()),
    );
    if (mounted) setState(() => _tracks = tracks);
  }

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
      await storeMp3(widget.user.id, id, response.stream);
    } finally {
      client.close();
    }
  }

  Future<void> _saveMedia(
    _Track track,
    Future<void> Function(String) save,
  ) async {
    final id = const Uuid().v4();
    await save(id);
    try {
      await _write([
        track.withFile(id),
        ..._tracks.where((old) => old.id != track.id),
      ]);
    } catch (_) {
      await removeMp3(widget.user.id, id);
      rethrow;
    }
    if (track.file != null) {
      try {
        await removeMp3(widget.user.id, track.file!);
      } catch (_) {
        _message('Đã lưu bản mới. Tệp cũ chưa dọn được.');
      }
    }
  }

  Future<void> _addLink() async {
    final track = await showDialog<_Track>(
      context: context,
      builder: (_) => const _LinkDialog(),
    );
    if (!mounted || track == null) return;
    await _perform(() async {
      final url = track.link!;
      if (musicFilesAvailable && !_isYouTube(url)) {
        await _saveMedia(track, (id) => _download(url, id));
      } else {
        await _write([track, ..._tracks]);
      }
    });
  }

  Future<void> _import([_Track? existing]) async {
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
          _Track(
            const Uuid().v4(),
            file.name.replaceFirst(RegExp(r'\.mp3$', caseSensitive: false), ''),
            null,
            null,
          );
      await _saveMedia(
        track,
        (id) => storeMp3(widget.user.id, id, file.openRead()),
      );
    });
  }

  Future<void> _open(_Track track) async {
    final url = track.link!;
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      _message('Chưa mở được liên kết.');
    }
  }

  Future<void> _play(_Track track) async {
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
        await localMusicPath(widget.user.id, track.file!),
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

  Future<void> _export(BuildContext anchor, _Track track) async {
    final box = anchor.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    await _perform(() async {
      final file = await localMusicPath(widget.user.id, track.file!);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file, mimeType: 'audio/mpeg')],
          fileNameOverrides: ['${track.title}.mp3'],
          sharePositionOrigin: origin,
        ),
      );
    });
  }

  Future<void> _delete(_Track track) async {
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
      if (track.file != null) await removeMp3(widget.user.id, track.file!);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
                padding: const EdgeInsets.all(20),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : _addLink,
                        icon: const Icon(Icons.link),
                        label: const Text('Thêm liên kết'),
                      ),
                      if (musicFilesAvailable)
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _import,
                          icon: const Icon(Icons.file_open_outlined),
                          label: const Text('Nhập tệp MP3'),
                        ),
                    ],
                  ),
                  if (_busy) const LinearProgressIndicator(),
                  const SizedBox(height: 16),
                  if (_tracks.isEmpty)
                    const Text(
                      'Thêm link YouTube hoặc đường dẫn MP3 trực tiếp.',
                    ),
                  for (final track in _tracks)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          track.file == null ? Icons.link : Icons.audiotrack,
                        ),
                        title: Text(track.title),
                        subtitle: Text(
                          track.file != null
                              ? 'MP3 trên thiết bị'
                              : _isYouTube(track.link!)
                              ? 'Liên kết YouTube'
                              : 'Liên kết MP3',
                        ),
                        onTap: _busy
                            ? null
                            : () => track.file == null
                                  ? _open(track)
                                  : _play(track),
                        trailing: Builder(
                          builder: (anchor) => PopupMenuButton<String>(
                            enabled: !_busy,
                            onSelected: (action) {
                              switch (action) {
                                case 'open':
                                  _open(track);
                                case 'import':
                                  _import(track);
                                case 'export':
                                  _export(anchor, track);
                                case 'delete':
                                  _delete(track);
                              }
                            },
                            itemBuilder: (_) => [
                              if (track.link != null)
                                const PopupMenuItem(
                                  value: 'open',
                                  child: Text('Mở liên kết'),
                                ),
                              if (musicFilesAvailable && track.file == null)
                                const PopupMenuItem(
                                  value: 'import',
                                  child: Text('Gắn tệp MP3'),
                                ),
                              if (track.file != null)
                                const PopupMenuItem(
                                  value: 'export',
                                  child: Text('Chia sẻ tệp MP3'),
                                ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Xóa'),
                              ),
                            ],
                          ),
                        ),
                        selected: _playing == track.id,
                      ),
                    ),
                ],
              ),
      ),
    ),
  );
}

bool _isYouTube(Uri url) => const {
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'youtu.be',
}.contains(url.host);

Uri? _link(String text) {
  final url = Uri.tryParse(text.trim());
  return url != null &&
          url.scheme == 'https' &&
          url.host.isNotEmpty &&
          url.userInfo.isEmpty
      ? url
      : null;
}

class _Track {
  const _Track(this.id, this.title, this.link, this.file);

  factory _Track.fromJson(Map<String, dynamic> json) => _Track(
    json['id'] as String,
    json['title'] as String,
    json['link'] == null ? null : _link(json['link'] as String),
    json['file'] as String?,
  );

  final String id;
  final String title;
  final Uri? link;
  final String? file;

  _Track withFile(String id) => _Track(this.id, title, link, id);
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'link': link?.toString(),
    'file': file,
  };
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog();

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Thêm liên kết'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _name,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: 'Tên bài',
              counterText: '',
            ),
            validator: (value) =>
                value!.trim().isEmpty ? 'Nhập tên bài.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'URL YouTube hoặc MP3',
            ),
            validator: (value) => _link(value ?? '') == null
                ? 'Nhập liên kết HTTPS hợp lệ.'
                : null,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(
              context,
              _Track(
                const Uuid().v4(),
                _name.text.trim(),
                _link(_url.text),
                null,
              ),
            );
          }
        },
        child: const Text('Lưu'),
      ),
    ],
  );
}
