import '../../core/utils/library_query.dart';
import 'library_sort.dart';
import 'track.dart';

enum PlaylistListSortField {
  updatedAt('最近更新'),
  createdAt('创建时间'),
  name('歌单名称'),
  trackCount('曲目数量');

  const PlaylistListSortField(this.displayName);
  final String displayName;
}

class Playlist {
  Playlist({
    required this.id,
    required this.name,
    Iterable<String> trackIds = const [],
    this.createdAtMs = 0,
    this.updatedAtMs = 0,
    this.useCustomOrder = true,
    this.sortConfig = LibrarySortConfig.defaults,
  }) : trackIds = List.unmodifiable(trackIds.toSet());
  final String id, name;
  final List<String> trackIds;
  final int createdAtMs, updatedAtMs;
  final bool useCustomOrder;
  final LibrarySortConfig sortConfig;
  Playlist copyWith({
    String? name,
    Iterable<String>? trackIds,
    int? updatedAtMs,
    bool? useCustomOrder,
    LibrarySortConfig? sortConfig,
  }) => Playlist(
    id: id,
    name: name ?? this.name,
    trackIds: trackIds ?? this.trackIds,
    createdAtMs: createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    useCustomOrder: useCustomOrder ?? this.useCustomOrder,
    sortConfig: sortConfig ?? this.sortConfig,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'trackIds': trackIds,
    'createdAtMs': createdAtMs,
    'updatedAtMs': updatedAtMs,
    'useCustomOrder': useCustomOrder,
    'sortConfig': sortConfig.toJson(),
  };
  factory Playlist.fromJson(Map<String, dynamic> json) => Playlist(
    id: json['id'] is String ? json['id'] : '',
    name: json['name'] is String ? json['name'] : '未命名歌单',
    trackIds: json['trackIds'] is List
        ? (json['trackIds'] as List).whereType<String>()
        : const [],
    createdAtMs: json['createdAtMs'] is num
        ? (json['createdAtMs'] as num).toInt()
        : 0,
    updatedAtMs: json['updatedAtMs'] is num
        ? (json['updatedAtMs'] as num).toInt()
        : 0,
    useCustomOrder: json['useCustomOrder'] is bool
        ? json['useCustomOrder']
        : true,
    sortConfig: json['sortConfig'] is Map<String, dynamic>
        ? LibrarySortConfig.fromJson(json['sortConfig'])
        : LibrarySortConfig.defaults,
  );
  @override
  bool operator ==(Object other) =>
      other is Playlist &&
      id == other.id &&
      name == other.name &&
      createdAtMs == other.createdAtMs &&
      updatedAtMs == other.updatedAtMs &&
      useCustomOrder == other.useCustomOrder &&
      sortConfig == other.sortConfig &&
      trackIds.length == other.trackIds.length &&
      List.generate(
        trackIds.length,
        (i) => trackIds[i] == other.trackIds[i],
      ).every((v) => v);
  @override
  int get hashCode => Object.hash(
    id,
    name,
    createdAtMs,
    updatedAtMs,
    useCustomOrder,
    sortConfig,
    Object.hashAll(trackIds),
  );
}

List<Track> resolvePlaylistTracks(
  Playlist playlist,
  Map<String, Track> tracksById,
) {
  final tracks = [
    for (final id in playlist.trackIds)
      if (tracksById[id] != null) tracksById[id]!,
  ];
  return playlist.useCustomOrder
      ? tracks
      : filterAndSortTracks(tracks, sort: playlist.sortConfig);
}

List<Playlist> sortPlaylists(
  List<Playlist> playlists,
  PlaylistListSortField field, {
  bool ascending = false,
}) {
  final indexed = playlists.indexed.toList();
  indexed.sort((a, b) {
    final comparison = switch (field) {
      PlaylistListSortField.updatedAt => a.$2.updatedAtMs.compareTo(
        b.$2.updatedAtMs,
      ),
      PlaylistListSortField.createdAt => a.$2.createdAtMs.compareTo(
        b.$2.createdAtMs,
      ),
      PlaylistListSortField.name => a.$2.name.toLowerCase().compareTo(
        b.$2.name.toLowerCase(),
      ),
      PlaylistListSortField.trackCount => a.$2.trackIds.length.compareTo(
        b.$2.trackIds.length,
      ),
    };
    return comparison == 0
        ? a.$1.compareTo(b.$1)
        : (ascending ? comparison : -comparison);
  });
  return indexed.map((e) => e.$2).toList();
}
