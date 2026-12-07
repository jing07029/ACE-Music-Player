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
