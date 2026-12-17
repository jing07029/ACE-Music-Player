import 'dart:convert';

import '../../domain/models/lyric_document.dart';
import '../../domain/models/lyric_line.dart';

final _timestamp = RegExp(r'\[(\d+):(\d{2})(?:[.:](\d{1,3}))?\]');
final _wordTimestamp = RegExp(r'<\d+:[0-5]\d(?:[.:]\d{1,3})?>');
final _offset = RegExp(
  r'\[\s*offset\s*:\s*([+-]?\d+)\s*\]',
  caseSensitive: false,
);
final _metadata = RegExp(
  r'\[\s*[a-z][a-z0-9]*\s*:[^\]]*\]',
  caseSensitive: false,
);

LyricDocument parseLrc(
  String content, {
  String? sourcePath,
  LyricSourceType sourceType = LyricSourceType.none,
}) {
  var offsetMs = 0;
  var hasTimestamp = false;
  final timed = <LyricLine>[];
  final plain = <LyricLine>[];
  for (final raw in const LineSplitter().convert(
    content.replaceFirst('\ufeff', ''),
  )) {
    for (final match in _offset.allMatches(raw)) {
      offsetMs = int.tryParse(match[1]!) ?? offsetMs;
    }
    final stamps = _timestamp.allMatches(raw).toList();
    hasTimestamp |= stamps.isNotEmpty;
    final text = raw
        .replaceAll(_timestamp, '')
        .replaceAll(_metadata, '')
        .replaceAll(_wordTimestamp, '')
        .trim();
    if (text.isEmpty) continue;
    if (stamps.isEmpty) {
      plain.add(LyricLine(timestampMs: 0, text: text));
    } else {
      for (final stamp in stamps) {
        final minutes = int.tryParse(stamp[1]!);
        final seconds = int.tryParse(stamp[2]!);
        final milliseconds = int.tryParse((stamp[3] ?? '').padRight(3, '0'));
        if (minutes == null ||
            minutes > 99999 ||
            seconds == null ||
            seconds > 59 ||
            milliseconds == null) {
          continue;
        }
        timed.add(
          LyricLine(
            timestampMs: minutes * 60000 + seconds * 1000 + milliseconds,
            text: text,
          ),
        );
      }
    }
  }
  final sorted = LyricDocument(lines: timed, isSynced: true).lines;
  final merged = <LyricLine>[];
  for (final line in sorted) {
    if (merged.isNotEmpty && merged.last.timestampMs == line.timestampMs) {
      final previous = merged.removeLast();
      merged.add(
        previous.copyWith(
          translation: previous.translation == null
              ? line.text
              : '${previous.translation}\n${line.text}',
        ),
      );
    } else {
      merged.add(line);
    }
  }
  return LyricDocument(
    lines: hasTimestamp ? merged : plain,
    offsetMs: offsetMs,
    sourcePath: sourcePath,
    isSynced: merged.isNotEmpty,
    sourceType: sourceType,
  );
}
