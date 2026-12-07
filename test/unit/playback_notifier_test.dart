import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
