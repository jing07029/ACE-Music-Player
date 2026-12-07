class WindowPreferences {
  const WindowPreferences({
    this.minimizeToDesktopWidgetOnMinimize = false,
    this.miniWidgetAlwaysOnTop = false,
    this.borderless = false,
    this.fullScreen = false,
    this.alwaysOnTop = false,
    this.minimizeToDesktopWidgetOnClose = false,
  });
  static const defaults = WindowPreferences();
  final bool minimizeToDesktopWidgetOnMinimize;
  final bool miniWidgetAlwaysOnTop;
  final bool borderless, fullScreen, alwaysOnTop;

  /// Retained for compatibility with saved settings from older versions.
  final bool minimizeToDesktopWidgetOnClose;
  WindowPreferences copyWith({
    bool? minimizeToDesktopWidgetOnMinimize,
    bool? miniWidgetAlwaysOnTop,
    bool? borderless,
    bool? fullScreen,
    bool? alwaysOnTop,
    bool? minimizeToDesktopWidgetOnClose,
  }) => WindowPreferences(
    minimizeToDesktopWidgetOnMinimize:
        minimizeToDesktopWidgetOnMinimize ??
        this.minimizeToDesktopWidgetOnMinimize,
    miniWidgetAlwaysOnTop: miniWidgetAlwaysOnTop ?? this.miniWidgetAlwaysOnTop,
    borderless: borderless ?? this.borderless,
    fullScreen: fullScreen ?? this.fullScreen,
    alwaysOnTop: alwaysOnTop ?? this.alwaysOnTop,
    minimizeToDesktopWidgetOnClose:
        minimizeToDesktopWidgetOnClose ?? this.minimizeToDesktopWidgetOnClose,
  );
  Map<String, dynamic> toJson() => {
    'minimizeToDesktopWidgetOnMinimize': minimizeToDesktopWidgetOnMinimize,
    'miniWidgetAlwaysOnTop': miniWidgetAlwaysOnTop,
    'borderless': borderless,
    'fullScreen': fullScreen,
    'alwaysOnTop': alwaysOnTop,
    'minimizeToDesktopWidgetOnClose': minimizeToDesktopWidgetOnClose,
  };
  factory WindowPreferences.fromJson(Map<String, dynamic> json) =>
      WindowPreferences(
        minimizeToDesktopWidgetOnMinimize:
            json['minimizeToDesktopWidgetOnMinimize'] == true,
        miniWidgetAlwaysOnTop: json['miniWidgetAlwaysOnTop'] == true,
        borderless: json['borderless'] == true,
        fullScreen: json['fullScreen'] == true,
        alwaysOnTop: json['alwaysOnTop'] == true,
        minimizeToDesktopWidgetOnClose:
            json['minimizeToDesktopWidgetOnClose'] == true,
      );
  @override
  bool operator ==(Object other) =>
      other is WindowPreferences &&
      minimizeToDesktopWidgetOnMinimize ==
          other.minimizeToDesktopWidgetOnMinimize &&
      miniWidgetAlwaysOnTop == other.miniWidgetAlwaysOnTop &&
      borderless == other.borderless &&
      fullScreen == other.fullScreen &&
      alwaysOnTop == other.alwaysOnTop &&
      minimizeToDesktopWidgetOnClose == other.minimizeToDesktopWidgetOnClose;
  @override
  int get hashCode => Object.hash(
    minimizeToDesktopWidgetOnMinimize,
    miniWidgetAlwaysOnTop,
    borderless,
    fullScreen,
    alwaysOnTop,
    minimizeToDesktopWidgetOnClose,
  );
}
