import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/storage/playlist_repository_impl.dart';
import '../../domain/models/playlist.dart';
import '../../domain/models/library_sort.dart';
import '../../domain/models/track.dart';
import '../../domain/repositories/playlist_repository.dart';
import 'library_provider.dart';

final playlistRepositoryProvider = Provider<PlaylistRepository>(
  (ref) => PlaylistRepositoryImpl(),
);
final playlistProvider = NotifierProvider<PlaylistNotifier, PlaylistState>(
  PlaylistNotifier.new,
);
const _unset = Object();
const _loadAdvice = '已保留原歌单文件，请先重试加载';

class PlaylistState {
  PlaylistState({
    List<Playlist> playlists = const [],
    this.selectedPlaylistId,
    this.listSortField = PlaylistListSortField.updatedAt,
    this.listSortAscending = false,
    this.isLoading = true,
    this.loadFailed = false,
    this.errorMessage,
  }) : playlists = List.unmodifiable(playlists);
  final List<Playlist> playlists;
  final String? selectedPlaylistId, errorMessage;
  final PlaylistListSortField listSortField;
  final bool listSortAscending, isLoading, loadFailed;
  PlaylistState copyWith({
    List<Playlist>? playlists,
    Object? selectedPlaylistId = _unset,
    PlaylistListSortField? listSortField,
    bool? listSortAscending,
    bool? isLoading,
    bool? loadFailed,
    Object? errorMessage = _unset,
  }) => PlaylistState(
    playlists: playlists ?? this.playlists,
    selectedPlaylistId: identical(selectedPlaylistId, _unset)
        ? this.selectedPlaylistId
        : selectedPlaylistId as String?,
    listSortField: listSortField ?? this.listSortField,
    listSortAscending: listSortAscending ?? this.listSortAscending,
    isLoading: isLoading ?? this.isLoading,
    loadFailed: loadFailed ?? this.loadFailed,
    errorMessage: identical(errorMessage, _unset)
        ? this.errorMessage
        : errorMessage as String?,
  );
}

class PlaylistNotifier extends Notifier<PlaylistState> {
  Future<void> _pending = Future.value();
  late Future<void> _loaded;
  int _sequence = 0;
  @override
  PlaylistState build() {
    final repository = ref.read(playlistRepositoryProvider);
    _loaded = Future.microtask(() => _load(repository));
    return PlaylistState();
  }

