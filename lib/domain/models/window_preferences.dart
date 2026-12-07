class WindowPreferences {
  const WindowPreferences({
    this.borderless = false,
    this.fullScreen = false,
    this.alwaysOnTop = false,
  });
  static const defaults = WindowPreferences();
  final bool borderless, fullScreen, alwaysOnTop;
  WindowPreferences copyWith({
    bool? borderless,
    bool? fullScreen,
    bool? alwaysOnTop,
  }) => WindowPreferences(
    borderless: borderless ?? this.borderless,
    fullScreen: fullScreen ?? this.fullScreen,
    alwaysOnTop: alwaysOnTop ?? this.alwaysOnTop,
  );
  Map<String, dynamic> toJson() => {
    'borderless': borderless,
    'fullScreen': fullScreen,
    'alwaysOnTop': alwaysOnTop,
  };
  factory WindowPreferences.fromJson(Map<String, dynamic> json) =>
      WindowPreferences(
        borderless: json['borderless'] == true,
        fullScreen: json['fullScreen'] == true,
        alwaysOnTop: json['alwaysOnTop'] == true,
      );
  @override
  bool operator ==(Object other) =>
      other is WindowPreferences &&
      borderless == other.borderless &&
      fullScreen == other.fullScreen &&
      alwaysOnTop == other.alwaysOnTop;
  @override
  int get hashCode => Object.hash(borderless, fullScreen, alwaysOnTop);
}
