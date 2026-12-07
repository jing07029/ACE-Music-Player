import 'dart:convert';

import 'package:charset/charset.dart';

String decodeLyricBytes(List<int> bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xef &&
      bytes[1] == 0xbb &&
      bytes[2] == 0xbf) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  if (bytes.length >= 2 &&
      ((bytes[0] == 0xff && bytes[1] == 0xfe) ||
          (bytes[0] == 0xfe && bytes[1] == 0xff))) {
    final littleEndian = bytes[0] == 0xff;
    final units = <int>[];
    for (var i = 2; i + 1 < bytes.length; i += 2) {
      units.add(
        littleEndian
            ? bytes[i] | (bytes[i + 1] << 8)
            : (bytes[i] << 8) | bytes[i + 1],
      );
    }
    if (bytes.length.isOdd) units.add(0xfffd);
    // Re-encode to replace unpaired UTF-16 surrogates gracefully.
    return utf8.decode(
      utf8.encode(String.fromCharCodes(units)),
      allowMalformed: true,
    );
  }
  try {
    return utf8.decode(bytes, allowMalformed: false);
  } on FormatException {
    try {
      return gbk.decode(bytes, allowMalformed: true);
    } catch (_) {
      return utf8.decode(bytes, allowMalformed: true);
    }
  }
}
