import 'track.dart';

class LibraryIndex {
  LibraryIndex({
    List<String> rootDirectories = const [],
    List<String> autoDetectedLyricDirs = const [],
    List<Track> tracks = const [],
    List<String> excludedFilePaths = const [],
    this.updatedAtMs = 0,
  }) : rootDirectories = List.unmodifiable(rootDirectories),
       autoDetectedLyricDirs = List.unmodifiable(autoDetectedLyricDirs),
       excludedFilePaths = List.unmodifiable(excludedFilePaths),
       tracks = List.unmodifiable(tracks);
  final List<String> rootDirectories;
  final List<String> autoDetectedLyricDirs;
  final List<Track> tracks;
  final List<String> excludedFilePaths;
  final int updatedAtMs;
  LibraryIndex copyWith({
    List<String>? rootDirectories,
    List<String>? autoDetectedLyricDirs,
    List<Track>? tracks,
    List<String>? excludedFilePaths,
    int? updatedAtMs,
  }) => LibraryIndex(
    rootDirectories: rootDirectories ?? this.rootDirectories,
    autoDetectedLyricDirs: autoDetectedLyricDirs ?? this.autoDetectedLyricDirs,
    tracks: tracks ?? this.tracks,
    excludedFilePaths: excludedFilePaths ?? this.excludedFilePaths,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  Map<String, dynamic> toJson() => {
    'excludedFilePaths': excludedFilePaths,
    'rootDirectories': rootDirectories,
    'autoDetectedLyricDirs': autoDetectedLyricDirs,
    'tracks': tracks.map((t) => t.toJson()).toList(),
    'updatedAtMs': updatedAtMs,
  };
  factory LibraryIndex.fromJson(Map<String, dynamic> json) => LibraryIndex(
    excludedFilePaths: (json['excludedFilePaths'] as List? ?? const [])
        .cast<String>(),
    rootDirectories: (json['rootDirectories'] as List).cast<String>(),
    autoDetectedLyricDirs: (json['autoDetectedLyricDirs'] as List)
        .cast<String>(),
    tracks: (json['tracks'] as List)
        .map((t) => Track.fromJson(Map<String, dynamic>.from(t as Map)))
        .toList(),
    updatedAtMs: json['updatedAtMs'] as int,
  );
}
