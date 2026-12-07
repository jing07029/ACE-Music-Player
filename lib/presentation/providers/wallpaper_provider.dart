import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/models/wallpaper_config.dart';
import '../../services/wallpaper/wallpaper_service.dart';
import 'playback_provider.dart';

final wallpaperServiceProvider = Provider<WallpaperService>(
  (ref) => DefaultWallpaperService(),
);
final wallpaperProvider = NotifierProvider<WallpaperNotifier, WallpaperState>(
  WallpaperNotifier.new,
);

class WallpaperState {
  WallpaperState({
    WallpaperConfig? config,
    this.effectiveAccentColorValue = defaultAccentColorValue,
    this.isImporting = false,
    this.noticeMessage,
    this.errorMessage,
  }) : config = config ?? WallpaperConfig.defaults;
  final WallpaperConfig config;
  final int effectiveAccentColorValue;
  final bool isImporting;
  final String? noticeMessage, errorMessage;
}

class WallpaperNotifier extends Notifier<WallpaperState> {
  final _colors = <String, Future<int?>>{};
  Future<void> _pendingSave = Future.value();
  late Future<void> _ready;
  int _revision = 0;
  int _colorRevision = 0;
  @override
  WallpaperState build() {
    ref.listen(
      playbackProvider.select((s) => s.currentTrack?.coverCachePath),
      (_, next) => unawaited(_refreshAccent()),
    );
    final revision = _revision;
    _ready = Future.microtask(() async {
      try {
        var config = await ref
            .read(settingsRepositoryProvider)
            .loadWallpaperConfig();
        if (config.mode == WallpaperMode.customImage &&
            (config.imagePath == null ||
                !await File(config.imagePath!).exists())) {
          config = config.copyWith(mode: WallpaperMode.defaultGradient);
        }
        if (!ref.mounted || revision != _revision) return;
        state = WallpaperState(config: config);
        await _refreshAccent();
      } catch (error) {
        if (ref.mounted) reportError(error);
      }
    });
    return WallpaperState();
  }

  Future<void> _refreshAccent() async {
    if (!ref.mounted) return;
    final ticket = ++_colorRevision;
    final config = state.config;
    final cover = ref.read(playbackProvider).currentTrack?.coverCachePath;
    final path = config.enableDynamicCoverTint && cover != null
        ? cover
        : config.accentColorValue == null &&
              config.mode == WallpaperMode.customImage
        ? config.imagePath
        : null;
    var color = config.accentColorValue ?? defaultAccentColorValue;
    if (path != null) {
      try {
        color =
            await (_colors[path] ??= ref
                .read(wallpaperServiceProvider)
                .extractDominantColor(path)) ??
            color;
      } catch (_) {
        _colors.remove(path);
      }
    }
    if (!ref.mounted || ticket != _colorRevision) return;
    state = WallpaperState(
      config: state.config,
      effectiveAccentColorValue: color,
      isImporting: state.isImporting,
      noticeMessage: state.noticeMessage,
      errorMessage: state.errorMessage,
    );
  }

  Future<void> _update(WallpaperConfig config, {String? notice}) async {
    ++_revision;
    state = WallpaperState(
      config: config,
      effectiveAccentColorValue: state.effectiveAccentColorValue,
      isImporting: state.isImporting,
      noticeMessage: notice,
    );
    final settings = ref.read(settingsRepositoryProvider);
    _pendingSave = _pendingSave
        .then((_) => settings.saveWallpaperConfig(config))
        .catchError((Object error) {
          if (ref.mounted) reportError(error);
        });
    await Future.wait([_pendingSave, _refreshAccent()]);
  }

  Future<void> setMode(WallpaperMode mode) =>
      _update(state.config.copyWith(mode: mode));
  Future<void> setBlurSigma(double value) =>
      _update(state.config.copyWith(blurSigma: value));
  Future<void> setScrimOpacity(double value) =>
      _update(state.config.copyWith(scrimOpacity: value));
  Future<void> setAccentColor(int? value) =>
      _update(state.config.copyWith(accentColorValue: value));
  Future<void> setEnableDynamicCoverTint(bool value) =>
      _update(state.config.copyWith(enableDynamicCoverTint: value));
  Future<void> importCustomWallpaper(String sourcePath) async {
    await _ready;
    if (!ref.mounted || state.isImporting) return;
    final service = ref.read(wallpaperServiceProvider);
    state = WallpaperState(
      config: state.config,
      effectiveAccentColorValue: state.effectiveAccentColorValue,
      isImporting: true,
    );
    try {
      final path = await service.importWallpaper(sourcePath);
      if (!ref.mounted) return;
      await _update(
        state.config.copyWith(mode: WallpaperMode.customImage, imagePath: path),
        notice: '壁纸已导入',
      );
    } catch (error) {
      if (ref.mounted) reportError(error);
    } finally {
      if (ref.mounted) {
        state = WallpaperState(
          config: state.config,
          effectiveAccentColorValue: state.effectiveAccentColorValue,
          noticeMessage: state.noticeMessage,
          errorMessage: state.errorMessage,
        );
      }
    }
  }

  Future<void> clearCustomWallpaper() async {
    await _ready;
    if (!ref.mounted || state.isImporting) return;
    final path = state.config.imagePath;
    final service = ref.read(wallpaperServiceProvider);
    await _update(
      state.config.copyWith(
        imagePath: null,
        mode: state.config.mode == WallpaperMode.customImage
            ? WallpaperMode.defaultGradient
            : state.config.mode,
      ),
    );
    try {
      if (ref.mounted &&
          state.errorMessage == null &&
          !state.isImporting &&
          path != null &&
          state.config.imagePath != path) {
        await service.deleteWallpaperFile(path);
      }
    } catch (error) {
      if (ref.mounted) reportError(error);
    }
  }

  Future<void> resetDefaults() async {
    await _ready;
    if (!ref.mounted || state.isImporting) return;
    final path = state.config.imagePath;
    final service = ref.read(wallpaperServiceProvider);
    await _update(WallpaperConfig.defaults, notice: '已恢复默认');
    try {
      if (ref.mounted &&
          state.errorMessage == null &&
          !state.isImporting &&
          path != null &&
          state.config.imagePath != path) {
        await service.deleteWallpaperFile(path);
      }
    } catch (error) {
      if (ref.mounted) reportError(error);
    }
  }

  void reportError(Object error) => state = WallpaperState(
    config: state.config,
    effectiveAccentColorValue: state.effectiveAccentColorValue,
    isImporting: state.isImporting,
    errorMessage: '壁纸操作失败：$error',
  );
}
