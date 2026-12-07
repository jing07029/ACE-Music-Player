import 'package:ace_music_player/presentation/pages/pure_listening_page.dart';
import 'package:flutter/services.dart';

import 'package:ace_music_player/presentation/providers/wallpaper_provider.dart';
import 'package:ace_music_player/presentation/pages/wallpaper_studio_page.dart';
import 'package:ace_music_player/domain/models/wallpaper_config.dart';
import 'package:ace_music_player/core/theme/app_theme.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';

import '../support/playback_fakes.dart';

import 'dart:async';

import 'package:ace_music_player/app.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/playback_preferences.dart';
import 'package:ace_music_player/domain/models/library_scan_progress.dart';
import 'package:ace_music_player/domain/repositories/library_repository.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';

import '../unit/track_model_test.dart' show sampleTrack;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryLibraryRepository implements LibraryRepository {
  MemoryLibraryRepository(this.index);
  LibraryIndex index;
  Completer<LibraryIndex>? pendingScan;
  bool fail = false;
  bool? lastDeleteFiles;
  @override
  Future<LibraryIndex> removeTracks(
    Set<String> ids, {
    bool deleteFiles = false,
  }) async {
    lastDeleteFiles = deleteFiles;
    return index = index.copyWith(
      tracks: index.tracks.where((t) => !ids.contains(t.id)).toList(),
    );
  }

  @override
  Future<LibraryIndex> loadIndex() async => index;
  @override
  Future<LibraryIndex> scanDirectories(
    List<String> roots, {
    void Function(LibraryScanProgress)? onProgress,
  }) async {
    onProgress?.call(
      const LibraryScanProgress(
        totalFiles: 3,
        processedFiles: 1,
        currentFileName: '歌曲.flac',
        addedCount: 1,
        reusedCount: 0,
        removedCount: 0,
      ),
    );
    if (fail) throw StateError('test failure');
    return pendingScan == null ? index : pendingScan!.future;
  }

  @override
  Future<LibraryIndex> addDirectory(
    String path, {
    void Function(LibraryScanProgress)? onProgress,
  }) => scanDirectories([path], onProgress: onProgress);
  @override
  Future<LibraryIndex> removeDirectory(String path) async =>
      index = LibraryIndex();
  @override
  Future<LibraryIndex> updateTrackCustomLyric(String id, String? path) async =>
      index = index.copyWith(
        tracks: [
          for (final track in index.tracks)
            track.id == id ? track.copyWith(customLyricPath: path) : track,
        ],
      );
}

