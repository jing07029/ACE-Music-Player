import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/platform_service.dart';
import '../../domain/models/window_preferences.dart';
import 'playback_provider.dart';

final desktopWindowControllerProvider = Provider<DesktopWindowController>(
  (ref) => NativeDesktopWindowController(),
);
final windowProvider = NotifierProvider<WindowNotifier, WindowState>(
  WindowNotifier.new,
);

class WindowState {
  const WindowState({
    this.preferences = WindowPreferences.defaults,
    this.isMaximized = false,
    this.errorMessage,
  });
  final WindowPreferences preferences;
  final bool isMaximized;
  final String? errorMessage;
}

class WindowNotifier extends Notifier<WindowState> {
  int _revision = 0;
  Future<void> _pending = Future.value();
  late DesktopWindowController _controller;
  @override
  WindowState build() {
    _controller = ref.read(desktopWindowControllerProvider);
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
    state = WindowState(preferences: prefs, isMaximized: state.isMaximized);
    final settings = ref.read(settingsRepositoryProvider);
    return _run(() async {
      await _controller.applyPreferences(prefs);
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
  Future<void> minimize() => _run(_controller.minimize);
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
  Future<void> close() => _run(_controller.close);
}
