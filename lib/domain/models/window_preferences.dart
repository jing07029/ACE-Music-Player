class WindowPreferences {
  const WindowPreferences({
    this.borderless = false,
    this.fullScreen = false,
    this.alwaysOnTop = false,
    this.minimizeToDesktopWidgetOnClose = false,
  });
  static const defaults = WindowPreferences();
  final bool borderless, fullScreen, alwaysOnTop;
  final bool minimizeToDesktopWidgetOnClose;
  WindowPreferences copyWith({
    bool? borderless,
    bool? fullScreen,
    bool? alwaysOnTop,
    bool? minimizeToDesktopWidgetOnClose,
  }) => WindowPreferences(
    borderless: borderless ?? this.borderless,
    fullScreen: fullScreen ?? this.fullScreen,
    alwaysOnTop: alwaysOnTop ?? this.alwaysOnTop,
    minimizeToDesktopWidgetOnClose:
        minimizeToDesktopWidgetOnClose ?? this.minimizeToDesktopWidgetOnClose,
  );
  Map<String, dynamic> toJson() => {
    'borderless': borderless,
    'fullScreen': fullScreen,
    'alwaysOnTop': alwaysOnTop,
    'minimizeToDesktopWidgetOnClose': minimizeToDesktopWidgetOnClose,
  };
  factory WindowPreferences.fromJson(Map<String, dynamic> json) =>
      WindowPreferences(
        borderless: json['borderless'] == true,
        fullScreen: json['fullScreen'] == true,
        alwaysOnTop: json['alwaysOnTop'] == true,
        minimizeToDesktopWidgetOnClose:
            json['minimizeToDesktopWidgetOnClose'] == true,
      );
  @override
  bool operator ==(Object other) =>
      other is WindowPreferences &&
      borderless == other.borderless &&
      fullScreen == other.fullScreen &&
      alwaysOnTop == other.alwaysOnTop &&
      minimizeToDesktopWidgetOnClose == other.minimizeToDesktopWidgetOnClose;
  @override
  int get hashCode => Object.hash(
    borderless,
    fullScreen,
    alwaysOnTop,
    minimizeToDesktopWidgetOnClose,
  );
}
