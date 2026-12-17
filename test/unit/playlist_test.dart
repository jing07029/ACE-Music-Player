import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ace_music_player/core/utils/library_query.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/library_sort.dart';
import 'package:ace_music_player/domain/models/playlist.dart';
import 'package:ace_music_player/domain/models/track.dart';
import 'package:ace_music_player/domain/repositories/playlist_repository.dart';
import 'package:ace_music_player/data/storage/playlist_repository_impl.dart';
import 'package:ace_music_player/data/storage/local_json_store.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/playlist_provider.dart';

import '../support/playback_fakes.dart';
import '../widget/app_smoke_test.dart' show MemoryLibraryRepository;
import 'track_model_test.dart' show sampleTrack;

class MemoryPlaylistRepository implements PlaylistRepository {
  List<Playlist> playlists = [];
  int active = 0;
  int maxActive = 0;
  bool fail = false;
  Completer<List<Playlist>>? loading;
  @override
  Future<List<Playlist>> loadPlaylists() async =>
      loading == null ? List.of(playlists) : loading!.future;
  @override
  Future<void> savePlaylists(List<Playlist> value) async {
    active++;
    if (active > maxActive) maxActive = active;
    try {
      await Future<void>.delayed(Duration.zero);
      if (fail) throw StateError('disk full');
      playlists = List.of(value);
    } finally {
      active--;
    }
  }
}

