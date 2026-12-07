import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'presentation/providers/wallpaper_provider.dart';
import 'presentation/shell/app_shell.dart';

class AceMusicPlayerApp extends ConsumerWidget {
  const AceMusicPlayerApp({super.key, this.excludeWindowsSemantics});

  /// Override for tests. In real Windows desktop runs, excludes Flutter's
  /// Windows AccessibilityBridge tree updates to work around the upstream
  /// Flutter 3.50.2 null-dereference crash (`flutter_windows.dll+0x3d116`)
  /// triggered when UIAutomationCore queries rapidly changing playback UI.
  final bool? excludeWindowsSemantics;

  bool get _shouldExcludeSemantics =>
      excludeWindowsSemantics ??
      (Platform.isWindows && !Platform.environment.containsKey('FLUTTER_TEST'));

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: 'ACE Music Player',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(
      Color(
        ref.watch(wallpaperProvider.select((s) => s.effectiveAccentColorValue)),
      ),
    ),
    builder: (context, child) {
      if (child == null) return const SizedBox.shrink();
      if (!_shouldExcludeSemantics) return child;
      return ExcludeSemantics(child: child);
    },
    home: const AppShell(),
  );
}
