import '../../domain/models/window_preferences.dart';

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

abstract final class PlatformService {
  static bool get isDesktop =>
      Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  static bool get isMobile => Platform.isAndroid || Platform.isIOS;

  static Future<void> initWindow() async {
    if (!isDesktop) return;
    final window = WindowManager.instance.getCurrent();
    if (window == null) {
      throw StateError('Desktop window is unavailable during initialization.');
    }
    window.title = 'ACE Music Player';
    window.setSize(const Size(1180, 740).toNative(), false);
    // Follow T001's explicit minimum size for this scaffold.
    window.minimumSize = const Size(920, 620).toNative();
    window.center();
    window.show();
    window.focus();
  }
}

abstract interface class DesktopWindowController {
  bool get isDesktop;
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
  bool _borderless = false;
  @override
  bool get isDesktop => PlatformService.isDesktop;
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
