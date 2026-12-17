import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/platform/android_saf_storage.dart';
import '../../core/utils/lyric_normalizer.dart';
import '../../domain/models/lyric_document.dart';
import '../../domain/models/track.dart';
import 'lrc_parser.dart';

typedef EmbeddedLyricReader = Future<String?> Function(Track track);
typedef LyricFileLoader = Future<LyricDocument> Function(
  String path, {
  LyricSourceType sourceType,
});

({String artist, String title}) _parts(String stem) {
  final separator = RegExp(r'\s+[-–—－]\s+').firstMatch(stem);
  return separator == null
      ? (artist: '', title: stem)
      : (
          artist: stem.substring(0, separator.start),
          title: stem.substring(separator.end),
        );
}

bool _artistsMatch(Set<String> a, Set<String> b) => a.any(
  (left) => b.any(
    (right) => left == right || left.contains(right) || right.contains(left),
  ),
);

class LyricMatcher {
  const LyricMatcher({this.safStorage});

  final AndroidSafStorage? safStorage;

  Future<LyricDocument?> resolveForTrack(
    Track track, {
    required LyricFileLoader loadFromFile,
    required EmbeddedLyricReader readEmbeddedLyrics,
    List<String> searchDirectories = const [],
  }) async {
    Future<LyricDocument?> tryLoad(String path, LyricSourceType source) async {
      try {
        final document = await loadFromFile(path, sourceType: source);
        return document.lines.isEmpty ? null : document;
      } on FileSystemException {
        return null;
      } on FormatException {
        return null;
      }
    }

    final custom = track.customLyricPath;
    if (custom != null && custom.isNotEmpty) {
      final document = await tryLoad(custom, LyricSourceType.customBound);
      if (document != null) return document;
    }
    try {
      final content = await readEmbeddedLyrics(track);
      if (content != null && content.trim().isNotEmpty) {
        final document = parseLrc(
          content,
          sourceType: LyricSourceType.embedded,
        );
        if (document.lines.isNotEmpty) return document;
      }
    } catch (_) {
      // Unsupported or corrupt audio tags must not stop external lookup.
    }

    final directory = p.dirname(track.filePath);
    final nearby = await _collect([directory], recursive: false);
    final stem = p.basenameWithoutExtension(track.filePath);

    Future<LyricDocument?> loadCandidate(
      _LyricCandidate candidate,
      LyricSourceType source,
    ) async {
      for (final path in [candidate.safUri, candidate.filePath].nonNulls) {
        final document = await tryLoad(path, source);
        if (document != null) return document;
      }
      return null;
    }

    for (final path in nearby.keys.toList()..sort()) {
      final candidate = nearby[path]!;
      if (p.basenameWithoutExtension(candidate.name) == stem) {
        final document = await loadCandidate(
          candidate,
          LyricSourceType.sameDirectory,
        );
        if (document != null) return document;
      }
    }
    final candidates = {...nearby, ...await _collect(searchDirectories)};
    final ranked = <({String path, _LyricCandidate candidate, int score})>[];
    for (final MapEntry(key: path, value: candidate) in candidates.entries) {
      final score = _score(
        track,
        stripKugouSuffix(p.basenameWithoutExtension(candidate.name)),
      );
      if (score >= 60) {
        ranked.add((path: path, candidate: candidate, score: score));
      }
    }
    ranked.sort((a, b) {
      final score = b.score.compareTo(a.score);
      return score == 0 ? a.path.compareTo(b.path) : score;
    });
    for (final candidate in ranked) {
      final document = await loadCandidate(
        candidate.candidate,
        candidate.score == 100
            ? LyricSourceType.lyricFolderExact
            : LyricSourceType.lyricFolderFuzzy,
      );
      if (document != null) return document;
    }
    return null;
  }

  int _score(Track track, String stem) {
    final candidate = _parts(stem);
    final candidateArtists = extractArtistTokens(candidate.artist);
    final primaryArtists = extractArtistTokens(track.artist);
    final fallback = _parts(
      stripKugouSuffix(p.basenameWithoutExtension(track.fileName)),
    );
    final artists = primaryArtists.isNotEmpty
        ? primaryArtists
        : extractArtistTokens(fallback.artist);
    // Metadata artist is authoritative; a conflicting filename cannot bypass it.
    if (artists.isNotEmpty &&
        candidateArtists.isNotEmpty &&
        !_artistsMatch(artists, candidateArtists)) {
      return 0;
    }
    final normalizedStem = normalizeLyricText(stem);
    if (normalizedStem.isNotEmpty &&
        normalizedStem ==
            normalizeLyricText(
              stripKugouSuffix(p.basenameWithoutExtension(track.fileName)),
            )) {
      return 100;
    }
    var best = 0;
    for (final identity in [
      (artist: track.artist, title: track.title),
      fallback,
    ]) {
      final title = normalizeLyricText(identity.title);
      final candidateTitle = normalizeLyricText(candidate.title);
      if (title.isEmpty || candidateTitle.isEmpty) continue;
      var score = 0;
      if (title == candidateTitle) {
        if (artists.isEmpty || candidateArtists.isEmpty) {
          score = 60;
        } else if (normalizeLyricText(identity.artist) ==
                normalizeLyricText(candidate.artist) &&
            _artistsMatch(
              extractArtistTokens(identity.artist),
              candidateArtists,
            )) {
          score = 100;
        } else {
          score = 90;
        }
      } else if (artists.isNotEmpty &&
          candidateArtists.isNotEmpty &&
          normalizeLyricText(
            identity.title,
            stripParentheticals: true,
          ).isNotEmpty &&
          normalizeLyricText(identity.title, stripParentheticals: true) ==
              normalizeLyricText(candidate.title, stripParentheticals: true)) {
        score = 80;
      }
      if (score > best) best = score;
    }
    return best;
  }

  Future<Map<String, _LyricCandidate>> _collect(
    List<String> directories, {
    bool recursive = true,
  }) async {
    final files = <String, _LyricCandidate>{};
    final visited = <String>{};
    Future<void> visit(String path) async {
      final normalized = p.normalize(p.absolute(path));
      if (!visited.add(normalized)) return;
      try {
        await for (final entity in Directory(
          normalized,
        ).list(followLinks: false)) {
          if (entity is File &&
              p.extension(entity.path).toLowerCase() == '.lrc') {
            final filePath = p.normalize(entity.absolute.path);
            files[filePath] = (
              name: p.basename(filePath),
              filePath: filePath,
              safUri: null,
            );
          } else if (recursive && entity is Directory) {
            await visit(entity.path);
          }
        }
      } on FileSystemException {
        // Missing/inaccessible folders do not hide other searchable folders.
      }
    }

    for (final directory in directories) {
      await visit(directory);
    }
    final storage = safStorage;
    if (storage != null) {
      final roots = directories
          .map((dir) => p.normalize(p.absolute(dir)))
          .toSet();
      for (final directory in roots) {
        final entries = await storage.listLyrics(
          directory,
          recursive: recursive,
        );
        for (final entry in entries) {
          final path = p.normalize(entry.virtualPath);
          files[path] = (
            name: entry.name,
            filePath: files[path]?.filePath,
            safUri: entry.uri,
          );
        }
      }
    }
    return files;
  }
}

typedef _LyricCandidate = ({String name, String? filePath, String? safUri});