void main() {
  testWidgets('400 tracks build lazily and scroll to the last item', (
    tester,
  ) async {
    final audio = FakeAudioPlayerService();
    addTearDown(audio.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
          audioPlayerServiceProvider.overrideWithValue(audio),
          libraryRepositoryProvider.overrideWithValue(
            MemoryLibraryRepository(
              LibraryIndex(
                tracks: List.generate(
                  400,
                  (i) => sampleTrack(
                    id: '$i',
                    title: 'Track ${i.toString().padLeft(3, '0')}',
                  ).copyWith(coverCachePath: null),
                ),
              ),
            ),
          ),
        ],
        child: const AceMusicPlayerApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('track-399')), findsNothing);
    expect(find.byType(ListTile).evaluate().length, lessThan(40));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('track-399')),
      1500,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 40,
    );
    expect(find.byKey(const ValueKey('track-399')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(1180, 740),
    const Size(920, 620),
    const Size(390, 844),
  ]) {
    testWidgets('wallpaper studio renders and adjusts at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = FakeSettingsRepository();
      final audio = FakeAudioPlayerService();
      addTearDown(audio.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
            settingsRepositoryProvider.overrideWithValue(settings),
            audioPlayerServiceProvider.overrideWithValue(audio),
            libraryRepositoryProvider.overrideWithValue(
              MemoryLibraryRepository(LibraryIndex()),
            ),
          ],
          child: const AceMusicPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(size.width < 900 ? '壁纸' : '壁纸设置').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('currentCoverBlur')));
      await tester.pumpAndSettle();
      expect(settings.wallpaper.mode, WallpaperMode.currentCoverBlur);
      final blur = find.byKey(const ValueKey('wallpaper-blur'));
      await tester.ensureVisible(blur);
      await tester.pumpAndSettle();
      await tester.drag(blur, const Offset(40, 0));
      await tester.pumpAndSettle();
      expect(settings.wallpaper.blurSigma, isNot(14));
      final scrim = find.byKey(const ValueKey('wallpaper-scrim'));
      await tester.ensureVisible(scrim);
      await tester.pumpAndSettle();
      await tester.drag(scrim, const Offset(30, 0));
      await tester.pumpAndSettle();
      expect(settings.wallpaper.scrimOpacity, isNot(0.48));
      final color = find.byKey(ValueKey('accent-${accentColorPresets[1]}'));
      await tester.ensureVisible(color);
      await tester.pumpAndSettle();
      await tester.tap(color);
      await tester.pumpAndSettle();
      expect(settings.wallpaper.accentColorValue, accentColorPresets[1]);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('custom wallpaper picker callback imports and switches mode', (
    tester,
  ) async {
    final settings = FakeSettingsRepository();
    final service = FakeWallpaperService();
    final audio = FakeAudioPlayerService();
    addTearDown(audio.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settings),
          wallpaperServiceProvider.overrideWithValue(service),
          audioPlayerServiceProvider.overrideWithValue(audio),
          libraryRepositoryProvider.overrideWithValue(
            MemoryLibraryRepository(LibraryIndex()),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: WallpaperStudioPage(pickImage: () async => '/中文图片.png'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('更换壁纸'));
    await tester.pumpAndSettle();
    expect(settings.wallpaper.mode, WallpaperMode.customImage);
    expect(settings.wallpaper.imagePath, service.importedPath);
    expect(find.text('壁纸已导入'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final size in [
    const Size(1180, 740),
    const Size(920, 620),
    const Size(390, 844),
  ]) {
    testWidgets('App shell renders at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
            audioPlayerServiceProvider.overrideWith((ref) {
              final audio = FakeAudioPlayerService();
              ref.onDispose(audio.dispose);
              return audio;
            }),
            settingsRepositoryProvider.overrideWithValue(
              FakeSettingsRepository(),
            ),
            libraryRepositoryProvider.overrideWithValue(
              MemoryLibraryRepository(LibraryIndex()),
            ),
          ],
          child: const AceMusicPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('全部音乐'), findsWidgets);
      expect(find.text('文件夹'), findsOneWidget);
      expect(find.text('歌词'), findsOneWidget);
      expect(find.text(size.width < 900 ? '壁纸' : '壁纸设置'), findsOneWidget);
      expect(find.text(size.width < 900 ? '设置' : '音效与设置'), findsOneWidget);
      expect(find.text('选择音乐文件夹'), findsOneWidget);
      expect(find.text('暂无播放曲目'), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(Scaffold))).brightness,
        Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('歌词').last);
      await tester.pumpAndSettle();
      expect(find.text('前往「全部音乐」选择曲目播放'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('纯净听歌模式').last);
      await tester.pumpAndSettle();
      expect(find.byType(PureListeningPage), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(PureListeningPage), findsNothing);
      expect(find.text('前往「全部音乐」选择曲目播放'), findsOneWidget);
    });
  }
  for (final size in [
    const Size(1180, 740),
    const Size(920, 620),
    const Size(390, 844),
  ]) {
    testWidgets('library selection and folder browse at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryLibraryRepository(
        LibraryIndex(
          rootDirectories: ['/音乐/很长的文件夹路径/中文音乐库'],
          tracks: [
            sampleTrack(
              id: 'one',
              folder: '中文',
              title: '歌曲一',
            ).copyWith(coverCachePath: null),
            sampleTrack(
              id: 'two',
              folder: 'English',
              title: 'Song two',
            ).copyWith(coverCachePath: null),
          ],
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
            audioPlayerServiceProvider.overrideWith((ref) {
              final audio = FakeAudioPlayerService();
              ref.onDispose(audio.dispose);
              return audio;
            }),
            settingsRepositoryProvider.overrideWithValue(
              FakeSettingsRepository(),
            ),
            libraryRepositoryProvider.overrideWithValue(repository),
          ],
          child: const AceMusicPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('共 2 首曲目'), findsOneWidget);
      expect(find.text('FLAC'), findsNWidgets(2));
      expect(find.text('02:03'), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('track-one')));
      await tester.pumpAndSettle();
      expect(find.text('歌曲一'), findsNWidgets(2));
      expect(find.byTooltip('暂停'), findsOneWidget);
      await tester.tap(find.byTooltip('暂停'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('播放'), findsOneWidget);
      await tester.tap(find.byTooltip('下一首'));
      await tester.pumpAndSettle();
      expect(find.text('Song two'), findsNWidgets(2));
      await tester.tap(find.byTooltip('列表循环'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('单曲循环'), findsOneWidget);
      expect(
        tester
            .widget<ListTile>(find.byKey(const ValueKey('track-one')))
            .selected,
        isTrue,
      );
      await tester.tap(find.text('文件夹').last);
      await tester.pumpAndSettle();
      expect(find.text('1 首曲目'), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('folder-中文')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('track-one')), findsOneWidget);
      expect(find.byKey(const ValueKey('track-two')), findsNothing);
      await tester.tap(find.text('返回全部文件夹'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('folder-English')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'rescan progress, failure recovery and removal use injected repository',
    (tester) async {
      tester.view.physicalSize = const Size(1180, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryLibraryRepository(
        LibraryIndex(
          rootDirectories: ['/music'],
          tracks: [sampleTrack().copyWith(coverCachePath: null)],
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
            audioPlayerServiceProvider.overrideWith((ref) {
              final audio = FakeAudioPlayerService();
              ref.onDispose(audio.dispose);
              return audio;
            }),
            settingsRepositoryProvider.overrideWithValue(
              FakeSettingsRepository(),
            ),
            libraryRepositoryProvider.overrideWithValue(repository),
          ],
          child: const AceMusicPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();
      repository.pendingScan = Completer<LibraryIndex>();
      await tester.tap(find.text('重新扫描'));
      await tester.pump();
      expect(find.text('正在扫描 1 / 3'), findsOneWidget);
      repository.pendingScan!.complete(repository.index);
      await tester.pumpAndSettle();
      expect(find.text('正在扫描 1 / 3'), findsNothing);
      repository.pendingScan = null;
      repository.fail = true;
      await tester.tap(find.text('重新扫描'));
      await tester.pumpAndSettle();
      expect(find.textContaining('更新曲库失败'), findsOneWidget);
      expect(find.byKey(const ValueKey('track-one')), findsOneWidget);
      await tester.tap(find.byTooltip('移除文件夹'));
      await tester.pumpAndSettle();
      expect(find.text('选择音乐文件夹'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Windows semantics guard renders and resumes restored track cleanly',
    (tester) async {
      final audio = FakeAudioPlayerService();
      final settings = FakeSettingsRepository();
      addTearDown(audio.dispose);
      final track = sampleTrack(
        id: 'resume-one',
        title: '续播测试曲',
      ).copyWith(coverCachePath: null);
      settings.preferences = PlaybackPreferences(lastTrackId: 'resume-one');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
            audioPlayerServiceProvider.overrideWithValue(audio),
            settingsRepositoryProvider.overrideWithValue(settings),
            libraryRepositoryProvider.overrideWithValue(
              MemoryLibraryRepository(LibraryIndex(tracks: [track])),
            ),
          ],
          child: const AceMusicPlayerApp(excludeWindowsSemantics: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('续播测试曲'), findsNWidgets(2));
      await tester.tap(find.byTooltip('播放'));
      await tester.pumpAndSettle();
      expect(audio.opened, [track.filePath]);
      expect(audio.isPlaying, true);
      expect(tester.takeException(), isNull);
    },
  );
}
