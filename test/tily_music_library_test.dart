import 'package:bumiti_expenses/src/tily_music_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('radio link keeps just the selected video', () {
    final link = musicLink(
      'https://www.youtube.com/watch?v=T0sHaz4H9MQ&list=RDT0sHaz4H9MQ&start_radio=1',
    );
    expect(youTubeVideoId(link!), 'T0sHaz4H9MQ');
    expect(
      youTubeVideoId(
        musicLink(
          r'https://www.youtube.com/watch?v=T0sHaz4H9MQ\&list=RDT0sHaz4H9MQ\&start_radio=1',
        )!,
      ),
      'T0sHaz4H9MQ',
    );
  });
  test('normalizes the common YouTube links and rejects a playlist or spoofed host', () {
    const id = 'dQw4w9WgXcQ';
    for (final url in [
      'https://youtu.be/$id?si=abc',
      'https://www.youtube.com/watch?v=$id&list=test',
      'https://m.youtube.com/shorts/$id',
      'https://music.youtube.com/watch?v=$id',
      'https://www.youtube.com/live/$id',
    ]) {
      expect(youTubeVideoId(musicLink(url)!), id);
    }
    expect(
      youTubeVideoId(Uri.parse('https://youtube.com.example/watch?v=$id')),
      isNull,
    );
    expect(
      youTubeVideoId(Uri.parse('https://youtube.com/playlist?list=abc')),
      isNull,
    );
    expect(musicLink('https://user@youtube.com/watch?v=$id'), isNull);
  });

  test(
    'reads the existing library and keeps an attached MP3 when editing albums',
    () {
      final before = MusicLibrary.fromJson([
        {
          'id': 'track',
          'title': 'Bản nhạc cũ',
          'link': 'https://youtu.be/dQw4w9WgXcQ',
          'file': 'local-file',
        },
      ]);
      expect(before.albums, isEmpty);
      expect(before.tracks.single.videoId, 'dQw4w9WgXcQ');
      final edited = MusicLibrary(
        tracks: [
          before.tracks.single.edited(title: 'Tên mới', albumIds: {'album'}),
        ],
        albums: const [MusicAlbum('album', 'Album')],
      );
      final after = MusicLibrary.fromJson(edited.toJson());
      expect(after.tracks.single.title, 'Tên mới');
      expect(after.tracks.single.file, 'local-file');
      expect(after.tracks.single.albumIds, {'album'});
      expect(after.albums.single.name, 'Album');
    },
  );
}
