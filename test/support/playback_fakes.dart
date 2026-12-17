import 'package:ace_music_player/core/platform/audio_session_monitor.dart';
import 'package:ace_music_player/domain/models/audio_signal_path.dart';
import 'package:ace_music_player/domain/models/pure_stage_config.dart';
import 'package:ace_music_player/domain/models/audio_effect_config.dart';
import 'package:ace_music_player/domain/models/window_preferences.dart';
import 'package:ace_music_player/core/platform/platform_service.dart';
import 'package:ace_music_player/domain/models/wallpaper_config.dart';
import 'package:ace_music_player/services/wallpaper/wallpaper_service.dart';

import 'dart:async';

import 'package:ace_music_player/domain/models/library_sort.dart';

import 'package:ace_music_player/domain/models/track.dart';
import 'package:ace_music_player/domain/models/lyric_document.dart';
import 'package:ace_music_player/domain/repositories/lyric_repository.dart';
import 'package:ace_music_player/services/audio/audio_player_service.dart';
import 'package:ace_music_player/domain/repositories/settings_repository.dart';
import 'package:ace_music_player/domain/models/playback_preferences.dart';

class FakeLyricRepository implements LyricRepository {
  List<String> directories = [];
  final calls = <(Track, List<String>)>[];
  LyricDocument? document;
  Future<LyricDocument?> Function(Track)? resolve;
  Object? loadError;
  @override
  Future<LyricDocument?> resolveForTrack(
    Track track, {
    List<String> additionalSearchDirectories = const [],
  }) async {
    calls.add((track, List.of(additionalSearchDirectories)));
    return resolve != null ? resolve!(track) : document;
  }

  @override
  Future<LyricDocument> loadFromFile(
    String filePath, {
    LyricSourceType sourceType = LyricSourceType.customBound,
  }) async {
    if (loadError != null) throw loadError!;
    return document!;
  }

  @override
  Future<List<String>> loadLyricDirectories() async => List.of(directories);
  @override
  Future<void> saveLyricDirectories(List<String> value) async {
    directories = List.of(value);
  }
}

class FakeSettingsRepository implements SettingsRepository {
  LibrarySortConfig librarySort = const LibrarySortConfig();
  @override
  Future<LibrarySortConfig> loadLibrarySortConfig() async => librarySort;
  @override
  Future<void> saveLibrarySortConfig(LibrarySortConfig config) async {
    librarySort = config;
  }

  PureStageConfig pureStage = PureStageConfig.defaults;
  @override
  Future<PureStageConfig> loadPureStageConfig() async => pureStage;
  @override
  Future<void> savePureStageConfig(PureStageConfig config) async {
    pureStage = config;
  }

  AudioEffectConfig audioEffect = AudioEffectConfig.defaults;
  WindowPreferences windowPreferences = WindowPreferences.defaults;
  @override
  Future<AudioEffectConfig> loadAudioEffectConfig() async => audioEffect;
  @override
  Future<void> saveAudioEffectConfig(AudioEffectConfig config) async {
    audioEffect = config;
  }

  @override
  Future<WindowPreferences> loadWindowPreferences() async => windowPreferences;
  @override
  Future<void> saveWindowPreferences(WindowPreferences preferences) async {
    windowPreferences = preferences;
  }

  List<String> lyricDirectories = [];
  @override
  Future<List<String>> loadLyricDirectories() async =>
      List.of(lyricDirectories);
  @override
  Future<void> saveLyricDirectories(List<String> directories) async {
    lyricDirectories = List.of(directories);
  }

  WallpaperConfig wallpaper = WallpaperConfig.defaults;
  @override
  Future<WallpaperConfig> loadWallpaperConfig() async => wallpaper;
  @override
  Future<void> saveWallpaperConfig(WallpaperConfig config) async {
    wallpaper = config;
  }

  PlaybackPreferences preferences = PlaybackPreferences();
  final playbackSaves = <PlaybackPreferences>[];
  @override
  Future<PlaybackPreferences> loadPlaybackPreferences() async => preferences;
  @override
  Future<void> savePlaybackPreferences(PlaybackPreferences value) async {
    playbackSaves.add(value);
    preferences = value;
  }
}

