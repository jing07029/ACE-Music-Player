import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:async';

import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/playback_mode.dart';
import 'package:ace_music_player/domain/models/playback_preferences.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';

import '../support/playback_fakes.dart';
import '../widget/app_smoke_test.dart' show MemoryLibraryRepository;
import 'track_model_test.dart' show sampleTrack;

Future<void> flush() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late ProviderContainer container;
  late FakeAudioPlayerService audio;
  late FakeSettingsRepository settings;
  late MemoryLibraryRepository library;
  final tracks = [sampleTrack(), sampleTrack(id: 'two', title: '第二首')];
  setUp(() {
    audio = FakeAudioPlayerService();
    settings = FakeSettingsRepository();
    library = MemoryLibraryRepository(LibraryIndex(tracks: tracks));
    container = ProviderContainer(
      overrides: [
        audioPlayerServiceProvider.overrideWithValue(audio),
        settingsRepositoryProvider.overrideWithValue(settings),
        libraryRepositoryProvider.overrideWithValue(library),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    await audio.dispose();
  });
  test(
    'startup restores preferences silently and opens only on play',
    () async {
      settings.preferences = PlaybackPreferences(
        lastTrackId: 'two',
        volume: 0.3,
        isMuted: true,
        mode: PlaybackMode.shuffle,
      );
      container.read(playbackProvider);
      await flush();
      expect(container.read(playbackProvider).currentTrack!.id, 'two');
      expect(container.read(playbackProvider).mode, PlaybackMode.shuffle);
      expect(audio.opened, isEmpty);
      expect(audio.volume, 0);
      await container.read(playbackProvider.notifier).togglePlayPause();
      expect(audio.opened, [tracks.last.filePath]);
      await container.read(playbackProvider.notifier).toggleMute();
      expect(audio.volume, 0.3);
    },
  );
  test('play pause navigation seek volume mute and mode persist', () async {
    final notifier = container.read(playbackProvider.notifier);
    await flush();
    await notifier.togglePlayPause();
    expect(audio.opened.last, tracks.first.filePath);
    await notifier.togglePlayPause();
    expect(audio.isPlaying, false);
    await notifier.togglePlayPause();
    expect(audio.isPlaying, true);
    await notifier.next();
    expect(settings.preferences.lastTrackId, 'two');
    await notifier.previous();
    expect(settings.preferences.lastTrackId, 'one');
    await notifier.seek(const Duration(days: 1));
    expect(audio.sought!.inMilliseconds, tracks.first.durationMs);
    await notifier.seek(const Duration(seconds: -1));
    expect(audio.sought, Duration.zero);
    await notifier.setVolume(0.4);
    await notifier.toggleMute();
    expect(audio.volume, 0);
    expect(settings.preferences.isMuted, true);
    await notifier.toggleMute();
    expect(audio.volume, 0.4);
    await notifier.setVolume(0);
    await notifier.toggleMute();
    await notifier.toggleMute();
    expect(audio.volume, 0.4);
    await notifier.setVolume(2);
    expect(audio.volume, 1);
    for (final mode in [
      PlaybackMode.repeatOne,
      PlaybackMode.shuffle,
      PlaybackMode.sequence,
      PlaybackMode.repeatAll,
    ]) {
      await notifier.cycleMode();
      expect(settings.preferences.mode, mode);
    }
  });
  test(
    'completion and seek queued for the old track cannot affect the next track',
    () async {
      final notifier = container.read(playbackProvider.notifier);
      final third = sampleTrack(id: 'three', title: '第三首');
      library.index = LibraryIndex(tracks: [...tracks, third]);
      await flush();
      await notifier.playQueue([...tracks, third]);

      final changeTrack = notifier.next();
      audio.completed.add(true);
      final staleSeek = notifier.seek(
        const Duration(seconds: 2),
        expectedTrackId: tracks.first.id,
      );
      await Future.wait([changeTrack, staleSeek]);

      expect(container.read(playbackProvider).currentTrack?.id, 'two');
      expect(audio.sought, isNull);
      audio.completed.add(true);
      await flush();
      expect(container.read(playbackProvider).currentTrack?.id, 'three');
    },
  );

  testWidgets('volume updates immediately, coalesces and saves once', (
    tester,
  ) async {
    final notifier = container.read(playbackProvider.notifier);
    await tester.pump();
    audio.volumeHistory.clear();
    final gate = Completer<void>();
    audio.volumeGate = gate.future;

    final first = notifier.setVolume(0.2);
    final middle = notifier.setVolume(0.45);
    final last = notifier.setVolume(0.7);
    expect(container.read(playbackProvider).volume, 0.7);
    expect(audio.volumeHistory, [0.2]);
    expect(settings.playbackSaves, isEmpty);

    gate.complete();
    await Future.wait([first, middle, last]);
    expect(audio.volumeHistory, [0.2, 0.7]);
    expect(audio.volume, 0.7);
    await tester.pump(const Duration(milliseconds: 299));
    expect(settings.playbackSaves, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(settings.playbackSaves.single.volume, 0.7);
  });
  testWidgets('mute step starts at silence and clamps both bounds', (
    tester,
  ) async {
    final notifier = container.read(playbackProvider.notifier);
    await tester.pump();
    await notifier.toggleMute();
    await notifier.adjustVolume(-0.04);
    expect(container.read(playbackProvider).isMuted, true);
    await notifier.adjustVolume(0.04);
    expect(container.read(playbackProvider).isMuted, false);
    expect(audio.volume, 0.04);
    await notifier.adjustVolume(2);
    expect(audio.volume, 1);
    await notifier.adjustVolume(-2);
    expect(audio.volume, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(settings.preferences.volume, 0);
  });
  testWidgets('disposal flushes a pending volume save', (tester) async {
    final scope = ProviderContainer(
      overrides: [
        audioPlayerServiceProvider.overrideWithValue(audio),
        settingsRepositoryProvider.overrideWithValue(settings),
        libraryRepositoryProvider.overrideWithValue(library),
      ],
    );
    final notifier = scope.read(playbackProvider.notifier);
    await tester.pump();
    await notifier.setVolume(0.62);
    expect(settings.playbackSaves, isEmpty);
    scope.dispose();
    await tester.pump();
    expect(settings.playbackSaves.single.volume, 0.62);
  });
  test(
    'completed events repeat single, stop sequence and wrap repeat all',
    () async {
      final notifier = container.read(playbackProvider.notifier);
      await flush();
      await notifier.playTrack(tracks.last, queue: tracks);
      await notifier.cycleMode();
      audio.completed.add(true);
      await flush();
      expect(audio.sought, Duration.zero);
      expect(audio.isPlaying, true);
      expect(audio.opened, hasLength(1));
      await notifier.cycleMode();
      await notifier.cycleMode();
      audio.completed.add(true);
      await flush();
      expect(audio.isPlaying, false);
      expect(audio.opened, hasLength(1));
      await notifier.cycleMode();
      audio.completed.add(true);
      await flush();
      expect(audio.opened.last, tracks.first.filePath);
      audio.completed.add(false);
      await flush();
      expect(audio.opened, hasLength(2));
    },
  );
  test(
    'missing files and stream errors report then recover on successful play',
    () async {
      final notifier = container.read(playbackProvider.notifier);
      await flush();
      audio.fail = true;
      await notifier.playTrack(tracks.first);
      expect(container.read(playbackProvider).errorMessage, contains('播放失败'));
      audio.fail = false;
      await notifier.togglePlayPause();
      expect(container.read(playbackProvider).errorMessage, isNull);
      audio.errors.add('decode failed');
      expect(
        container.read(playbackProvider).errorMessage,
        contains('decode failed'),
      );
      await notifier.playTrack(tracks.last);
      expect(container.read(playbackProvider).errorMessage, isNull);
    },
  );
  test(
    'library rescan refreshes current metadata and removal stops audio',
    () async {
      final notifier = container.read(playbackProvider.notifier);
      await flush();
      await notifier.playTrack(tracks.first, queue: tracks);
      library.index = LibraryIndex(
        tracks: [
          tracks.first.copyWith(title: '刷新'),
          tracks.last,
        ],
      );
      await container.read(libraryProvider.notifier).rescanAll();
      await flush();
      expect(container.read(playbackProvider).currentTrack!.title, '刷新');
      library.index = LibraryIndex(tracks: [tracks.last]);
      await container.read(libraryProvider.notifier).rescanAll();
      await flush();
      expect(audio.isPlaying, false);
      await notifier.togglePlayPause();
      expect(audio.opened.last, tracks.last.filePath);
    },
  );
}
