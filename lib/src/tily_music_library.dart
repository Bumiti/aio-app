import 'package:path/path.dart' as paths;

Uri? musicLink(String text) {
  final value = text.trim();
  final uri = Uri.tryParse(
    RegExp(
          r'^(?:(?:www|music|m)\.)?youtube\.com/|^youtu\.be/',
          caseSensitive: false,
        ).hasMatch(value)
        ? 'https://$value'
        : value,
  );
  return uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty &&
          uri.port == 443
      ? uri
      : null;
}

bool isYouTubeLink(Uri uri) => const {
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'youtu.be',
}.contains(uri.host);

String? youTubeVideoId(Uri uri) {
  if (!isYouTubeLink(uri)) return null;
  final segments = uri.pathSegments.where((part) => part.isNotEmpty).toList();
  final id = switch (segments) {
    [final value] when uri.host == 'youtu.be' => value,
    ['watch'] => uri.queryParameters['v']?.replaceFirst(
      RegExp(r'(?:%5C|\\)$', caseSensitive: false),
      '',
    ),
    ['shorts' || 'live' || 'embed', final value] => value,
    _ => null,
  };
  return id != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) ? id : null;
}

String directMusicTitle(Uri uri) {
  final name = uri.pathSegments.isEmpty
      ? ''
      : paths.basenameWithoutExtension(uri.pathSegments.last);
  return name.trim().isEmpty ? 'Tệp MP3' : name.trim();
}

class MusicAlbum {
  const MusicAlbum(this.id, this.name);

  factory MusicAlbum.fromJson(Map<String, dynamic> row) =>
      MusicAlbum(row['id'] as String, row['name'] as String);

  final String id;
  final String name;

  Map<String, String> toJson() => {'id': id, 'name': name};
}

class MusicTrack {
  const MusicTrack(
    this.id,
    this.title,
    this.link,
    this.file, {
    this.channel = '',
    this.thumbnail,
    this.albumIds = const {},
  });

  factory MusicTrack.fromJson(Map<String, dynamic> row) => MusicTrack(
    row['id'] as String,
    row['title'] as String,
    musicLink(row['link'] as String? ?? ''),
    row['file'] as String?,
    channel: row['channel'] as String? ?? '',
    thumbnail: musicLink(row['thumbnail'] as String? ?? ''),
    albumIds: (row['albumIds'] as List<dynamic>? ?? const [])
        .cast<String>()
        .toSet(),
  );

  final String id;
  final String title;
  final Uri? link;
  final String? file;
  final String channel;
  final Uri? thumbnail;
  final Set<String> albumIds;

  bool get video => file?.endsWith('.mp4') == true;
  String get extension => video ? 'mp4' : 'mp3';
  String? get videoId => link == null ? null : youTubeVideoId(link!);

  MusicTrack edited({
    String? title,
    String? file,
    String? channel,
    Uri? thumbnail,
    Set<String>? albumIds,
  }) => MusicTrack(
    id,
    title ?? this.title,
    link,
    file ?? this.file,
    channel: channel ?? this.channel,
    thumbnail: thumbnail ?? this.thumbnail,
    albumIds: albumIds ?? this.albumIds,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'link': link?.toString(),
    'file': file,
    'channel': channel,
    'thumbnail': thumbnail?.toString(),
    'albumIds': albumIds.toList(),
  };
}

class MusicLibrary {
  const MusicLibrary({this.tracks = const [], this.albums = const []});

  factory MusicLibrary.fromJson(Object? data) {
    if (data == null) return const MusicLibrary();
    final old = data is List<dynamic> ? data : null;
    final fields = old == null ? data as Map<String, dynamic> : null;
    return MusicLibrary(
      tracks: (old ?? fields!['tracks'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(MusicTrack.fromJson)
          .toList(),
      albums: (fields?['albums'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>()
          .map(MusicAlbum.fromJson)
          .toList(),
    );
  }

  final List<MusicTrack> tracks;
  final List<MusicAlbum> albums;

  Map<String, dynamic> toJson() => {
    'tracks': tracks.map((track) => track.toJson()).toList(),
    'albums': albums.map((album) => album.toJson()).toList(),
  };
}
