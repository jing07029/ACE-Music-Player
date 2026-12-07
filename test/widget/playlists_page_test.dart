import 'package:ace_music_player/app.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/library_sort.dart';
import 'package:ace_music_player/domain/models/playback_mode.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/playlist_provider.dart';
import 'package:ace_music_player/presentation/providers/wallpaper_provider.dart';
import 'package:ace_music_player/presentation/providers/window_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/playback_fakes.dart';
import '../unit/track_model_test.dart' show sampleTrack;
import '../unit/playlist_test.dart' show MemoryPlaylistRepository;
import 'app_smoke_test.dart' show MemoryLibraryRepository;

void main() {
  for (final size in [
    const Size(1180, 740),
    const Size(920, 620),
    const Size(390, 844),
  ]) {
    testWidgets('library to playlist sorting, playback and deletion at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final a = sampleTrack(
        id: 'a',
        title: 'Alpha',
      ).copyWith(coverCachePath: null);
      final b = sampleTrack(
        id: 'b',
        title: 'Beta',
      ).copyWith(coverCachePath: null);
      final audio = FakeAudioPlayerService();
      final settings = FakeSettingsRepository();
      final repo = MemoryPlaylistRepository();
      final c = ProviderContainer(
        overrides: [
          playlistRepositoryProvider.overrideWithValue(repo),
          libraryRepositoryProvider.overrideWithValue(
            MemoryLibraryRepository(LibraryIndex(tracks: [b, a])),
          ),
          audioPlayerServiceProvider.overrideWithValue(audio),
          settingsRepositoryProvider.overrideWithValue(settings),
          wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
          desktopWindowControllerProvider.overrideWithValue(
            FakeDesktopWindowController(),
          ),
        ],
      );
      addTearDown(() async {
        c.dispose();
        await audio.dispose();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const AceMusicPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tap(find.byTooltip('加入歌单').first);
      await tap(find.byKey(const ValueKey('playlist-dialog-create')));
      await tester.enterText(
        find.byKey(const ValueKey('playlist-name-input')),
        '我的歌单',
      );
      await tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(repo.playlists.single.trackIds, ['a']);
      await tap(find.byKey(const ValueKey('library-batch-toggle')));
      await tap(find.text('全选'));
      await tap(find.byKey(const ValueKey('library-add-to-playlist')));
      await tap(find.text('我的歌单'));
      expect(repo.playlists.single.trackIds, ['a', 'b']);
      await tap(find.text('歌单'));
      final id = repo.playlists.single.id;
      await tap(find.byKey(const ValueKey('playlist-sort-field')));
      await tap(find.text('按歌名').last);
      expect(repo.playlists.single.useCustomOrder, false);
      await tap(find.byKey(const ValueKey('playlist-sort-direction')));
      expect(repo.playlists.single.sortConfig.field, LibrarySortField.title);
      expect(repo.playlists.single.sortConfig.ascending, false);
      await tap(find.byKey(const ValueKey('playlist-play-all')));
      expect(c.read(playbackProvider).queue.tracks.map((t) => t.id), [
        'b',
        'a',
      ]);
      expect(c.read(playbackProvider).mode, PlaybackMode.sequence);
      expect(audio.opened.last, b.filePath);
      await c.read(playbackProvider.notifier).next();
      await tester.pumpAndSettle();
      expect(c.read(playbackProvider).currentTrack!.id, 'a');
      await c.read(playbackProvider.notifier).previous();
      await tester.pumpAndSettle();
      expect(c.read(playbackProvider).currentTrack!.id, 'b');
      await tap(find.text('固化为手动顺序'));
      expect(repo.playlists.single.useCustomOrder, true);
      await tap(find.byTooltip('下移').first);
      expect(repo.playlists.single.trackIds, ['a', 'b']);
      await tap(find.byTooltip('上移').last);
      expect(repo.playlists.single.trackIds, ['b', 'a']);
      await tap(find.byKey(const ValueKey('playlist-play-shuffle')));
      expect(c.read(playbackProvider).queue.tracks.map((t) => t.id), [
        'b',
        'a',
      ]);
      expect(c.read(playbackProvider).mode, PlaybackMode.shuffle);
      expect(settings.preferences.mode, PlaybackMode.shuffle);
      await tap(find.byKey(const ValueKey('playlist-track-a')));
      expect(c.read(playbackProvider).currentTrack!.id, 'a');
      await tap(find.byTooltip('移出歌单').first);
      expect(repo.playlists.single.trackIds, ['a']);
      expect(c.read(libraryProvider).index.tracks.length, 2);
      await tap(find.byTooltip('歌单操作'));
      await tap(find.text('重命名'));
      await tester.enterText(
        find.byKey(const ValueKey('playlist-name-input')),
        '重命名',
      );
      await tap(find.text('确定'));
      expect(repo.playlists.single.name, '重命名');
      await tap(find.byTooltip('歌单操作'));
      await tap(find.text('删除'));
      await tap(find.text('删除'));
      expect(repo.playlists, isEmpty);
      expect(find.text('创建你的第一个本地歌单'), findsOneWidget);
      await c.read(playbackProvider.notifier).playQueue([]);
      expect(c.read(libraryProvider).index.tracks.length, 2);
      expect(c.read(playlistProvider).selectedPlaylistId, isNull);
      expect(id, isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
