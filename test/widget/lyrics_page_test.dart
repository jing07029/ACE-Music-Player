import 'package:ace_music_player/presentation/pages/pure_listening_page.dart';

import 'dart:async';
import 'dart:io';

import 'package:ace_music_player/app.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/lyric_document.dart';
import 'package:ace_music_player/domain/models/lyric_line.dart';
import 'package:ace_music_player/presentation/pages/lyrics_page.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/lyric_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/wallpaper_provider.dart';
import 'package:ace_music_player/presentation/widgets/synced_lyrics_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/playback_fakes.dart';
import '../unit/lyric_notifier_test.dart' show bilingualDocument;
import '../unit/track_model_test.dart' show sampleTrack;
import 'app_smoke_test.dart' show MemoryLibraryRepository;

void main() {
  for (final size in [
    const Size(1180, 740),
    const Size(920, 620),
    const Size(390, 844),
  ]) {
    for (final mode in ['empty', 'missing', 'synced']) {
      testWidgets('$mode lyrics and shell navigation at $size', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final audio = FakeAudioPlayerService();
        final lyrics = FakeLyricRepository()
          ..document = mode == 'synced' ? bilingualDocument : null;
        final track = sampleTrack().copyWith(
          coverCachePath: null,
          customLyricPath: null,
        );
        final library = MemoryLibraryRepository(LibraryIndex(tracks: [track]));
        final container = ProviderContainer(
          overrides: [
            audioPlayerServiceProvider.overrideWithValue(audio),
            libraryRepositoryProvider.overrideWithValue(library),
            settingsRepositoryProvider.overrideWithValue(
              FakeSettingsRepository(),
            ),
            lyricRepositoryProvider.overrideWithValue(lyrics),
            wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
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
        if (mode != 'empty') {
          await tester.tap(find.byKey(ValueKey('track-${track.id}')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('歌词').last);
        } else {
          await tester.tap(find.text('歌词').last);
        }
        await tester.pumpAndSettle();
        expect(find.byType(LyricsPage), findsOneWidget);
        if (mode == 'empty') {
          expect(find.text('前往「全部音乐」选择曲目播放'), findsOneWidget);
        }
        if (mode == 'missing') expect(find.text('尚未找到歌词'), findsOneWidget);
        if (mode == 'synced') {
          audio.positions.add(const Duration(milliseconds: 4800));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<SyncedLyricsView>(find.byType(SyncedLyricsView))
                .activeIndex,
            1,
          );
          await tester.tap(find.byKey(const ValueKey('lyric-line-1')));
          await tester.pumpAndSettle();
          expect(audio.sought, const Duration(milliseconds: 4800));
          expect(find.text('Second line'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        if (mode != 'empty') {
          await tester.tap(find.byTooltip('纯净听歌'));
          await tester.pumpAndSettle();
          expect(find.byType(PureListeningPage), findsOneWidget);
          await tester.tap(find.text('返回'));
          await tester.pumpAndSettle();
          expect(find.byType(LyricsPage), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
  testWidgets('picker binds the original track after playback switches', (
    tester,
  ) async {
    final picked = Completer<String?>();
    final audio = FakeAudioPlayerService();
    final first = sampleTrack(id: 'a')
        .copyWith(coverCachePath: null, customLyricPath: null);
    final second = sampleTrack(id: 'b')
        .copyWith(coverCachePath: null, customLyricPath: null);
    final library = MemoryLibraryRepository(
      LibraryIndex(tracks: [first, second]),
    );
    final lyrics = FakeLyricRepository()
      ..document = LyricDocument(
        lines: const [LyricLine(timestampMs: 0, text: '导入的原曲歌词')],
        isSynced: true,
      )
      ..resolve = (_) async => bilingualDocument;
    final container = ProviderContainer(
      overrides: [
        audioPlayerServiceProvider.overrideWithValue(audio),
        libraryRepositoryProvider.overrideWithValue(library),
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
        lyricRepositoryProvider.overrideWithValue(lyrics),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await audio.dispose();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(body: LyricsPage(pickLyricFile: () => picked.future)),
        ),
      ),
    );
    final player = container.read(playbackProvider.notifier);
    await player.playTrack(first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('导入 .lrc'));
    await tester.pumpAndSettle();
    await player.playTrack(second);
    await tester.pumpAndSettle();

    picked.complete('/原曲.lrc');
    await tester.pumpAndSettle();
    expect(library.index.tracks.first.customLyricPath, '/原曲.lrc');
    expect(library.index.tracks.last.customLyricPath, isNull);
    expect(container.read(lyricProvider).trackId, second.id);
    expect(find.text('第一句'), findsOneWidget);
    expect(find.text('导入的原曲歌词'), findsNothing);
  });
  testWidgets(
    'picker binds and renders imported lyrics; directory dialog adds and removes',
    (tester) async {
      final audio = FakeAudioPlayerService();
      final lyrics = FakeLyricRepository()..document = bilingualDocument;
      final directory = Directory.systemTemp.createTempSync('lyric-widget');
      addTearDown(() => directory.deleteSync());
      final track = sampleTrack().copyWith(
        coverCachePath: null,
        customLyricPath: null,
      );
      final library = MemoryLibraryRepository(LibraryIndex(tracks: [track]));
      final container = ProviderContainer(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          libraryRepositoryProvider.overrideWithValue(library),
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
          lyricRepositoryProvider.overrideWithValue(lyrics),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await audio.dispose();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: LyricsPage(
                pickLyricFile: () async => '/导入.lrc',
                pickLyricDirectory: () async => directory.path,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      container.read(playbackProvider.notifier).playTrack(track);
      await tester.pumpAndSettle();
      lyrics.document = LyricDocument(
        lines: const [LyricLine(timestampMs: 0, text: '新歌词')],
        isSynced: true,
      );
      await tester.tap(find.byTooltip('导入 .lrc'));
      await tester.pumpAndSettle();
      expect(library.index.tracks.single.customLyricPath, '/导入.lrc');
      expect(find.text('新歌词'), findsOneWidget);
      expect(find.text('已绑定歌词文件'), findsOneWidget);
      await tester.tap(find.byTooltip('解绑歌词'));
      await tester.pumpAndSettle();
      expect(library.index.tracks.single.customLyricPath, isNull);
      await tester.tap(find.byTooltip('歌词文件夹'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('添加文件夹'));
        await tester.pump();
        // Allow the real filesystem existence check to complete outside FakeAsync.
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(lyrics.directories, [directory.path]);
      expect(find.text(directory.path), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('移除歌词文件夹'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(lyrics.directories, isEmpty);
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'manual scroll resumes after idle, click resumes immediately and dispose cancels timer',
    (tester) async {
      final document = LyricDocument(
        lines: List.generate(
          40,
          (i) => LyricLine(timestampMs: i * 1000, text: '行 $i'),
        ),
        isSynced: true,
      );
      var active = 20;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) {
                update = set;
                return SyncedLyricsView(
                  document: document,
                  activeIndex: active,
                  isLoading: false,
                  onSeekLine: (_) {},
                  onImportLyric: () {},
                  onManageDirectories: () {},
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final scrollable = find.byType(Scrollable);
      final position = tester.state<ScrollableState>(scrollable).position;
      final following = position.pixels;
      await tester.drag(scrollable, const Offset(0, 350));
      await tester.pumpAndSettle();
      final manual = position.pixels;
      expect(manual, lessThan(following));
      await tester.pump(const Duration(milliseconds: 3000));
      expect(position.pixels, manual);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(position.pixels, closeTo(following, 1));
      await tester.drag(scrollable, const Offset(0, 120));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('lyric-line-20')));
      await tester.pumpAndSettle();
      final before = position.pixels;
      update(() => active = 25);
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(before));
      await tester.drag(scrollable, const Offset(0, 120));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('plain text has no seek and positive offset clamps to zero', (
    tester,
  ) async {
    Duration? sought;
    Future<void> show(bool synced) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SyncedLyricsView(
            document: LyricDocument(
              lines: const [LyricLine(timestampMs: 100, text: '文本')],
              offsetMs: 200,
              isSynced: synced,
            ),
            activeIndex: 0,
            isLoading: false,
            onSeekLine: (v) => sought = v,
            onImportLyric: () {},
            onManageDirectories: () {},
          ),
        ),
      ),
    );
    await show(false);
    await tester.pumpAndSettle();
    expect(find.text('纯文本歌词（无时间轴）'), findsOneWidget);
    await tester.tap(find.text('文本'));
    expect(sought, isNull);
    await show(true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('文本'));
    expect(sought, Duration.zero);
  });
}
