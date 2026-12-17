import 'package:ace_music_player/core/platform/local_file_picker.dart';
import 'package:ace_music_player/core/theme/app_theme.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/library_scan_progress.dart';
import 'package:ace_music_player/domain/models/pure_stage_config.dart';
import 'package:ace_music_player/presentation/pages/library_page.dart';
import 'package:ace_music_player/presentation/pages/lyrics_page.dart';
import 'package:ace_music_player/presentation/pages/pure_listening_page.dart';
import 'package:ace_music_player/presentation/pages/settings_page.dart';
import 'package:ace_music_player/presentation/pages/wallpaper_studio_page.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/lyric_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/wallpaper_provider.dart';
import 'package:ace_music_player/presentation/providers/window_provider.dart';
import 'package:ace_music_player/presentation/shell/app_shell.dart';
import 'package:ace_music_player/presentation/widgets/playback_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/playback_fakes.dart';
import '../unit/lyric_notifier_test.dart' show bilingualDocument;
import '../unit/track_model_test.dart' show sampleTrack;
import 'app_smoke_test.dart' show MemoryLibraryRepository;

class _AndroidPicker implements LocalFilePicker {
  final calls = <String>[];
  bool granted = false;

  @override
  bool get isAndroid => true;

  @override
  Future<AndroidStoragePermissionStatus> checkStoragePermissions() async =>
      AndroidStoragePermissionStatus(
        audioGranted: granted,
        allFilesGranted: false,
        notificationGranted: granted,
        sdkInt: 35,
      );

  @override
  Future<AndroidStoragePermissionStatus> requestAudioPermissions() async {
    calls.add('authorize');
    granted = true;
    return checkStoragePermissions();
  }

  @override
  Future<String?> pickDirectoryPath({bool forLyrics = false}) async {
    calls.add(forLyrics ? 'lyricDirectory' : 'directory');
    return '/storage/emulated/0/音乐';
  }

  @override
  Future<String?> pickLyricFile() async {
    calls.add('lyric');
    return '/storage/emulated/0/歌词.lrc';
  }

  @override
  Future<String?> pickWallpaperImage() async {
    calls.add('wallpaper');
    return '/storage/emulated/0/壁纸.png';
  }

  @override
  Future<List<String>> detectCommonMusicDirectories() async {
    calls.add('quickScan');
    return ['/storage/emulated/0/Music', '/storage/emulated/0/KuGou'];
  }

  @override
  Future<void> openAppSettings() async => calls.add('settings');

  @override
  Future<void> requestAllFilesAccess() async => calls.add('allFiles');
}

class _Library extends MemoryLibraryRepository {
  _Library(super.index);

  @override
  Future<LibraryIndex> scanDirectories(
    List<String> roots, {
    void Function(LibraryScanProgress)? onProgress,
  }) async => index = index.copyWith(rootDirectories: roots);
}

