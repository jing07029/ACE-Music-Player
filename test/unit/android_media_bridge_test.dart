import 'dart:async';

import 'package:ace_music_player/core/platform/android_media_bridge.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/track.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/playback_fakes.dart';
import '../widget/app_smoke_test.dart' show MemoryLibraryRepository;
import 'playback_notifier_test.dart' show flush;
import 'track_model_test.dart' show sampleTrack;

class _MediaBridge implements AndroidMediaBridge {
  final _commands = StreamController<AndroidMediaCommand>.broadcast(sync: true);
  final snapshots =
      <({Track track, bool playing, Duration position, Duration duration})>[];
  int stops = 0;

  @override
  Stream<AndroidMediaCommand> get commandStream => _commands.stream;

  Future<void> send(String action, {int? positionMs}) async {
    _commands.add(AndroidMediaCommand(action, positionMs: positionMs));
    await flush();
  }

  @override
  Future<void> updatePlaybackState({
    required Track track,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
  }) async {
    snapshots.add((
      track: track,
      playing: isPlaying,
      position: position,
      duration: duration,
    ));
  }

  @override
  Future<void> stopService() async {
    stops++;
  }
}

void main() {
  final tracks = [
    sampleTrack().copyWith(filePath: '/Music/第一首.flac'),
    sampleTrack(id: 'two', title: '第二首').copyWith(filePath: '/Music/第二首.flac'),
  ];
  late ProviderContainer scope;
  late FakeAudioPlayerService audio;
  late FakeSettingsRepository settings;
  late _MediaBridge media;

  setUp(() async {
    audio = FakeAudioPlayerService();
    settings = FakeSettingsRepository();
    media = _MediaBridge();
    scope = ProviderContainer(
      overrides: [
        androidMediaBridgeProvider.overrideWithValue(media),
        audioPlayerServiceProvider.overrideWithValue(audio),
        settingsRepositoryProvider.overrideWithValue(settings),
        libraryRepositoryProvider.overrideWithValue(
          MemoryLibraryRepository(LibraryIndex(tracks: tracks)),
        ),
      ],
    );
    scope.read(playbackProvider);
    await flush();
    await scope.read(playbackProvider.notifier).playQueue(tracks);
  });

  tearDown(() async {
    scope.dispose();
    await Future.wait([audio.dispose(), media._commands.close()]);
  });

  test(
    'media controls operate the queue and publish track, duration and position',
    () async {
      expect(media.snapshots.last.track.id, tracks.first.id);
      expect(media.snapshots.last.playing, isTrue);
      await media.send('pause');
      expect(audio.isPlaying, isFalse);
      expect(media.snapshots.last.playing, isFalse);
      await media.send('play');
      expect(audio.isPlaying, isTrue);
      await media.send('togglePlayPause');
      expect(audio.isPlaying, isFalse);
      await media.send('next');
      expect(audio.opened.last, tracks.last.filePath);
      expect(media.snapshots.last.track.id, tracks.last.id);
      await media.send('previous');
      expect(audio.opened.last, tracks.first.filePath);
      expect(media.snapshots.last.track.id, tracks.first.id);

      audio.durations.add(const Duration(minutes: 3));
      expect(media.snapshots.last.duration, const Duration(minutes: 3));
      final beforeTicks = media.snapshots.length;
      audio.positions.add(const Duration(milliseconds: 100));
      audio.positions.add(const Duration(milliseconds: 200));
      expect(media.snapshots, hasLength(beforeTicks));

      await media.send('seek', positionMs: 1200);
      expect(audio.sought, const Duration(milliseconds: 1200));
      expect(media.snapshots.last.position, const Duration(milliseconds: 1200));
      await media.send('stop');
      expect(audio.isPlaying, isFalse);
      expect(scope.read(playbackProvider).position, Duration.zero);
      expect(media.stops, 1);
    },
  );

  test(
    'ducking scales live output without changing UI volume or preferences',
    () async {
      final volume = scope.read(playbackProvider).volume;
      final saves = settings.playbackSaves.length;
      await media.send('duckStart');
      expect(audio.outputVolume, closeTo(volume * 0.25, 1e-9));
      expect(scope.read(playbackProvider).volume, volume);
      expect(settings.preferences.volume, volume);
      expect(settings.playbackSaves, hasLength(saves));

      await media.send('duckEnd');
      expect(audio.outputVolume, volume);
      expect(scope.read(playbackProvider).volume, volume);
      expect(settings.playbackSaves, hasLength(saves));
    },
  );
}
