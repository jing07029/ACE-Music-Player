import '../models/lyric_document.dart';
import '../models/track.dart';

abstract interface class LyricRepository {
  Future<LyricDocument?> resolveForTrack(
    Track track, {
    List<String> additionalSearchDirectories = const [],
  });
  Future<LyricDocument> loadFromFile(
    String filePath, {
    LyricSourceType sourceType = LyricSourceType.customBound,
  });
  Future<List<String>> loadLyricDirectories();
  Future<void> saveLyricDirectories(List<String> directories);
}
