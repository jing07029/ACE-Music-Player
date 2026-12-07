String stripKugouSuffix(String baseName) => baseName
    .replaceFirst(RegExp(r'-[a-fA-F0-9]{16,64}-\d+(?:-\d+)?$'), '')
    .trim();

String _halfWidth(String input) => String.fromCharCodes(
  input.runes.map(
    (rune) => rune == 0x3000
        ? 0x20
        : rune >= 0xff01 && rune <= 0xff5e
        ? rune - 0xfee0
        : rune,
  ),
);

String normalizeLyricText(String input, {bool stripParentheticals = false}) {
  var text = _halfWidth(input).toLowerCase();
  if (stripParentheticals) {
    final brackets = RegExp(r'\([^()]*\)|\[[^\[\]]*\]|【[^【】]*】|\{[^{}]*\}');
    while (brackets.hasMatch(text)) {
      text = text.replaceAll(brackets, '');
    }
  }
  return text.replaceAll(RegExp(r'[\s\p{P}\p{S}]+', unicode: true), '');
}

Set<String> extractArtistTokens(String artist) => _halfWidth(artist)
    .split(
      RegExp(
        r'、|,|&|/|×|\b(?:featuring|feat\.?|ft\.?)\s*',
        caseSensitive: false,
      ),
    )
    .map((part) => normalizeLyricText(part))
    .where(
      (part) => part.isNotEmpty && part != '未知歌手' && part != 'unknownartist',
    )
    .toSet();
