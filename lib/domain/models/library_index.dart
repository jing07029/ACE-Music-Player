import 'track.dart';

class LibraryIndex {
  LibraryIndex({
    List<String> rootDirectories = const [],
    List<String> autoDetectedLyricDirs = const [],
    List<Track> tracks = const [],
    this.updatedAtMs = 0,
  }) : rootDirectories = List.unmodifiable(rootDirectories),
       autoDetectedLyricDirs = List.unmodifiable(autoDetectedLyricDirs),
       tracks = List.unmodifiable(tracks);
  final List<String> rootDirectories;
  final List<String> autoDetectedLyricDirs;
  final List<Track> tracks;
  final int updatedAtMs;
  LibraryIndex copyWith({
    List<String>? rootDirectories,
    List<String>? autoDetectedLyricDirs,
    List<Track>? tracks,
    int? updatedAtMs,
  }) => LibraryIndex(
    rootDirectories: rootDirectories ?? this.rootDirectories,
    autoDetectedLyricDirs: autoDetectedLyricDirs ?? this.autoDetectedLyricDirs,
    tracks: tracks ?? this.tracks,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  Map<String, dynamic> toJson() => {
    'rootDirectories': rootDirectories,
    'autoDetectedLyricDirs': autoDetectedLyricDirs,
    'tracks': tracks.map((t) => t.toJson()).toList(),
    'updatedAtMs': updatedAtMs,
  };
  factory LibraryIndex.fromJson(Map<String, dynamic> json) => LibraryIndex(
    rootDirectories: (json['rootDirectories'] as List).cast<String>(),
    autoDetectedLyricDirs: (json['autoDetectedLyricDirs'] as List)
        .cast<String>(),
    tracks: (json['tracks'] as List)
        .map((t) => Track.fromJson(Map<String, dynamic>.from(t as Map)))
        .toList(),
    updatedAtMs: json['updatedAtMs'] as int,
  );
}
