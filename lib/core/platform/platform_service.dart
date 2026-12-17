import '../../domain/models/window_preferences.dart';

import 'dart:io';
import 'dart:async';

import 'package:flutter/services.dart';

import 'package:window_manager/window_manager.dart';

abstract final class PlatformService {
  static bool get isDesktop =>
      Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  static bool get supportsDesktopMini => Platform.isWindows;

  static bool get isAndroid => Platform.isAndroid;

  static bool get isMobile => Platform.isAndroid || Platform.isIOS;

  static Future<void> initWindow() async {
    if (!isDesktop) return;
    final window = WindowManager.instance.getCurrent();
    if (window == null) {
      throw StateError('Desktop window is unavailable during initialization.');
    }
    window.title = 'ACE Music Player';
    window.setSize(const Size(1180, 740).toNative(), false);
    if (!Platform.isWindows) {
      window.minimumSize = const Size(920, 620).toNative();
    }
    window.center();
    window.show();
    window.focus();
  }
}

enum TrayAction { restore, togglePlayPause, nextTrack, toggleMini, quit }

abstract interface class DesktopWindowController {
  Stream<TrayAction> get trayActionStream;
  Future<void> restore();
  bool get isDesktop;
  bool get supportsDesktopMini;
  Stream<void> get closeRequestedStream;
  Stream<void> get minimizeRequestedStream;
  Future<void> setInterceptMinimize(bool enabled);
  Future<void> setMiniAlwaysOnTop(bool alwaysOnTop);
  Future<void> setInterceptClose(bool enabled);
  Future<void> enterDesktopMiniMode({bool alwaysOnTop = false});
  Future<void> exitDesktopMiniMode();
  Future<void> startMiniDrag();
  Future<void> forceClose();
  Future<void> applyPreferences(WindowPreferences preferences);
  Future<bool> isMaximized();
  Future<void> minimize();
  Future<void> toggleMaximize();
  Future<void> setBorderless(bool borderless);
  Future<void> setFullScreen(bool fullScreen);
  Future<void> setAlwaysOnTop(bool alwaysOnTop);
  Future<void> close();
}

class NativeDesktopWindowController implements DesktopWindowController {
  NativeDesktopWindowController() {
    if (Platform.isWindows) {
      _miniChannel.setMethodCallHandler((call) async {
        if (call.method == 'onMinimizeRequested') _minimizeRequests.add(null);
        if (call.method == 'onCloseRequested') _closeRequests.add(null);
        final action = switch (call.method) {
          'onTrayRestoreRequested' => TrayAction.restore,
          'onTrayTogglePlayPause' => TrayAction.togglePlayPause,
          'onTrayNextTrack' => TrayAction.nextTrack,
          'onTrayToggleMini' => TrayAction.toggleMini,
          'onTrayQuitRequested' || 'onForceQuitRequested' => TrayAction.quit,
          _ => null,
        };
        if (action != null) _trayActions.add(action);
      });
    }
  }
  final _trayActions = StreamController<TrayAction>.broadcast(sync: true);
  @override
  Stream<TrayAction> get trayActionStream => _trayActions.stream;
  @override
  Future<void> restore() async {
    if (!isDesktop) return;
    if (_window.isMinimized) _window.restore();
    _window.show();
    _window.focus();
  }

  static const _miniChannel = MethodChannel('ace_music_player/desktop_mini');
  final _minimizeRequests = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get minimizeRequestedStream => _minimizeRequests.stream;
  @override
  Future<void> setInterceptMinimize(bool enabled) =>
      _invokeMini('setInterceptMinimize', enabled);
  @override
  Future<void> setMiniAlwaysOnTop(bool alwaysOnTop) =>
      _invokeMini('setMiniAlwaysOnTop', alwaysOnTop);
  final _closeRequests = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get closeRequestedStream => _closeRequests.stream;
  Future<void> _invokeMini(String method, [Object? arguments]) async {
    if (!Platform.isWindows) return;
    try {
      await _miniChannel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // The native runner is absent in Flutter unit/widget tests.
    }
  }

  void dispose() {
    if (Platform.isWindows) _miniChannel.setMethodCallHandler(null);
    unawaited(_trayActions.close());
    unawaited(_closeRequests.close());
    unawaited(_minimizeRequests.close());
  }

  @override
  Future<void> setInterceptClose(bool enabled) =>
      _invokeMini('setInterceptClose', enabled);
  @override
  Future<void> enterDesktopMiniMode({bool alwaysOnTop = false}) async {
    if (!Platform.isWindows) return;
    await _invokeMini('enterDesktopMiniMode', alwaysOnTop);
  }

  @override
  Future<void> exitDesktopMiniMode() async {
    if (!Platform.isWindows) return;
    await _invokeMini('exitDesktopMiniMode');
  }

  @override
  Future<void> startMiniDrag() => _invokeMini('startDrag');
  @override
  Future<void> forceClose() async {
    if (Platform.isWindows) {
      await _invokeMini('forceClose');
    } else {
      await close();
    }
  }

  bool _borderless = false;
  @override
  bool get isDesktop => PlatformService.isDesktop;
  @override
  bool get supportsDesktopMini => PlatformService.supportsDesktopMini;
  Window get _window =>
      WindowManager.instance.getCurrent() ??
      (throw StateError('Desktop window is unavailable.'));
  @override
  Future<void> applyPreferences(WindowPreferences preferences) async {
    if (!isDesktop) return;
    await setBorderless(preferences.borderless);
    await setFullScreen(preferences.fullScreen);
    await setAlwaysOnTop(preferences.alwaysOnTop);
  }

  @override
  Future<bool> isMaximized() async => isDesktop && _window.isMaximized;
  @override
  Future<void> minimize() async {
    if (!isDesktop) return;
    _window.minimize();
  }

  @override
  Future<void> toggleMaximize() async {
    if (!isDesktop) return;
    final window = _window;
    window.isMaximized ? window.unmaximize() : window.maximize();
  }

  @override
  Future<void> setBorderless(bool borderless) async {
    if (!isDesktop) return;
    _borderless = borderless;
    _window.titleBarStyle = borderless
        ? TitleBarStyle.hidden
        : TitleBarStyle.normal;
  }

  @override
  Future<void> setFullScreen(bool fullScreen) async {
    if (!isDesktop) return;
    _window.isFullScreen = fullScreen;
    if (!fullScreen) await setBorderless(_borderless);
  }

  @override
  Future<void> setAlwaysOnTop(bool alwaysOnTop) async {
    if (!isDesktop) return;
    _window.isAlwaysOnTop = alwaysOnTop;
  }

  @override
  Future<void> close() async {
    if (!isDesktop) return;
    _window.close();
  }
}