void main() {
  test('immutable deduplicated playlist JSON and tolerant defaults', () {
    final playlist = Playlist(id: '一', name: '中文歌单', trackIds: ['b', 'a', 'b']);
    expect(playlist.trackIds, ['b', 'a']);
    expect(() => playlist.trackIds.add('c'), throwsUnsupportedError);
    final restored = Playlist.fromJson(
      jsonDecode(jsonEncode(playlist.toJson())),
    );
    expect(restored, playlist);
    expect(restored.hashCode, playlist.hashCode);
    expect(Playlist.fromJson({}).sortConfig, LibrarySortConfig.defaults);
    expect(
      Playlist.fromJson({
        'trackIds': [1, 'a', null, 'a'],
      }).trackIds,
      ['a'],
    );
    expect(playlist.copyWith(name: '新名字'), isNot(playlist));
  });
  test(
    'manual and all six ascending / descending track sorts filter missing IDs',
    () {
      final a = sampleTrack(
        id: 'a',
        title: 'Alpha',
        folder: 'Z',
      ).copyWith(artist: 'Z', album: 'B', durationMs: 400, lastModifiedMs: 900);
      final b = sampleTrack(
        id: 'b',
        title: 'Beta',
        folder: 'A',
      ).copyWith(artist: 'A', album: 'A', durationMs: 200, lastModifiedMs: 100);
      final tracks = {a.id: a, b.id: b};
      final playlist = Playlist(
        id: 'p',
        name: 'p',
        trackIds: ['a', 'missing', 'b'],
      );
      expect(resolvePlaylistTracks(playlist, tracks), [a, b]);
      for (final field in LibrarySortField.values) {
        for (final ascending in [true, false]) {
          final config = LibrarySortConfig(field: field, ascending: ascending);
          final resolved = resolvePlaylistTracks(
            playlist.copyWith(useCustomOrder: false, sortConfig: config),
            tracks,
          );
          expect(resolved, filterAndSortTracks([a, b], sort: config));
          expect(
            resolved.first.id,
            field == LibrarySortField.title
                ? (ascending ? 'a' : 'b')
                : (ascending ? 'b' : 'a'),
          );
        }
      }
    },
  );
  test('playlist list sorts are stable and do not mutate input', () {
    final a = Playlist(
      id: 'a',
      name: 'Z',
      createdAtMs: 1,
      updatedAtMs: 4,
      trackIds: ['a'],
    );
    final b = Playlist(
      id: 'b',
      name: 'A',
      createdAtMs: 2,
      updatedAtMs: 3,
      trackIds: ['a', 'b'],
    );
    final input = [a, b];
    for (final field in PlaylistListSortField.values) {
      expect(
        sortPlaylists(input, field, ascending: true).first,
        [
              PlaylistListSortField.createdAt,
              PlaylistListSortField.trackCount,
            ].contains(field)
            ? a
            : b,
      );
      expect(
        sortPlaylists(input, field).first,
        [
              PlaylistListSortField.createdAt,
              PlaylistListSortField.trackCount,
            ].contains(field)
            ? b
            : a,
      );
    }
    expect(input, [a, b]);
    expect(
      sortPlaylists([
        a,
        a.copyWith(name: 'same'),
      ], PlaylistListSortField.updatedAt).first,
      a,
    );
  });
  test(
    'atomic repository round trip in a Chinese path and corrupt read errors',
    () async {
      final directory = await Directory.systemTemp.createTemp('ace-playlist-');
      addTearDown(() => directory.delete(recursive: true));
      final nested = Directory(p.join(directory.path, '中文歌单'));
      final repo = PlaylistRepositoryImpl(directory: nested);
      expect(await repo.loadPlaylists(), isEmpty);
      final a = Playlist(id: 'a', name: '晴天');
      final b = Playlist(id: 'b', name: '夜曲');
      await Future.wait([
        repo.savePlaylists([a]),
        repo.savePlaylists([a, b]),
      ]);
      expect(await PlaylistRepositoryImpl(directory: nested).loadPlaylists(), [
        a,
        b,
      ]);
      final file = File(p.join(nested.path, 'playlists.json'));
      expect(jsonDecode(await file.readAsString())['schemaVersion'], 1);
      await file.writeAsString('{broken');
      await expectLater(
        repo.loadPlaylists(),
        throwsA(isA<LocalJsonReadException>()),
      );
      await file.writeAsString('{"playlists": {}}');
      await expectLater(
        repo.loadPlaylists(),
        throwsA(isA<LocalJsonReadException>()),
      );
    },
  );
  test('notifier CRUD, serial load/save, sorting, visible reordering and offline preservation', () async {
    final repo = MemoryPlaylistRepository()
      ..loading = Completer<List<Playlist>>();
    final a = sampleTrack(id: 'a', title: 'Alpha');
    final b = sampleTrack(id: 'b', title: 'Beta');
    final c = sampleTrack(id: 'c', title: 'Charlie');
    final container = ProviderContainer(
      overrides: [
        playlistRepositoryProvider.overrideWithValue(repo),
        libraryRepositoryProvider.overrideWithValue(
          MemoryLibraryRepository(LibraryIndex(tracks: [a, b, c])),
        ),
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      ],
    );
    addTearDown(container.dispose);
    container.read(libraryProvider);
    final n = container.read(playlistProvider.notifier);
    final creation = n.createPlaylist(
      '  收藏  ',
      initialTrackIds: ['c', 'offline', 'a', 'c'],
    );
    repo.loading!.complete([]);
    final playlist = await creation;
    await Future<void>.delayed(Duration.zero);
    expect(playlist.name, '收藏');
    expect(container.read(playlistProvider).selectedPlaylistId, playlist.id);
    Playlist current() => container.read(playlistProvider).playlists.first;
    await Future.wait([
      n.addTracksToPlaylist(playlist.id, ['a', 'b']),
      n.renamePlaylist(playlist.id, '最爱'),
    ]);
    expect(repo.maxActive, 1);
    expect(current().trackIds, ['c', 'offline', 'a', 'b']);
    await n.movePlaylistTrack(playlist.id, 'b', -1);
    expect(current().trackIds, ['c', 'offline', 'b', 'a']);
    await n.movePlaylistTrack(playlist.id, 'c', 1);
    expect(current().trackIds, ['b', 'offline', 'c', 'a']);
    await n.reorderPlaylistTrack(playlist.id, 0, 3);
    expect(current().trackIds, ['c', 'offline', 'a', 'b']);
    await n.setPlaylistSortField(playlist.id, LibrarySortField.title);
    expect(current().useCustomOrder, false);
    await n.togglePlaylistSortDirection(playlist.id);
    expect(current().sortConfig.ascending, false);
    await n.applyCurrentSortAsCustomOrder(playlist.id, <String, Track>{
      'a': a,
      'b': b,
      'c': c,
    });
    expect(current().trackIds, ['c', 'offline', 'b', 'a']);
    expect(current().useCustomOrder, true);
    await n.togglePlaylistSortDirection(playlist.id);
    expect(current().useCustomOrder, false);
    await n.setPlaylistUseCustomOrder(playlist.id, true);
    await n.removeTrackFromPlaylist(playlist.id, 'b');
    expect(current().trackIds, ['c', 'offline', 'a']);
    await expectLater(n.renamePlaylist(playlist.id, '  '), throwsArgumentError);
    await n.renamePlaylist(playlist.id, '恢复');
    expect(current().name, '恢复');
    n.setListSort(PlaylistListSortField.name, ascending: true);
    expect(container.read(playlistProvider).listSortAscending, true);
    n.selectPlaylist(null);
    expect(container.read(playlistProvider).selectedPlaylistId, null);
    n.selectPlaylist(playlist.id);
    expect(repo.playlists, container.read(playlistProvider).playlists);
    await n.deletePlaylist(playlist.id);
    expect(repo.playlists, isEmpty);
    expect(container.read(playlistProvider).selectedPlaylistId, null);
  });
  test(
    'save failure is visible and does not poison following operations',
    () async {
      final repo = MemoryPlaylistRepository()..fail = true;
      final container = ProviderContainer(
        overrides: [playlistRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      final n = container.read(playlistProvider.notifier);
      await expectLater(n.createPlaylist('one'), throwsStateError);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playlistProvider).errorMessage,
        contains('disk full'),
      );
      repo.fail = false;
      await n.createPlaylist('two');
      expect(repo.playlists.length, 2);
    },
  );
}
