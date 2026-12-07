enum WallpaperMode {
  defaultGradient('默认渐变'),
  customImage('自定义壁纸'),
  currentCoverBlur('封面氛围');

  const WallpaperMode(this.displayName);
  final String displayName;
  String get storageKey => name;
  static WallpaperMode fromStorageKey(String? key) => values.firstWhere(
    (v) => v.storageKey == key,
    orElse: () => defaultGradient,
  );
}

const _unset = Object();

class WallpaperConfig {
  WallpaperConfig({
    this.mode = WallpaperMode.defaultGradient,
    this.imagePath,
    double blurSigma = 14,
    double scrimOpacity = 0.48,
    this.accentColorValue,
    this.enableDynamicCoverTint = true,
  }) : blurSigma = blurSigma.isNaN ? 14 : blurSigma.clamp(0.0, 32.0),
       scrimOpacity = scrimOpacity.isNaN
           ? 0.48
           : scrimOpacity.clamp(0.15, 0.80);
  static WallpaperConfig get defaults => WallpaperConfig();
  final WallpaperMode mode;
  final String? imagePath;
  final double blurSigma, scrimOpacity;
  final int? accentColorValue;
  final bool enableDynamicCoverTint;
  WallpaperConfig copyWith({
    WallpaperMode? mode,
    Object? imagePath = _unset,
    double? blurSigma,
    double? scrimOpacity,
    Object? accentColorValue = _unset,
    bool? enableDynamicCoverTint,
  }) => WallpaperConfig(
    mode: mode ?? this.mode,
    imagePath: identical(imagePath, _unset)
        ? this.imagePath
        : imagePath as String?,
    blurSigma: blurSigma ?? this.blurSigma,
    scrimOpacity: scrimOpacity ?? this.scrimOpacity,
    accentColorValue: identical(accentColorValue, _unset)
        ? this.accentColorValue
        : accentColorValue as int?,
    enableDynamicCoverTint:
        enableDynamicCoverTint ?? this.enableDynamicCoverTint,
  );
  Map<String, dynamic> toJson() => {
    'mode': mode.storageKey,
    'imagePath': imagePath,
    'blurSigma': blurSigma,
    'scrimOpacity': scrimOpacity,
    'accentColorValue': accentColorValue,
    'enableDynamicCoverTint': enableDynamicCoverTint,
  };
  factory WallpaperConfig.fromJson(Map<String, dynamic> json) =>
      WallpaperConfig(
        mode: WallpaperMode.fromStorageKey(json['mode'] as String?),
        imagePath: json['imagePath'] as String?,
        blurSigma: (json['blurSigma'] as num?)?.toDouble() ?? 14,
        scrimOpacity: (json['scrimOpacity'] as num?)?.toDouble() ?? 0.48,
        accentColorValue: json['accentColorValue'] as int?,
        enableDynamicCoverTint: json['enableDynamicCoverTint'] as bool? ?? true,
      );
  @override
  bool operator ==(Object other) =>
      other is WallpaperConfig &&
      mode == other.mode &&
      imagePath == other.imagePath &&
      blurSigma == other.blurSigma &&
      scrimOpacity == other.scrimOpacity &&
      accentColorValue == other.accentColorValue &&
      enableDynamicCoverTint == other.enableDynamicCoverTint;
  @override
  int get hashCode => Object.hash(
    mode,
    imagePath,
    blurSigma,
    scrimOpacity,
    accentColorValue,
    enableDynamicCoverTint,
  );
}