  Future<void> _load(PlaylistRepository repository) async {
    try {
      final playlists = await repository.loadPlaylists();
      if (ref.mounted) {
        state = state.copyWith(
          playlists: playlists,
          isLoading: false,
          loadFailed: false,
          errorMessage: null,
        );
      }
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(
          isLoading: false,
          loadFailed: true,
          errorMessage: '加载歌单失败（$error）。$_loadAdvice。',
        );
      }
    }
  }

  Future<void> retryLoad() {
    if (!state.loadFailed || state.isLoading) return _loaded;
    state = state.copyWith(isLoading: true);
    return _loaded = _load(ref.read(playlistRepositoryProvider));
  }

  Future<T> _run<T>(T Function() action) {
    final result = _pending.then((_) async {
      await _loaded;
      if (!ref.mounted) throw StateError('歌单已关闭');
      if (state.loadFailed) throw StateError(_loadAdvice);
      final value = action();
      state = state.copyWith(errorMessage: null);
      await ref.read(playlistRepositoryProvider).savePlaylists(state.playlists);
      return value;
    });
    _pending = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {
        if (ref.mounted && !state.loadFailed) {
          state = state.copyWith(errorMessage: '歌单操作失败：$error');
        }
      },
    );
    return result;
  }

  Playlist _find(String id) => state.playlists.firstWhere((p) => p.id == id);
  void _replace(Playlist playlist) => state = state.copyWith(
    playlists: [
      for (final p in state.playlists) p.id == playlist.id ? playlist : p,
    ],
  );
  Future<void> _update(String id, Playlist Function(Playlist) update) =>
      _run(() {
        final old = _find(id);
        _replace(
          update(old)
              .copyWith(updatedAtMs: DateTime.now().millisecondsSinceEpoch),
        );
      });
  String _name(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('歌单名称不能为空');
    return trimmed;
  }

  Future<Playlist> createPlaylist(
    String name, {
    Iterable<String> initialTrackIds = const [],
  }) {
    final ids = initialTrackIds.toList();
    return _run(() {
      final now = DateTime.now().millisecondsSinceEpoch;
      final playlist = Playlist(
        id: '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}',
        name: _name(name),
        trackIds: ids,
        createdAtMs: now,
        updatedAtMs: now,
      );
      state = state.copyWith(
        playlists: [...state.playlists, playlist],
        selectedPlaylistId: playlist.id,
      );
      return playlist;
    });
  }

  Future<void> renamePlaylist(String id, String name) =>
      _update(id, (p) => p.copyWith(name: _name(name)));
  Future<void> deletePlaylist(String id) => _run(() {
    state = state.copyWith(
      playlists: state.playlists.where((p) => p.id != id).toList(),
      selectedPlaylistId: state.selectedPlaylistId == id
          ? null
          : state.selectedPlaylistId,
    );
  });
  void selectPlaylist(String? id) =>
      state = state.copyWith(selectedPlaylistId: id);
  void setListSort(PlaylistListSortField field, {bool? ascending}) => state =
      state.copyWith(listSortField: field, listSortAscending: ascending);
  Future<void> addTracksToPlaylist(String id, Iterable<String> ids) {
    final snapshot = ids.toList();
    return _update(
      id,
      (p) => p.copyWith(trackIds: [...p.trackIds, ...snapshot]),
    );
  }

  Future<void> removeTrackFromPlaylist(String id, String trackId) => _update(
    id,
    (p) => p.copyWith(trackIds: p.trackIds.where((t) => t != trackId)),
  );
  Future<void> setPlaylistUseCustomOrder(String id, bool custom) =>
      _update(id, (p) => p.copyWith(useCustomOrder: custom));
  Future<void> setPlaylistSortField(String id, LibrarySortField field) =>
      _update(
        id,
        (p) => p.copyWith(
          useCustomOrder: false,
          sortConfig: p.sortConfig.copyWith(field: field),
        ),
      );
  Future<void> togglePlaylistSortDirection(String id) => _update(
    id,
    (p) => p.copyWith(
      useCustomOrder: false,
      sortConfig: p.sortConfig.copyWith(ascending: !p.sortConfig.ascending),
    ),
  );
  Map<String, Track> get _tracks => {
    for (final t in ref.read(libraryProvider).index.tracks) t.id: t,
  };
  // Replace only visible slots, keeping offline IDs in place and in relative order.
  Playlist _withVisibleOrder(Playlist p, List<String> ids) {
    final visible = ids.toSet();
    var index = 0;
    return p.copyWith(
      useCustomOrder: true,
      trackIds: [
        for (final id in p.trackIds) visible.contains(id) ? ids[index++] : id,
      ],
    );
  }

  Future<void> reorderPlaylistTrack(String id, int oldIndex, int newIndex) =>
      _update(id, (p) {
        final ids = resolvePlaylistTracks(p, _tracks).map((t) => t.id).toList();
        if (oldIndex < 0 ||
            oldIndex >= ids.length ||
            newIndex < 0 ||
            newIndex > ids.length) {
          return p;
        }
        if (newIndex > oldIndex) newIndex--;
        ids.insert(newIndex, ids.removeAt(oldIndex));
        return _withVisibleOrder(p, ids);
      });
  Future<void> movePlaylistTrack(String id, String trackId, int delta) =>
      _update(id, (p) {
        final ids = resolvePlaylistTracks(p, _tracks).map((t) => t.id).toList();
        final from = ids.indexOf(trackId);
        final to = from + delta;
        if (from < 0 || to < 0 || to >= ids.length) return p;
        ids.insert(to, ids.removeAt(from));
        return _withVisibleOrder(p, ids);
      });
  Future<void> applyCurrentSortAsCustomOrder(
    String id,
    Map<String, Track> tracksById,
  ) => _update(
    id,
    (p) => _withVisibleOrder(
      p,
      resolvePlaylistTracks(p, tracksById).map((t) => t.id).toList(),
    ),
  );
}
