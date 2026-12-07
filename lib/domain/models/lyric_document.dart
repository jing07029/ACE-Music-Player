import 'lyric_line.dart';

enum LyricSourceType {
  customBound,
  embedded,
  sameDirectory,
  lyricFolderExact,
  lyricFolderFuzzy,
  none,
}

class LyricDocument {
  LyricDocument({
    required List<LyricLine> lines,
    this.offsetMs = 0,
    this.sourcePath,
    required this.isSynced,
    this.sourceType = LyricSourceType.none,
  }) : lines = List.unmodifiable(
         // Preserve input order for equal timestamps, including unsynced text.
         (lines.indexed.toList()..sort((a, b) {
               final order = a.$2.timestampMs.compareTo(b.$2.timestampMs);
               return order == 0 ? a.$1.compareTo(b.$1) : order;
             }))
             .map((entry) => entry.$2),
       );

  final List<LyricLine> lines;
  final int offsetMs;
  final String? sourcePath;
  final bool isSynced;
  final LyricSourceType sourceType;

  int activeLineIndexAt(int positionMs) {
    if (!isSynced || lines.isEmpty) return -1;
    final effectiveMs = positionMs + offsetMs;
    var low = 0;
    var high = lines.length;
    while (low < high) {
      final middle = low + ((high - low) ~/ 2);
      if (lines[middle].timestampMs <= effectiveMs) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low - 1;
  }
}
