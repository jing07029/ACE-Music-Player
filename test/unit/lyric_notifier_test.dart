import 'dart:async';
import 'dart:io';

import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/lyric_document.dart';
import 'package:ace_music_player/domain/models/lyric_line.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/lyric_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/playback_fakes.dart';
import '../widget/app_smoke_test.dart' show MemoryLibraryRepository;
import 'track_model_test.dart' show sampleTrack;

final bilingualDocument = LyricDocument(
  lines: const [
    LyricLine(timestampMs: 1000, text: '第一句', translation: 'First line'),
    LyricLine(timestampMs: 5000, text: '第二句', translation: 'Second line'),
  ],
  offsetMs: 200,
  isSynced: true,
);

Future<void> flushLyrics() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late ProviderContainer container;
  late FakeLyricRepository lyrics;
  late MemoryLibraryRepository library;
  late FakeAudioPlayerService audio;
  setUp(() async {
    lyrics = FakeLyricRepository()..document = bilingualDocument;
    audio = FakeAudioPlayerService();
    library = MemoryLibraryRepository(
      LibraryIndex(
        autoDetectedLyricDirs: ['/lyrics'],
        tracks: [
          sampleTrack(id: 'a'),
          sampleTrack(id: 'b'),
        ],
      ),
    );
    container = ProviderContainer(
      overrides: [
        libraryRepositoryProvider.overrideWithValue(library),
        lyricRepositoryProvider.overrideWithValue(lyrics),
        audioPlayerServiceProvider.overrideWithValue(audio),
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      ],
    );
    container.read(lyricProvider);
    await flushLyrics();
  });
  tearDown(() async {
    container.dispose();
    await audio.dispose();
  });

  test(
    'switch resolves with auto directories and rejects stale completion',
    () async {
      final old = Completer<LyricDocument?>();
      lyrics.resolve = (track) =>
          track.id == 'a' ? old.future : Future.value(bilingualDocument);
      final player = container.read(playbackProvider.notifier);
      await player.playTrack(library.index.tracks.first);
      await player.playTrack(library.index.tracks.last);
      await flushLyrics();
      old.complete(null);
      await flushLyrics();
      expect(container.read(lyricProvider).trackId, 'b');
      expect(container.read(lyricProvider).document, same(bilingualDocument));
      expect(lyrics.calls.last.$2, ['/lyrics']);
      library.index = library.index.copyWith(autoDetectedLyricDirs: ['/new']);
      await container.read(libraryProvider.notifier).rescanAll();
      await flushLyrics();
      expect(lyrics.calls.last.$2, ['/new']);
    },
  );
  test(
    'bind persists, clears to automatic matching and reports read errors',
    () async {
      await container
          .read(playbackProvider.notifier)
          .playTrack(library.index.tracks.first);
      await flushLyrics();
      final notifier = container.read(lyricProvider.notifier);
      await notifier.importAndBindLyric('/中文.lrc');
      await flushLyrics();
      expect(library.index.tracks.first.customLyricPath, '/中文.lrc');
      expect(
        container.read(lyricProvider).document!.sourceType,
        LyricSourceType.customBound,
      );
      await notifier.clearCustomLyric();
      await flushLyrics();
      expect(library.index.tracks.first.customLyricPath, isNull);
      expect(lyrics.calls.last.$1.customLyricPath, isNull);
      lyrics.loadError = const FileSystemException('unreadable');
      await notifier.importAndBindLyric('/missing.lrc');
      expect(container.read(lyricProvider).errorMessage, contains('歌词加载失败'));
      expect(library.index.tracks.first.customLyricPath, isNull);
    },
  );

  test(
    'a removed target is rejected without changing the current track',
    () async {
      final player = container.read(playbackProvider.notifier);
      final current = library.index.tracks.last;
      await player.playTrack(current);
      library.index = library.index.copyWith(tracks: [current]);
      await container.read(libraryProvider.notifier).rescanAll();
      await flushLyrics();

      final notifier = container.read(lyricProvider.notifier);
      await notifier.importAndBindLyric('/原曲.lrc', targetTrackId: 'a');
      expect(
        library.index.tracks.single.customLyricPath,
        current.customLyricPath,
      );
      final state = container.read(lyricProvider);
      expect(state.trackId, current.id);
      expect(state.document, same(bilingualDocument));
      expect(state.errorMessage, contains('目标曲目已从曲库移除'));
    },
  );
  test('loads, saves and removes directories and resolves again', () async {
    await container
        .read(playbackProvider.notifier)
        .playTrack(library.index.tracks.first);
    final directory = await Directory.systemTemp.createTemp('lyrics');
    addTearDown(() => directory.delete());
    final notifier = container.read(lyricProvider.notifier);
    await notifier.addLyricDirectory(directory.path);
    expect(lyrics.directories, [directory.path]);
    final count = lyrics.calls.length;
    await notifier.removeLyricDirectory(directory.path);
    expect(lyrics.directories, isEmpty);
    expect(lyrics.calls.length, greaterThan(count));
  });
  test('startup restores persisted lyric directories', () async {
    lyrics.directories = ['/saved-lyrics'];
    container.invalidate(lyricProvider);
    container.read(lyricProvider);
    await flushLyrics();
    expect(container.read(lyricProvider).lyricDirectories, ['/saved-lyrics']);
  });
}
