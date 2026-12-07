const _unset = Object();

class LyricLine {
  const LyricLine({
    required this.timestampMs,
    required this.text,
    this.translation,
  });

  final int timestampMs;
  final String text;
  final String? translation;

  LyricLine copyWith({
    int? timestampMs,
    String? text,
    Object? translation = _unset,
  }) => LyricLine(
    timestampMs: timestampMs ?? this.timestampMs,
    text: text ?? this.text,
    translation: identical(translation, _unset)
        ? this.translation
        : translation as String?,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LyricLine &&
          timestampMs == other.timestampMs &&
          text == other.text &&
          translation == other.translation;

  @override
  int get hashCode => Object.hash(timestampMs, text, translation);
}
