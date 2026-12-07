import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/platform_service.dart';
import '../../domain/models/window_preferences.dart';
import 'playback_provider.dart';

final desktopWindowControllerProvider = Provider<DesktopWindowController>((
  ref,
) {
  final controller = NativeDesktopWindowController();
  ref.onDispose(controller.dispose);
  return controller;
});
final windowProvider = NotifierProvider<WindowNotifier, WindowState>(
  WindowNotifier.new,
);

class WindowState {
  const WindowState({
    this.preferences = WindowPreferences.defaults,
    this.isMaximized = false,
    this.isDesktopMiniMode = false,
    this.errorMessage,
  });
  final WindowPreferences preferences;
  final bool isMaximized;
  final bool isDesktopMiniMode;
  final String? errorMessage;
}

class WindowNotifier extends Notifier<WindowState> {
  int _revision = 0;
  Future<void> _pending = Future.value();
  late DesktopWindowController _controller;
  @override
  WindowState build() {
    _controller = ref.read(desktopWindowControllerProvider);
    final subscription = _controller.closeRequestedStream.listen((_) {
      unawaited(close());
    });
    ref.onDispose(() => unawaited(subscription.cancel()));
    final minimizeSubscription = _controller.minimizeRequestedStream.listen((
      _,
    ) {
      unawaited(minimize());
    });
    ref.onDispose(() => unawaited(minimizeSubscription.cancel()));
    final tray = _controller.trayActionStream.listen((action) {
      unawaited(_handleTray(action));
    });
    ref.onDispose(() => unawaited(tray.cancel()));
    final revision = _revision;
    _pending = Future.microtask(() async {
      try {
        final prefs = await ref
            .read(settingsRepositoryProvider)
            .loadWindowPreferences();
        if (!ref.mounted || revision != _revision || !_controller.isDesktop) {
          return;
        }
        await _controller.applyPreferences(prefs);
        await _controller.setInterceptClose(
          prefs.minimizeToDesktopWidgetOnClose,
        );
        await _controller.setInterceptMinimize(
          prefs.minimizeToDesktopWidgetOnMinimize,
        );
        await _controller.setMiniAlwaysOnTop(prefs.miniWidgetAlwaysOnTop);
        final maximized = await _controller.isMaximized();
        if (ref.mounted && revision == _revision) {
          state = WindowState(preferences: prefs, isMaximized: maximized);
        }
      } catch (error) {
        _error(error);
      }
    });
    return const WindowState();
  }

  void _error(Object error) {
    if (ref.mounted) {
      state = WindowState(
        preferences: state.preferences,
        isMaximized: state.isMaximized,
        isDesktopMiniMode: state.isDesktopMiniMode,
        errorMessage: '窗口操作失败：$error',
      );
    }
  }

  Future<void> _run(Future<void> Function() action) {
    if (!_controller.isDesktop) return Future.value();
    _pending = _pending.then((_) async {
      if (!ref.mounted) return;
      try {
        await action();
      } catch (error) {
        _error(error);
      }
    });
    return _pending;
  }

  Future<void> _update(WindowPreferences prefs) {
    if (!_controller.isDesktop) return Future.value();
    ++_revision;
    state = WindowState(
      preferences: prefs,
      isMaximized: state.isMaximized,
      isDesktopMiniMode: state.isDesktopMiniMode,
    );
    final settings = ref.read(settingsRepositoryProvider);
    return _run(() async {
      if (!state.isDesktopMiniMode) await _controller.applyPreferences(prefs);
      await _controller.setInterceptClose(prefs.minimizeToDesktopWidgetOnClose);
      await _controller.setInterceptMinimize(
        prefs.minimizeToDesktopWidgetOnMinimize,
      );
      await _controller.setMiniAlwaysOnTop(prefs.miniWidgetAlwaysOnTop);
      await settings.saveWindowPreferences(prefs);
    });
  }