void main() {
  final tracks = [
    sampleTrack().copyWith(coverCachePath: null, customLyricPath: null),
    sampleTrack(id: 'two', title: '第二首').copyWith(
      coverCachePath: null,
      customLyricPath: null,
      filePath: '/music/two.flac',
    ),
  ];
  late _AndroidPicker picker;
  late ProviderContainer container;
  late _Library library;
  late FakeAudioPlayerService audio;
  late FakeWallpaperService wallpaper;

  Future<void> mount(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildAppTheme(const Color(0xFF67E8F9)),
          home: Scaffold(body: page),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    audio = FakeAudioPlayerService();
    picker = _AndroidPicker();
    library = _Library(LibraryIndex());
    wallpaper = FakeWallpaperService();
    final windows = FakeDesktopWindowController(isDesktop: false);
    container = ProviderContainer(
      overrides: [
        localFilePickerProvider.overrideWithValue(picker),
        libraryRepositoryProvider.overrideWithValue(library),
        audioPlayerServiceProvider.overrideWithValue(audio),
        settingsRepositoryProvider.overrideWithValue(
          FakeSettingsRepository()
            ..pureStage = const PureStageConfig(
              style: PureStageStyle.zen,
              autoHideHud: false,
            ),
        ),
        desktopWindowControllerProvider.overrideWithValue(windows),
        wallpaperServiceProvider.overrideWithValue(wallpaper),
        lyricRepositoryProvider.overrideWithValue(
          FakeLyricRepository()..document = bilingualDocument,
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await audio.dispose();
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('empty library offers Android grants and batch quick scan', (
    tester,
  ) async {
    phone(tester);
    await mount(tester, const LibraryPage(folders: false));
    expect(find.text('读取本机音乐需要存储权限'), findsOneWidget);
    expect(find.text('快速扫描本机音乐目录'), findsOneWidget);
    await tester.tap(find.text('授权读取音乐'));
    await tester.pumpAndSettle();
    expect(find.text('读取本机音乐需要存储权限'), findsNothing);

    await tester.tap(find.text('选择音乐文件夹'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('快速扫描本机音乐目录'));
    await tester.pumpAndSettle();
    expect(picker.calls, ['authorize', 'directory', 'quickScan']);
    expect(library.index.rootDirectories, [
      '/storage/emulated/0/音乐',
      '/storage/emulated/0/Music',
      '/storage/emulated/0/KuGou',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings show Android storage and audio controls on a phone', (
    tester,
  ) async {
    phone(tester);
    await mount(tester, const SettingsPage());
    expect(find.text('ANDROID'), findsOneWidget);
    expect(find.text('存储权限与本机曲库'), findsOneWidget);
    expect(find.text('音频读取权限 · 未授权'), findsOneWidget);
    await tester.tap(find.text('所有文件访问'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开系统应用设置'));
    await tester.pumpAndSettle();
    expect(picker.calls, ['allFiles', 'settings']);
    expect(find.byKey(const ValueKey('hifi-signal-path')), findsOneWidget);
    expect(find.text('启用 10 段均衡器'), findsOneWidget);
    expect(find.text('动态响度均衡（ReplayGain）'), findsOneWidget);
    expect(find.byKey(const ValueKey('audio-exclusive-mode')), findsNothing);
    expect(find.byKey(const ValueKey('audio-output-device')), findsNothing);
    expect(find.text('窗口与显示设置'), findsNothing);
    expect(find.text('桌面快捷键'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lyric and wallpaper actions use the Android picker', (
    tester,
  ) async {
    phone(tester);
    library.index = LibraryIndex(tracks: tracks);
    await mount(tester, const LyricsPage());
    await container.read(playbackProvider.notifier).playTrack(tracks.first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('导入 .lrc'));
    await tester.pumpAndSettle();
    expect(
      library.index.tracks.first.customLyricPath,
      '/storage/emulated/0/歌词.lrc',
    );

    await mount(tester, const WallpaperStudioPage());
    await tester.tap(find.text('更换壁纸'));
    await tester.pumpAndSettle();
    expect(picker.calls, ['lyric', 'wallpaper']);
    expect(
      container.read(wallpaperProvider).config.imagePath,
      wallpaper.importedPath,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile stage handles song swipes and exits from the header', (
    tester,
  ) async {
    phone(tester);
    library.index = LibraryIndex(tracks: tracks);
    await mount(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const PureListeningPage()),
          ),
          child: const Text('打开舞台'),
        ),
      ),
    );
    await container.read(playbackProvider.notifier).playQueue(tracks);
    await tester.tap(find.text('打开舞台'));
    await tester.pumpAndSettle();
    expect(find.text('返回'), findsOneWidget);
    expect(find.text('返回 (Esc)'), findsNothing);

    await tester.flingFrom(const Offset(300, 300), const Offset(-180, 0), 700);
    await tester.pumpAndSettle();
    expect(container.read(playbackProvider).currentTrack?.id, tracks.last.id);
    await tester.flingFrom(const Offset(85, 300), const Offset(180, 0), 700);
    await tester.pumpAndSettle();
    expect(container.read(playbackProvider).currentTrack?.id, tracks.first.id);
    await tester.fling(find.text('返回'), const Offset(0, 170), 700);
    await tester.pumpAndSettle();
    expect(find.byType(PureListeningPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone shell uses sleek one-row mini player dock', (
    tester,
  ) async {
    phone(tester);
    library.index = LibraryIndex(tracks: tracks);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildAppTheme(const Color(0xFF67E8F9)),
          home: const AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await container.read(playbackProvider.notifier).playQueue(tracks);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-mini-dock')), findsOneWidget);
    expect(find.byKey(const ValueKey('playback-volume')), findsNothing);
    await tester.tap(find.byTooltip('下一首'));
    await tester.pumpAndSettle();
    expect(container.read(playbackProvider).currentTrack?.id, tracks.last.id);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in [const Size(800, 320), const Size(360, 260)]) {
    testWidgets('search fits with the keyboard at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      picker.granted = true;
      library.index = LibraryIndex(tracks: tracks);
      await mount(tester, const AppShell());
      expect(find.byType(PlaybackBar), findsOneWidget);
      final search = find.byKey(const ValueKey('library-search-input'));
      await tester.scrollUntilVisible(
        search,
        40,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.showKeyboard(search);
      tester.view.viewInsets = const FakeViewPadding(bottom: 140);
      await tester.pumpAndSettle();
      await tester.enterText(search, '第二首');
      await tester.pumpAndSettle();
      expect(container.read(libraryProvider).searchQuery, '第二首');
      expect(find.byType(PlaybackBar), findsNothing);
      expect(find.text('音乐'), findsNothing);
      expect(find.text('全部音乐'), findsNothing);
      expect(tester.takeException(), isNull);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.byType(PlaybackBar), findsOneWidget);
      expect(find.text('音乐'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty results clear the text and active IME composition', (
    tester,
  ) async {
    phone(tester);
    tester.view.physicalSize = const Size(390, 1100);
    picker.granted = true;
    library.index = LibraryIndex(tracks: tracks);
    await mount(tester, const LibraryPage(folders: false));
    final search = find.byKey(const ValueKey('library-search-input'));
    await tester.showKeyboard(search);
    const composing = TextEditingValue(
      text: 'qx',
      selection: TextSelection.collapsed(offset: 2),
      composing: TextRange(start: 0, end: 2),
    );
    final controller = tester.widget<TextField>(search).controller!;
    tester.testTextInput.updateEditingValue(composing);
    await tester.pumpAndSettle();
    expect(controller.value.isComposingRangeValid, isTrue);
    expect(container.read(libraryProvider).searchQuery, 'qx');
    expect(find.text('找到 0 / 2 首'), findsOneWidget);
    final clear = find.widgetWithText(TextButton, '清除搜索');
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await tester.pumpAndSettle();

    expect(controller.text, isEmpty);
    expect(controller.value.composing, TextRange.empty);
    expect(container.read(libraryProvider).searchQuery, isEmpty);
    expect(find.text('未找到匹配的本地曲目'), findsNothing);
  });

  testWidgets('populated phone library folds folder actions into manage drawer', (
    tester,
  ) async {
    phone(tester);
    picker.granted = true;
    library.index = LibraryIndex(
      rootDirectories: ['/storage/emulated/0/Music/NewMusic'],
      tracks: tracks,
    );
    await mount(tester, const LibraryPage(folders: false));

    // Compact header keeps folder/rescan controls collapsed by default.
    expect(find.byKey(const ValueKey('library-search-input')), findsOneWidget);
    expect(find.text('共 2 首曲目'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('library-mobile-manage-toggle')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('library-mobile-manage-drawer')), findsNothing);
    expect(find.text('快速扫描本机音乐目录'), findsNothing);

    // Expanding the drawer exposes add folder, rescan, quick scan and chips.
    await tester.tap(find.byKey(const ValueKey('library-mobile-manage-toggle')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('library-mobile-manage-drawer')),
      findsOneWidget,
    );
    expect(find.text('添加文件夹'), findsOneWidget);
    expect(find.text('重新扫描'), findsOneWidget);
    expect(find.text('快速扫描本机音乐目录'), findsOneWidget);
    expect(find.text('/storage/emulated/0/Music/NewMusic'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
