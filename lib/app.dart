import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'presentation/providers/wallpaper_provider.dart';
import 'presentation/shell/app_shell.dart';

class AceMusicPlayerApp extends ConsumerWidget {
  const AceMusicPlayerApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: 'ACE Music Player',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(
      Color(
        ref.watch(wallpaperProvider.select((s) => s.effectiveAccentColorValue)),
      ),
    ),
    home: const AppShell(),
  );
}
