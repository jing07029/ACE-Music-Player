import 'package:material_ui/material_ui.dart';

const defaultAccentColorValue = 0xFFA8C7FA;
const accentColorPresets = [
  defaultAccentColorValue,
  0xFFC4B5FD,
  0xFFF9A8D4,
  0xFFFDA4AF,
  0xFFFCD89D,
  0xFF86EFAC,
  0xFF81E2DC,
  0xFF93C5FD,
];
ThemeData buildAppTheme(Color accentColor) {
  final scheme = ColorScheme.fromSeed(
    seedColor: accentColor,
    brightness: Brightness.dark,
  ).copyWith(primary: accentColor);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    textTheme: ThemeData.dark().textTheme.apply(
      bodyColor: Colors.white,
      displayColor: Colors.white,
      decorationColor: Colors.white,
    ),
    fontFamilyFallback: const [
      'Microsoft YaHei UI',
      'PingFang SC',
      'Noto Sans CJK SC',
      'sans-serif',
    ],
    sliderTheme: SliderThemeData(
      activeTrackColor: accentColor,
      thumbColor: accentColor,
      trackHeight: 3,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.black.withValues(alpha: 0.28),
      side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    listTileTheme: ListTileThemeData(
      selectedColor: accentColor,
      textColor: Colors.white,
      iconColor: Colors.white70,
    ),
  );
}
