import 'package:pinyin/pinyin.dart';

import '../../domain/models/library_sort.dart';
import '../../domain/models/track.dart';

List<Track>? _source;
List<Track> _snapshot = const [];
final _results = <(String, String?, LibrarySortConfig), List<Track>>{};
final _indexes =
    <(String, String, String, String, String, String), _SearchTrack>{};

List<Track> filterAndSortTracks(
  List<Track> tracks, {
  String query = '',
  String? folderName,
  required LibrarySortConfig sort,
}) {
  // The public helper also accepts mutable lists. Check the actual items before
  // returning a cached result so same-length edits cannot leave stale tracks.
  var sourceChanged =
      !identical(tracks, _source) || tracks.length != _snapshot.length;
  for (var i = 0; !sourceChanged && i < tracks.length; i++) {
    sourceChanged = !identical(tracks[i], _snapshot[i]);
  }
  if (sourceChanged) {
    _source = tracks;
    _snapshot = List.of(tracks);
    _results.clear();
  }
  final phrase = _normalize(query);
  final key = (phrase, folderName, sort);
  final cached = _results[key];
  if (cached != null) return cached;

  final words = phrase.isEmpty ? const <String>[] : phrase.split(' ');
  final result = <({Track track, int score})>[];
  for (final track in tracks) {
    if (folderName != null && track.folderName != folderName) continue;
    if (words.isEmpty) {
      result.add((track: track, score: 0));
      continue;
    }
    final fingerprint = (
      track.title,
      track.artist,
      track.album,
      track.folderName,
      track.fileName,
      track.format,
    );
    // Keep recent metadata around across scans, with a bounded cache.
    final existing = _indexes.remove(fingerprint);
    final index =
        existing ??
        _SearchTrack([
          track.title,
          track.artist,
          track.album,
          track.folderName,
          track.fileName,
          track.format,
        ]);
    _indexes[fingerprint] = index;
    final score = index.score(phrase, words);
    if (score > 0) result.add((track: track, score: score));
  }
  final indexLimit = tracks.length < 4096 ? 4096 : tracks.length;
  while (_indexes.length > indexLimit) {
    _indexes.remove(_indexes.keys.first);
  }
  int text(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
  result.sort((left, right) {
    final relevance = right.score.compareTo(left.score);
    if (relevance != 0) return relevance;
    final a = left.track;
    final b = right.track;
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
  if (_results.length >= 8) _results.remove(_results.keys.first);
  return _results[key] = List.unmodifiable(result.map((entry) => entry.track));
}

final _han = RegExp(r'\p{Script=Han}+', unicode: true);
final _lettersAndNumbers = RegExp(r'[\p{L}\p{N}]+', unicode: true);
final _marks = RegExp(r'\p{M}', unicode: true);
final _latinWord = RegExp(r'^[a-z0-9]+$');
final _accents = <int, String>{
  for (final (letters, replacement) in [
    ('áàâäãå', 'a'),
    ('éèêë', 'e'),
    ('íìîï', 'i'),
    ('óòôöõ', 'o'),
    ('úùûü', 'u'),
    ('ñ', 'n'),
    ('ç', 'c'),
  ])
    for (final rune in letters.runes) rune: replacement,
};

String _foldWidth(int rune) => String.fromCharCode(
  rune == 0x3000
      ? 0x20
      : (rune >= 0xff01 && rune <= 0xff5e ? rune - 0xfee0 : rune),
);

String _foldLetters(String text) => text
    .toLowerCase()
    .runes
    .map((rune) => _accents[rune] ?? String.fromCharCode(rune))
    .join()
    .replaceAll(_marks, '');

String _simplify(String text) =>
    _han.hasMatch(text) ? ChineseHelper.convertToSimplifiedChinese(text) : text;

String _normalize(String text) => _lettersAndNumbers
    .allMatches(_foldLetters(_simplify(text.runes.map(_foldWidth).join())))
    .map((match) => match[0]!)
    .join(' ');

String _compact(String text) => text.replaceAll(' ', '');

String? _fullPinyin(String text) {
  try {
    return PinyinHelper.getPinyin(text);
  } on PinyinException {
    // Text and initials remain searchable outside the full-pinyin dictionary.
    return null;
  }
}

class _SearchField {
  _SearchField(String text, {required bool transliterate})
    : text = _normalize(text) {
    compact = _compact(this.text);
    if (transliterate && _han.hasMatch(this.text)) {
      pinyin = _normalize(_fullPinyin(this.text) ?? '');
      compactPinyin = _compact(pinyin);
      initials = _compact(_normalize(PinyinHelper.getShortPinyin(this.text)));
    }
  }

  final String text;
  late final String compact;
  String pinyin = '';
  String compactPinyin = '';
  String initials = '';
}

class _SearchTrack {
  _SearchTrack(List<String> values)
    : fields = [
        for (var i = 0; i < values.length; i++)
          _SearchField(values[i], transliterate: i < 3),
      ];

  final List<_SearchField> fields;

  int _directScore(String phrase, String compact) {
    var best = 0;
    for (var i = 0; i < fields.length; i++) {
      final field = fields[i];
      final rank = i == 0 ? 90 : (i == 1 ? 70 : 30 - (i - 2) * 5);
      final score = field.text == phrase || field.compact == compact
          ? rank + 8
          : field.text.startsWith(phrase) || field.compact.startsWith(compact)
          ? rank + 4
          : field.text.contains(phrase) || field.compact.contains(compact)
          ? rank
          : 0;
      if (score > best) best = score;
      if (i < 3 && best < 60) {
        if (field.pinyin.contains(phrase) ||
            field.compactPinyin.contains(compact)) {
          best = 60;
        } else if (best < 55 && field.initials.contains(compact)) {
          best = 55;
        }
      }
    }
    return best;
  }

  int score(String phrase, List<String> words) {
    var total = 0;
    for (final word in words) {
      var score = _directScore(word, word);
      if (score == 0 && word.length >= 4 && _latinWord.hasMatch(word)) {
        if (fields.any((field) => _hasNearSubstring(field.compact, word))) {
          score = 8;
        }
      }
      if (score == 0 && word.runes.length >= 3) {
        if (fields.any((field) => _isSubsequence(field.compact, word))) {
          score = 1;
        }
      }
      if (score == 0) return 0;
      total += score;
    }
    if (words.length > 1) total += _directScore(phrase, _compact(phrase));
    return total;
  }
}

bool _hasNearSubstring(String field, String word) {
  for (var start = 0; start <= field.length - word.length + 1; start++) {
    for (var length = word.length - 1; length <= word.length + 1; length++) {
      if (start + length <= field.length &&
          _withinOneEdit(word, field, start, length)) {
        return true;
      }
    }
  }
  return false;
}

bool _withinOneEdit(String word, String field, int start, int length) {
  var i = 0;
  while (i < length &&
      i < word.length &&
      word.codeUnitAt(i) == field.codeUnitAt(start + i)) {
    i++;
  }
  if (i == length || i == word.length) return true;
  if (length == word.length &&
      i + 1 < length &&
      word.codeUnitAt(i) == field.codeUnitAt(start + i + 1) &&
      word.codeUnitAt(i + 1) == field.codeUnitAt(start + i)) {
    i += 2;
  } else {
    final skipWord = length <= word.length ? 1 : 0;
    final skipField = length >= word.length ? 1 : 0;
    for (var j = i + skipWord; j < word.length; j++) {
      if (word.codeUnitAt(j) !=
          field.codeUnitAt(start + j - skipWord + skipField)) {
        return false;
      }
    }
    return true;
  }
  while (i < length && word.codeUnitAt(i) == field.codeUnitAt(start + i)) {
    i++;
  }
  return i == length;
}

bool _isSubsequence(String field, String word) {
  final letters = word.runes.iterator..moveNext();
  for (final rune in field.runes) {
    if (rune == letters.current && !letters.moveNext()) return true;
  }
  return false;
}

typedef _Range = ({int start, int end});

class _HighlightText {
  _HighlightText(this.text, this.offsets);
  final String text;
  final List<_Range> offsets;

  Iterable<_Range> find(String word) sync* {
    var index = text.indexOf(word);
    while (index >= 0) {
      yield (
        start: offsets[index].start,
        end: offsets[index + word.length - 1].end,
      );
      index = text.indexOf(word, index + 1);
    }
  }

  late final (_HighlightText, _HighlightText)? pinyin = _makePinyin();

  (_HighlightText, _HighlightText)? _makePinyin() {
    if (!_han.hasMatch(text)) return null;
    final full = StringBuffer();
    final initials = StringBuffer();
    final fullOffsets = <_Range>[];
    final initialOffsets = <_Range>[];

    void copyText(int start, int end) {
      final part = text.substring(start, end);
      full.write(part);
      initials.write(part);
      fullOffsets.addAll(offsets.getRange(start, end));
      initialOffsets.addAll(offsets.getRange(start, end));
    }

    var index = 0;
    for (final match in _han.allMatches(text)) {
      copyText(index, match.start);
      final han = match[0]!;
      final syllables = _fullPinyin(han)?.split(' ');
      final short = PinyinHelper.getShortPinyin(han);
      final runes = han.runes.toList();
      if (syllables?.length == runes.length && short.length == runes.length) {
        var offset = match.start;
        for (var i = 0; i < runes.length; i++) {
          final syllable = _compact(_normalize(syllables![i]));
          full.write(syllable);
          fullOffsets.addAll(List.filled(syllable.length, offsets[offset]));
          initials.write(short[i]);
          initialOffsets.add(offsets[offset]);
          offset += runes[i] > 0xffff ? 2 : 1;
        }
      } else {
        copyText(match.start, match.end);
      }
      index = match.end;
    }
    copyText(index, text.length);
    return (
      _HighlightText(full.toString(), fullOffsets),
      _HighlightText(initials.toString(), initialOffsets),
    );
  }
}

final _highlightCache = <String, _HighlightText>{};

_HighlightText _mapHighlightText(String text) {
  final original = text.runes.toList();
  final simplified = _simplify(original.map(_foldWidth).join()).runes.toList();
  final compact = StringBuffer();
  final offsets = <_Range>[];
  var start = 0;
  for (var i = 0; i < original.length; i++) {
    var end = start + (original[i] > 0xffff ? 2 : 1);
    final source = simplified.length == original.length
        ? String.fromCharCode(simplified[i])
        : _simplify(_foldWidth(original[i]));
    final folded = _foldLetters(source);
    // Include decomposed accents in the preceding character's highlight.
    while (i + 1 < original.length &&
        _marks.hasMatch(String.fromCharCode(original[i + 1]))) {
      i++;
      end += original[i] > 0xffff ? 2 : 1;
    }
    for (final match in _lettersAndNumbers.allMatches(folded)) {
      compact.write(match[0]);
      offsets.addAll(List.filled(match[0]!.length, (start: start, end: end)));
    }
    start = end;
  }

  return _HighlightText(compact.toString(), offsets);
}

/// Returns merged UTF-16 spans in the original display text.
List<({int start, int end})> findSearchHighlightRanges(
  String text,
  String query,
) {
  final phrase = _normalize(query);
  if (phrase.isEmpty || text.isEmpty) return const [];

  final mapped = _highlightCache.putIfAbsent(
    text,
    () => _mapHighlightText(text),
  );
  if (_highlightCache.length > 512) {
    _highlightCache.remove(_highlightCache.keys.first);
  }
  final ranges = <_Range>[];
  for (final word in phrase.split(' ').toSet()) {
    var matches = mapped.find(word);
    if (matches.isEmpty && _latinWord.hasMatch(word)) {
      final projections = mapped.pinyin;
      if (projections != null) {
        matches = projections.$1.find(word);
        if (matches.isEmpty) matches = projections.$2.find(word);
      }
    }
    ranges.addAll(matches);
  }
  ranges.sort((a, b) => a.start.compareTo(b.start));
  final merged = <_Range>[];
  for (final range in ranges) {
    if (merged.isEmpty || range.start > merged.last.end) {
      merged.add(range);
    } else if (range.end > merged.last.end) {
      merged[merged.length - 1] = (start: merged.last.start, end: range.end);
    }
  }
  return merged;
}
