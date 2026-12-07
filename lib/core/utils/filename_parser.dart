import 'package:path/path.dart' as p;

({String artist, String title}) parseFilename(String fileName) {
  final name = p.basenameWithoutExtension(fileName.trim()).trim();
  final match = RegExp(r' [-–—] ').firstMatch(name);
  if (match == null) return (artist: '未知歌手', title: name);
  final artist = name.substring(0, match.start).trim();
  final title = name.substring(match.end).trim();
  return (
    artist: artist.isEmpty ? '未知歌手' : artist,
    title: title.isEmpty ? name : title,
  );
}