class FakeAudioPlayerService implements AudioPlayerService {
  final signalPaths = StreamController<AudioSignalPath>.broadcast(sync: true);
  final devices = StreamController<List<AudioOutputDevice>>.broadcast(
    sync: true,
  );
  @override
  Stream<AudioSignalPath> get signalPathStream => signalPaths.stream;
  @override
  Stream<List<AudioOutputDevice>> get audioDevicesStream => devices.stream;
  final deviceHistory = <String>[];
  final sharedOutputTargets = <({int? mixRate, double headroomDb})>[];
  @override
  Future<void> setSharedOutputTarget({
    int? mixSampleRate,
    double limiterHeadroomDb = 0.0,
  }) async {
    sharedOutputTargets.add((
      mixRate: mixSampleRate,
      headroomDb: limiterHeadroomDb,
    ));
  }

  final softwareVolumeHistory = <bool>[];
  final exclusiveCompensationHistory = <({double db, bool muted})>[];
  @override
  Future<void> setAudioDevice(String id) async {
    deviceHistory.add(id);
  }

  final headroomHistory = <double>[];
  final exclusiveHistory = <bool>[];
  @override
  Future<void> setDspHeadroom(double value) async {
    headroomHistory.add(value);
  }

  @override
  Future<void> setExclusiveAudio(
    bool value, {
    bool allowSoftwareVolume = true,
    double systemCompensationDb = 0.0,
    bool systemMuted = false,
    int? sharedMixSampleRate,
  }) async {
    softwareVolumeHistory.add(allowSoftwareVolume);
    exclusiveHistory.add(value);
    if (value) {
      exclusiveCompensationHistory.add((
        db: systemCompensationDb,
        muted: systemMuted,
      ));
    }
  }

  final compensationUpdates = <({double db, bool muted})>[];
  @override
  Future<void> setExclusiveSystemCompensation({
    double compensationDb = 0.0,
    bool muted = false,
  }) async {
    compensationUpdates.add((db: compensationDb, muted: muted));
  }

  final replayGainHistory = <bool>[];
  @override
  Future<void> setReplayGain(bool enabled) async {
    replayGainHistory.add(enabled);
  }

  String get appliedFilterGraph =>
      exclusiveHistory.lastOrNull == true ? '' : filterHistory.lastOrNull ?? '';
  final filterHistory = <String>[];
  @override
  Future<void> setAudioFilter(String filterGraph) async {
    filterHistory.add(filterGraph);
  }

  final positions = StreamController<Duration>.broadcast(sync: true);
  final durations = StreamController<Duration>.broadcast(sync: true);
  final playing = StreamController<bool>.broadcast(sync: true);
  final completed = StreamController<bool>.broadcast(sync: true);
  final volumes = StreamController<double>.broadcast(sync: true);
  final errors = StreamController<String>.broadcast(sync: true);
  final opened = <String>[];
  Duration? sought;
  double volume = 0;
  bool ducked = false;
  double get outputVolume => ducked ? volume * 0.25 : volume;
  bool isPlaying = false;
  bool fail = false;
  int stops = 0;
  final volumeHistory = <double>[];
  Future<void>? volumeGate;
  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Stream<Duration> get durationStream => durations.stream;
  @override
  Stream<bool> get playingStream => playing.stream;
  @override
  Stream<bool> get completedStream => completed.stream;
  @override
  Stream<double> get volumeStream => volumes.stream;
  @override
  Stream<String> get errorStream => errors.stream;
  @override
  Future<void> open(String path, {bool play = true}) async {
    if (fail) throw StateError('Missing file');
    opened.add(path);
    isPlaying = play;
    playing.add(play);
  }

  @override
  Future<void> play() async {
    isPlaying = true;
    playing.add(true);
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    playing.add(false);
  }

  @override
  Future<void> playOrPause() => isPlaying ? pause() : play();
  @override
  Future<void> seek(Duration value) async {
    sought = value;
    positions.add(value);
  }

  @override
  Future<void> setVolume(double value) async {
    volumeHistory.add(value);
    await volumeGate;
    volume = value;
    volumes.add(value);
  }

  @override
  Future<void> setDucked(bool value) async {
    ducked = value;
    volumes.add(volume);
  }

