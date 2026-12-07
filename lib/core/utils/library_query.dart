import '../../domain/models/library_sort.dart';
import '../../domain/models/track.dart';

List<Track> filterAndSortTracks(
  List<Track> tracks, {
  String query = '',
  String? folderName,
  required LibrarySortConfig sort,
}) {
  final words = query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .toList();
  final result = tracks.where((track) {
    if (folderName != null && track.folderName != folderName) return false;
    final text = [
      track.title,
      track.artist,
      track.album,
      track.folderName,
      track.fileName,
      track.format,
    ].join(' ').toLowerCase();
    return words.every(text.contains);
  }).toList();
  int text(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
  result.sort((a, b) {
    var comparison = switch (sort.field) {
      LibrarySortField.folderAndTitle =>
        text(a.folderName, b.folderName) != 0
            ? text(a.folderName, b.folderName)
            : text(a.title, b.title),
      LibrarySortField.title => text(a.title, b.title),
      LibrarySortField.artist => text(a.artist, b.artist),
      LibrarySortField.album => text(a.album, b.album),
      LibrarySortField.duration => a.durationMs.compareTo(b.durationMs),
      LibrarySortField.lastModified => a.lastModifiedMs.compareTo(
        b.lastModifiedMs,
      ),
    };
    if (comparison == 0) comparison = text(a.filePath, b.filePath);
    if (comparison == 0) comparison = a.filePath.compareTo(b.filePath);
    if (comparison == 0) comparison = a.id.compareTo(b.id);
    return sort.ascending ? comparison : -comparison;
  });
  return result;
}
