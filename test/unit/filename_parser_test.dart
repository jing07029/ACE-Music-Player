import 'package:flutter_test/flutter_test.dart';
import 'package:ace_music_player/core/utils/filename_parser.dart';

void main() {
  test('filename fallback preserves Chinese artists, punctuation and title suffixes', () {
    for (final separator in [' - ', ' – ', ' — ']) {
      expect(parseFilename(' 周杰伦、费玉清$separator千里之外 (Live) - 合唱.FLAC '), (
        artist: '周杰伦、费玉清',
        title: '千里之外 (Live) - 合唱',
      ));
    }
    expect(parseFilename('Artist - Title - Part II.mp3'), (
      artist: 'Artist',
      title: 'Title - Part II',
    ));
    expect(parseFilename('  无分隔符.wav '), (artist: '未知歌手', title: '无分隔符'));
    expect(parseFilename('Daylight.ogg'), (artist: '未知歌手', title: 'Daylight'));
    expect(parseFilename('AC-DC - Song.m4a'), (artist: 'AC-DC', title: 'Song'));
  });
}