  @override
  Future<void> stop() async {
    stops++;
    isPlaying = false;
    playing.add(false);
  }

  @override
  Future<void> dispose() async {
    await Future.wait([
      signalPaths.close(),
      devices.close(),
      positions.close(),
      durations.close(),
      playing.close(),
      completed.close(),
      volumes.close(),
      errors.close(),
    ]);
  }
}

class FakeWallpaperService implements WallpaperService {
  String importedPath = '/imported/wallpaper.png';
  final colors = <String, int?>{};
  final calls = <String>[];
  final deleted = <String>[];
  @override
  Future<String> importWallpaper(String sourceFilePath) async => importedPath;
  @override
  Future<int?> extractDominantColor(String imagePath) async {
    calls.add(imagePath);
    return colors[imagePath];
  }

  @override
  Future<void> deleteWallpaperFile(String filePath) async {
    deleted.add(filePath);
  }
}

class FakeDesktopWindowController implements DesktopWindowController {
  final trayActions = StreamController<TrayAction>.broadcast(sync: true);
  @override
  Stream<TrayAction> get trayActionStream => trayActions.stream;
  @override
  Future<void> restore() async {
    calls.add('restore');
  }

  final minimizeRequests = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get minimizeRequestedStream => minimizeRequests.stream;
  @override
  Future<void> setInterceptMinimize(bool enabled) async {
    calls.add('interceptMinimize:$enabled');
  }

  @override
  Future<void> setMiniAlwaysOnTop(bool alwaysOnTop) async {
    calls.add('miniTop:$alwaysOnTop');
  }

  bool miniAlwaysOnTop = false;
  FakeDesktopWindowController({
    this.isDesktop = true,
    bool? supportsDesktopMini,
  }) : supportsDesktopMini = supportsDesktopMini ?? isDesktop;
  @override
  final bool supportsDesktopMini;
  @override
  final bool isDesktop;
  WindowPreferences preferences = WindowPreferences.defaults;
  final closeRequests = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get closeRequestedStream => closeRequests.stream;
  @override
  Future<void> setInterceptClose(bool enabled) async {
    if (isDesktop) calls.add('intercept:$enabled');
  }

  @override
  Future<void> enterDesktopMiniMode({bool alwaysOnTop = false}) async {
    if (isDesktop) calls.add('enterMini');
    miniAlwaysOnTop = alwaysOnTop;
  }

  @override
  Future<void> exitDesktopMiniMode() async {
    if (isDesktop) calls.add('exitMini');
  }

  @override
  Future<void> startMiniDrag() async {
    if (isDesktop) calls.add('dragMini');
  }

  @override
  Future<void> forceClose() async {
    if (isDesktop) calls.add('forceClose');
  }

  bool maximized = false;
  final calls = <String>[];
  @override
  Future<void> applyPreferences(WindowPreferences value) async {
    if (!isDesktop) return;
    calls.add('apply');
    preferences = value;
  }

  @override
  Future<bool> isMaximized() async => maximized;
  @override
  Future<void> minimize() async {
    if (isDesktop) calls.add('minimize');
  }

  @override
  Future<void> toggleMaximize() async {
    if (isDesktop) {
      calls.add('maximize');
      maximized = !maximized;
    }
  }

  @override
  Future<void> setBorderless(bool v) async {
    if (isDesktop) preferences = preferences.copyWith(borderless: v);
  }

  @override
  Future<void> setFullScreen(bool v) async {
    if (isDesktop) {
      calls.add('fullscreen:$v');
      preferences = preferences.copyWith(fullScreen: v);
    }
  }

  @override
  Future<void> setAlwaysOnTop(bool v) async {
    if (isDesktop) preferences = preferences.copyWith(alwaysOnTop: v);
  }

  @override
  Future<void> close() async {
    if (isDesktop) calls.add('close');
  }
}

class FakeAudioSessionMonitor implements AudioSessionMonitor {
  EndpointVolumeSnapshot endpoint = const EndpointVolumeSnapshot();
  final endpointQueries = <String?>[];
  @override
  Future<EndpointVolumeSnapshot> queryEndpointVolume({
    String? audioDeviceId,
  }) async {
    endpointQueries.add(audioDeviceId);
    return endpoint;
  }
}