  Future<void> setBorderless(bool v) =>
      _update(state.preferences.copyWith(borderless: v));
  Future<void> setFullScreen(bool v) =>
      _update(state.preferences.copyWith(fullScreen: v));
  Future<void> toggleFullScreen() =>
      setFullScreen(!state.preferences.fullScreen);
  Future<void> exitFullScreen() =>
      state.preferences.fullScreen ? setFullScreen(false) : Future.value();
  Future<void> setAlwaysOnTop(bool v) =>
      _update(state.preferences.copyWith(alwaysOnTop: v));
  Future<void> setMinimizeToDesktopWidgetOnMinimize(bool enabled) => _update(
    state.preferences.copyWith(minimizeToDesktopWidgetOnMinimize: enabled),
  );
  Future<void> setMiniAlwaysOnTop(bool enabled) =>
      _update(state.preferences.copyWith(miniWidgetAlwaysOnTop: enabled));
  Future<void> minimize() =>
      state.preferences.minimizeToDesktopWidgetOnMinimize &&
          !state.isDesktopMiniMode
      ? enterDesktopMiniMode()
      : _run(_controller.minimize);
  Future<void> toggleMaximize() => _run(() async {
    await _controller.toggleMaximize();
    final maximized = await _controller.isMaximized();
    if (ref.mounted) {
      state = WindowState(
        preferences: state.preferences,
        isMaximized: maximized,
      );
    }
  });
  Future<void> setMinimizeToDesktopWidgetOnClose(bool enabled) => _update(
    state.preferences.copyWith(minimizeToDesktopWidgetOnClose: enabled),
  );
  Future<void> enterDesktopMiniMode() => _run(() async {
    if (state.isDesktopMiniMode) return;
    if (state.preferences.fullScreen) {
      await _controller.setFullScreen(false);
      final prefs = state.preferences.copyWith(fullScreen: false);
      await ref.read(settingsRepositoryProvider).saveWindowPreferences(prefs);
      if (!ref.mounted) return;
      state = WindowState(preferences: prefs, isMaximized: state.isMaximized);
    }
    // Switch Flutter UI to DesktopMiniWidget before shrinking HWND to 350x88
    // to prevent any single-frame layout overflow flash from AppShell.
    if (ref.mounted) {
      state = WindowState(
        preferences: state.preferences,
        isMaximized: state.isMaximized,
        isDesktopMiniMode: true,
      );
    }
    try {
      await _controller.enterDesktopMiniMode(
        alwaysOnTop: state.preferences.miniWidgetAlwaysOnTop,
      );
    } catch (_) {
      if (ref.mounted) {
        state = WindowState(
          preferences: state.preferences,
          isMaximized: state.isMaximized,
        );
      }
      rethrow;
    }
  });
  Future<void> exitDesktopMiniMode() => _run(() async {
    if (!state.isDesktopMiniMode) return;
    await _controller.exitDesktopMiniMode();
    await _controller.setBorderless(state.preferences.borderless);
    await _controller.setAlwaysOnTop(state.preferences.alwaysOnTop);
    final maximized = await _controller.isMaximized();
    if (ref.mounted) {
      state = WindowState(
        preferences: state.preferences,
        isMaximized: maximized,
      );
    }
  });
  Future<void> startMiniDrag() => _run(_controller.startMiniDrag);
  Future<void> _handleTray(TrayAction action) async {
    switch (action) {
      case TrayAction.restore:
        await exitDesktopMiniMode();
        await _run(_controller.restore);
      case TrayAction.togglePlayPause:
        await ref.read(playbackProvider.notifier).togglePlayPause();
      case TrayAction.nextTrack:
        await ref.read(playbackProvider.notifier).next();
      case TrayAction.toggleMini:
        if (state.isDesktopMiniMode) {
          await exitDesktopMiniMode();
        } else {
          await enterDesktopMiniMode();
        }
      case TrayAction.quit:
        await forceClose();
    }
  }

  Future<void> forceClose() => _run(() async {
    try {
      await ref
          .read(audioPlayerServiceProvider)
          .stop()
          .timeout(const Duration(milliseconds: 300));
    } catch (_) {
      // Native process termination remains the fallback if audio is unresponsive.
    }
    await _controller.forceClose();
  });
  Future<void> close() =>
      state.preferences.minimizeToDesktopWidgetOnClose &&
          !state.isDesktopMiniMode
      ? enterDesktopMiniMode()
      : forceClose();
}
