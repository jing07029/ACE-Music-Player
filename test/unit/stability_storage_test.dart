import 'dart:io';

import 'package:ace_music_player/data/scanner/cover_cache_manager.dart';
import 'package:ace_music_player/data/storage/library_repository_impl.dart';
import 'package:ace_music_player/data/storage/local_json_store.dart';
import 'package:ace_music_player/data/storage/playlist_repository_impl.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/playlist.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/playlist_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/playback_fakes.dart';
import 'track_model_test.dart' show sampleTrack;

void main() {
  late Directory directory;
  late LocalJsonStore libraryStore, playlistStore;
  late LibraryRepositoryImpl library;
  late PlaylistRepositoryImpl playlists;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ace-storage-');
    libraryStore = LocalJsonStore(p.join(directory.path, 'library_index.json'));
    playlistStore = LocalJsonStore(p.join(directory.path, 'playlists.json'));
    library = LibraryRepositoryImpl(directory: directory);
    playlists = PlaylistRepositoryImpl(directory: directory);
  });

  tearDown(() => directory.delete(recursive: true));

  ProviderContainer container() => ProviderContainer.test(
    overrides: [
      libraryRepositoryProvider.overrideWithValue(library),
      playlistRepositoryProvider.overrideWithValue(playlists),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
    ],
  );

  test(
    'missing stores are empty and unreadable paths raise I/O errors',
    () async {
      expect(await libraryStore.read(), isNull);
      expect(await playlists.loadPlaylists(), isEmpty);
      expect((await library.loadIndex()).tracks, isEmpty);
      for (final store in [libraryStore, playlistStore]) {
        await Directory(store.filePath).create();
        await expectLater(
          store.read(),
          throwsA(
            isA<LocalJsonReadException>()
                .having((error) => error.filePath, 'path', store.filePath)
                .having(
                  (error) => error.cause,
                  'cause',
                  isA<FileSystemException>(),
                ),
          ),
        );
      }
    },
  );

  for (final original in ['{坏数据', '[]', '{}', '{"playlists":[null]}']) {
    test(
      'failed loads preserve original bytes and retry restores writes ($original)',
      () async {
        final playlistFile = File(playlistStore.filePath);
        final libraryFile = File(libraryStore.filePath);
        await playlistFile.writeAsString(original);
        await libraryFile.writeAsString(original);
        final c = container();
        final playlistNotifier = c.read(playlistProvider.notifier);
        final libraryNotifier = c.read(libraryProvider.notifier);
        await Future.wait([
          playlistNotifier.retryLoad(),
          libraryNotifier.retryLoad(),
        ]);
        expect(c.read(playlistProvider).loadFailed, true);
        expect(c.read(libraryProvider).loadFailed, true);
        await expectLater(
          playlistNotifier.createPlaylist('新歌单'),
          throwsStateError,
        );
        await libraryNotifier.addDirectories([directory.path]);
        await libraryNotifier.rescanAll();
        await expectLater(
          libraryNotifier.updateTrackCustomLyric('track', '歌词.lrc'),
          throwsStateError,
        );
        expect(await playlistFile.readAsString(), original);
        expect(await libraryFile.readAsString(), original);

        final track = sampleTrack();
        await libraryStore.write(LibraryIndex(tracks: [track]).toJson());
        await playlists.savePlaylists([Playlist(id: 'old', name: '旧歌单')]);
        await Future.wait([
          playlistNotifier.retryLoad(),
          libraryNotifier.retryLoad(),
        ]);
        expect(c.read(playlistProvider).loadFailed, false);
        expect(c.read(libraryProvider).loadFailed, false);
        await playlistNotifier.createPlaylist('新歌单');
        await libraryNotifier.updateTrackCustomLyric(track.id, '歌词.lrc');
        expect((await playlists.loadPlaylists()).map((p) => p.name), [
          '旧歌单',
          '新歌单',
        ]);
        expect(
          (await library.loadIndex()).tracks.single.customLyricPath,
          '歌词.lrc',
        );
      },
    );
  }

  test(
    'concurrent JSON writes leave one complete result and no temps',
    () async {
      final values = List.generate(
        12,
        (i) => {'revision': i, 'value': '第$i版' * 256},
      );
      await Future.wait([
        for (final value in values)
          LocalJsonStore(libraryStore.filePath).write(value),
      ]);
      final saved = (await libraryStore.read())!;
      expect(saved, values[saved['revision'] as int]);
      expect(await directory.list().map((entry) => entry.path).toList(), [
        libraryStore.filePath,
      ]);
    },
  );

  test(
    'failed file deletion keeps the track selected and reports its name',
    () async {
      final blockedPath = p.join(directory.path, '占用.flac');
      await Directory(blockedPath).create();
      final deletedPath = p.join(directory.path, '可删除.flac');
      await File(deletedPath).writeAsString('audio');
      final blocked = sampleTrack().copyWith(
        id: 'blocked',
        filePath: blockedPath,
      );
      final deleted = sampleTrack().copyWith(
        id: 'deleted',
        filePath: deletedPath,
      );
      final missing = sampleTrack().copyWith(
        id: 'missing',
        filePath: p.join(directory.path, '缺失.flac'),
      );
      await libraryStore.write(
        LibraryIndex(tracks: [blocked, deleted, missing]).toJson(),
      );
      final c = container();
      final notifier = c.read(libraryProvider.notifier);
      await notifier.retryLoad();
      notifier.toggleSelectionMode(true);
      notifier.selectAllTracks([blocked.id, deleted.id, missing.id]);

      await notifier.removeSelectedTracks(deleteFiles: true);

      final state = c.read(libraryProvider);
      expect(state.errorMessage, allOf(contains('1 项'), contains('占用.flac')));
      expect(state.selectedTrackIds, {blocked.id});
      expect(library.deletionErrors.keys, [blockedPath]);
      final saved = await library.loadIndex();
      expect(saved.tracks.map((track) => track.id), [blocked.id]);
      expect(saved.excludedFilePaths, isEmpty);
      expect(await File(deletedPath).exists(), false);
    },
  );

  test(
    'cover cache repairs a zero-byte entry under concurrent writes',
    () async {
      final manager = CoverCacheManager(directory.path);
      final bytes = [1, 2, 3, 4];
      final path = await manager.cache(bytes);
      await File(path).writeAsBytes([]);
      final results = await Future.wait([
        manager.cache(bytes),
        manager.cache(bytes),
      ]);
      expect(results, [path, path]);
      expect(await File(path).readAsBytes(), bytes);
      expect(
        await Directory(p.dirname(path))
            .list()
            .map((entry) => entry.path)
            .toList(),
        [path],
      );
    },
  );
}
