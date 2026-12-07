import 'package:material_ui/material_ui.dart';

import 'presentation/shell/app_shell.dart';

class AceMusicPlayerApp extends StatelessWidget {
  const AceMusicPlayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ACE Music Player',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFA8C7FA),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: Colors.transparent,
        fontFamilyFallback: const [
          'Microsoft YaHei UI',
          'PingFang SC',
          'Noto Sans CJK SC',
          'sans-serif',
        ],
      ),
      home: const AppShell(),
    );
  }
}
