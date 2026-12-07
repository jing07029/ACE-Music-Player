import '../models/library_index.dart';
import '../models/library_scan_progress.dart';

abstract class LibraryRepository {
  Future<LibraryIndex> removeTracks(
    Set<String> trackIds, {
    bool deleteFiles = false,
  });
  Future<LibraryIndex> loadIndex();
  Future<LibraryIndex> scanDirectories(
    List<String> rootDirectories, {
    void Function(LibraryScanProgress progress)? onProgress,
  });
  Future<LibraryIndex> addDirectory(
    String directoryPath, {
    void Function(LibraryScanProgress progress)? onProgress,
  });
  Future<LibraryIndex> removeDirectory(String directoryPath);
  Future<LibraryIndex> updateTrackCustomLyric(
    String trackId,
    String? lyricPath,
  );
}
