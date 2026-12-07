enum PureStageStyle {
  zen,
  stream,
  vinylCard;

  String get storageKey => name;
  String get displayName => switch (this) {
    zen => '极简壁纸',
    stream => '流光歌词',
    vinylCard => '黑胶心象',
  };
  static PureStageStyle fromStorageKey(String? key) =>
      values.where((v) => v.storageKey == key).firstOrNull ?? zen;
}

class PureStageConfig {
  const PureStageConfig({
    this.style = PureStageStyle.zen,
    this.crispWallpaper = true,
    this.autoHideHud = true,
  });
  static const defaults = PureStageConfig();
  final PureStageStyle style;
  final bool crispWallpaper, autoHideHud;
  PureStageConfig copyWith({
    PureStageStyle? style,
    bool? crispWallpaper,
    bool? autoHideHud,
  }) => PureStageConfig(
    style: style ?? this.style,
    crispWallpaper: crispWallpaper ?? this.crispWallpaper,
    autoHideHud: autoHideHud ?? this.autoHideHud,
  );
  Map<String, dynamic> toJson() => {
    'style': style.storageKey,
    'crispWallpaper': crispWallpaper,
    'autoHideHud': autoHideHud,
  };
  factory PureStageConfig.fromJson(Map<String, dynamic> json) =>
      PureStageConfig(
        style: PureStageStyle.fromStorageKey(
          json['style'] is String ? json['style'] as String : null,
        ),
        crispWallpaper: json['crispWallpaper'] is bool
            ? json['crispWallpaper'] as bool
            : true,
        autoHideHud: json['autoHideHud'] is bool
            ? json['autoHideHud'] as bool
            : true,
      );
  @override
  bool operator ==(Object other) =>
      other is PureStageConfig &&
      style == other.style &&
      crispWallpaper == other.crispWallpaper &&
      autoHideHud == other.autoHideHud;
  @override
  int get hashCode => Object.hash(style, crispWallpaper, autoHideHud);
}
