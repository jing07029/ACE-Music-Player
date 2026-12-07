import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/library_sort.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';

import '../support/playback_fakes.dart';
import '../widget/app_smoke_test.dart' show MemoryLibraryRepository;
import 'track_model_test.dart' show sampleTrack;

class DelayedSortSettings extends FakeSettingsRepository {
  final pending = Completer<LibrarySortConfig>();
  @override
  Future<LibrarySortConfig> loadLibrarySortConfig() => pending.future;
}

class StopFailureAudio extends FakeAudioPlayerService {
  @override
  Future<void> stop() async => throw StateError('cannot release file');
}

void main() {
  test(
    'late sort load cannot overwrite a user change; persistence stays ordered',
    () async {
      final settings = DelayedSortSettings();
      final container = ProviderContainer(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settings),
          libraryRepositoryProvider.overrideWithValue(
            MemoryLibraryRepository(LibraryIndex()),
          ),
        ],
      );
      addTearDown(container.dispose);
      final library = container.read(libraryProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      final first = library.setSortField(LibrarySortField.album);
      final last = library.toggleSortDirection();
      settings.pending.complete(const LibrarySortConfig());
      await Future.wait([first, last]);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(libraryProvider).sortConfig,
        const LibrarySortConfig(
          field: LibrarySortField.album,
          ascending: false,
        ),
      );
      expect(settings.librarySort, container.read(libraryProvider).sortConfig);
    },
  );
  test('selection validates IDs, is immutable and stop failure aborts disk deletion', () async {
    final track = sampleTrack();
    final repository = MemoryLibraryRepository(LibraryIndex(tracks: [track]));
    final audio = StopFailureAudio();
    final container = ProviderContainer(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
        libraryRepositoryProvider.overrideWithValue(repository),
        audioPlayerServiceProvider.overrideWithValue(audio),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await audio.dispose();
    });
    final library = container.read(libraryProvider.notifier);
    container.read(playbackProvider);
    await Future<void>.delayed(Duration.zero);
    await container.read(playbackProvider.notifier).playTrack(track);
    library.toggleSelectionMode(true);
    library.selectAllTracks([track.id, 'unknown']);
    expect(container.read(libraryProvider).selectedTrackIds, {track.id});
    expect(
      () => container.read(libraryProvider).selectedTrackIds.add('other'),
      throwsUnsupportedError,
    );
    await library.removeSelectedTracks(deleteFiles: true);
    expect(repository.lastDeleteFiles, isNull);
    expect(repository.index.tracks, [track]);
    expect(
      container.read(libraryProvider).errorMessage,
      contains('cannot release file'),
    );
    library.clearSelection();
    expect(container.read(libraryProvider).selectedTrackIds, isEmpty);
  });
}
