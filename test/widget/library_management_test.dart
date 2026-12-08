import 'package:ace_music_player/app.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/library_sort.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/wallpaper_provider.dart';
import 'package:ace_music_player/presentation/providers/window_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/playback_fakes.dart';
import '../unit/track_model_test.dart' show sampleTrack;
import 'app_smoke_test.dart' show MemoryLibraryRepository;

class DeletionRepository extends MemoryLibraryRepository {
  DeletionRepository(super.index, this.audio);
  final FakeAudioPlayerService audio;
  @override
  Future<LibraryIndex> removeTracks(
    Set<String> ids, {
    bool deleteFiles = false,
  }) {
    if (deleteFiles) {
      expect(audio.stops, greaterThan(0));
      expect(audio.isPlaying, false);
    }
    return super.removeTracks(ids, deleteFiles: deleteFiles);
  }
}

void main() {
  for (final size in [
    const Size(1180, 740),
    const Size(920, 620),
    const Size(390, 844),
  ]) {
    testWidgets(
      'search, sort, selection, confirmation and handle release at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final audio = FakeAudioPlayerService();
        final settings = FakeSettingsRepository();
        final a = sampleTrack(
          id: 'a',
          title: 'Alpha',
        ).copyWith(coverCachePath: null);
        final b = sampleTrack(
          id: 'b',
          title: '晴天',
        ).copyWith(coverCachePath: null, artist: '周杰倫');
        final repo = DeletionRepository(LibraryIndex(tracks: [b, a]), audio);
        final container = ProviderContainer(
          overrides: [
            libraryRepositoryProvider.overrideWithValue(repo),
            settingsRepositoryProvider.overrideWithValue(settings),
            audioPlayerServiceProvider.overrideWithValue(audio),
            wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
            desktopWindowControllerProvider.overrideWithValue(
              FakeDesktopWindowController(),
            ),
          ],
        );
        addTearDown(() async {
          container.dispose();
          await audio.dispose();
        });
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const AceMusicPlayerApp(),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        List<String> visibleIds() => tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((tile) => (tile.key as ValueKey).value.toString())
            .where((key) => key.startsWith('track-'))
            .toList();
        final search = find.byKey(const ValueKey('library-search-input'));
        await tester.enterText(search, 'zjl 晴天');
        await tester.pumpAndSettle();
        final controller = tester.widget<TextField>(search).controller!;
        expect(find.byKey(const ValueKey('track-a')), findsNothing);
        final match = find.byKey(const ValueKey('track-b'));
        expect(match, findsOneWidget);
        expect(find.text('找到 1 / 2 首'), findsOneWidget);
        final accent = Theme.of(tester.element(match)).colorScheme.primary;
        final title = tester.widget<ListTile>(match).title! as Text;
        final highlight =
            (title.textSpan! as TextSpan).children!.first as TextSpan;
        expect(highlight.text, '晴天');
        expect(highlight.style!.color, accent);
        final subtitle = tester.widget<ListTile>(match).subtitle! as Text;
        final artistHighlight =
            (subtitle.textSpan! as TextSpan).children!.first as TextSpan;
        expect(artistHighlight.text, '周杰倫');
        expect(artistHighlight.style!.color, accent);

        final before = container.read(playbackProvider);
        for (final key in [
          LogicalKeyboardKey.space,
          LogicalKeyboardKey.keyM,
          LogicalKeyboardKey.digit1,
          LogicalKeyboardKey.digit2,
          LogicalKeyboardKey.digit3,
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowRight,
        ]) {
          await tester.sendKeyEvent(key);
        }
        await tester.pumpAndSettle();
        expect(audio.opened, isEmpty);
        expect(audio.sought, isNull);
        expect(container.read(playbackProvider).isMuted, before.isMuted);

        const composing = TextEditingValue(
          text: 'm 123 zjl qingtian',
          selection: TextSelection.collapsed(offset: 17),
          composing: TextRange(start: 10, end: 17),
        );
        tester.testTextInput.updateEditingValue(composing);
        await tester.pumpAndSettle();
        expect(controller.value, composing);
        expect(container.read(libraryProvider).searchQuery, composing.text);
        container.read(libraryProvider.notifier).setSearchQuery('Alpha');
        await tester.pumpAndSettle();
        expect(controller.value, composing);
        expect(find.byKey(const ValueKey('track-a')), findsOneWidget);
        expect(match, findsNothing);

        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'm 123 周杰伦 晴天',
            selection: TextSelection.collapsed(offset: 12),
          ),
        );
        await tester.pumpAndSettle();
        expect(controller.text, 'm 123 周杰伦 晴天');
        expect(find.text('找到 0 / 2 首'), findsOneWidget);
        expect(find.text('未找到匹配的本地曲目'), findsOneWidget);
        await tap(find.widgetWithText(TextButton, '清除搜索'));
        expect(
          controller.value,
          const TextEditingValue(selection: TextSelection.collapsed(offset: 0)),
        );
        await tap(find.byTooltip('排序方式'));
        await tap(find.text('按歌名').last);
        expect(settings.librarySort.field, LibrarySortField.title);
        expect(visibleIds(), ['track-a', 'track-b']);
        await tap(find.byKey(const ValueKey('library-sort-direction')));
        expect(visibleIds(), ['track-b', 'track-a']);
        expect(settings.librarySort.ascending, false);
        await tap(find.byKey(const ValueKey('library-batch-toggle')));
        await tap(find.text('全选'));
        expect(find.text('已选 2 首'), findsOneWidget);
        await tap(find.text('取消全选'));
        expect(find.text('已选 0 首'), findsOneWidget);
        await tap(find.byKey(const ValueKey('track-a')));
        expect(audio.opened, isEmpty);
        expect(find.text('已选 1 首'), findsOneWidget);
        await tap(find.text('从曲库移除'));
        expect(repo.index.tracks, [b]);
        expect(repo.lastDeleteFiles, false);
        await tap(find.text('完成'));
        await container.read(playbackProvider.notifier).playTrack(b);
        await tester.pumpAndSettle();
        await tap(find.byKey(const ValueKey('library-batch-toggle')));
        await tap(find.text('全选'));
        await tap(find.text('删除本地文件'));
        expect(find.text('将永久删除 1 个本地文件，此操作无法撤销。'), findsOneWidget);
        expect(repo.index.tracks, [b]);
        await tap(find.text('取消'));
        expect(repo.index.tracks, [b]);
        await tap(find.text('删除本地文件'));
        await tap(find.byKey(const ValueKey('library-confirm-delete')));
        expect(container.read(libraryProvider).errorMessage, isNull);
        expect(repo.lastDeleteFiles, true);
        expect(repo.index.tracks, isEmpty);
        expect(container.read(libraryProvider).selectedTrackIds, isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
