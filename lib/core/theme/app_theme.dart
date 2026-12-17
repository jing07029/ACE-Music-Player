import 'package:material_ui/material_ui.dart';

/// Refined Rhine-Lab warm gold & Folia luminous pastel palette.
const defaultAccentColorValue = 0xFFE5C07B;
const accentColorPresets = [
  defaultAccentColorValue, // 莱茵琥珀金
  0xFFA8C7FA, // 星河冰蓝
  0xFFC4B5FD, // 丁香流光
  0xFFF9A8D4, // 樱雾浅粉
  0xFF81E2DC, // 极光青瓷
  0xFF86EFAC, // 翠微浅绿
  0xFFFDA4AF, // 珊瑚晚霞
  0xFFCBD5E1, // 银灰终端
];

ThemeData buildAppTheme(Color accentColor) {
  final scheme = ColorScheme.fromSeed(
    seedColor: accentColor,
    brightness: Brightness.dark,
  ).copyWith(primary: accentColor, surface: const Color(0xFF0E131B));
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    dividerColor: Colors.white.withValues(alpha: 0.10),
    textTheme: ThemeData.dark().textTheme.apply(
      bodyColor: const Color(0xFFF0EEE8),
      displayColor: const Color(0xFFF5F3EE),
      decorationColor: const Color(0xFFF0EEE8),
    ),
    fontFamilyFallback: const [
      'Microsoft YaHei UI',
      'PingFang SC',
      'Noto Sans CJK SC',
      'sans-serif',
    ],
    sliderTheme: SliderThemeData(
      activeTrackColor: accentColor,
      inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
      thumbColor: const Color(0xFFF5F3EE),
      overlayColor: accentColor.withValues(alpha: 0.16),
      trackHeight: 2.5,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white.withValues(alpha: 0.04),
      selectedColor: accentColor.withValues(alpha: 0.18),
      side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      labelStyle: const TextStyle(fontSize: 12, color: Color(0xFFE6E4DF)),
      showCheckmark: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFFF2EFE9),
        foregroundColor: const Color(0xFF0E1218),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
          letterSpacing: 0.2,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.04),
        foregroundColor: const Color(0xFFE8E6E1),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        textStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xFFDAD8D2),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        textStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12.5),
      ),
    ),
    listTileTheme: ListTileThemeData(
      selectedColor: accentColor,
      textColor: const Color(0xFFF0EEE8),
      iconColor: const Color(0xFFB5B3AD),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Color(0xFF0E1218)
            : const Color(0xFFB8B6B0),
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? accentColor
            : Colors.white.withValues(alpha: 0.12),
      ),
      trackOutlineColor: WidgetStateProperty.all(
        Colors.white.withValues(alpha: 0.16),
      ),
    ),
  );
}
