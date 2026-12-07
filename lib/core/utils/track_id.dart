import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Windows drive/UNC paths remain equivalent even when inspected on another OS.
String normalizeTrackPath(String path) {
  final windows =
      RegExp(r'^[a-zA-Z]:').hasMatch(path) ||
      path.startsWith('//') ||
      path.contains(r'\');
  if (windows) {
    return p.windows
        .normalize(path.replaceAll('/', r'\'))
        .replaceAll(r'\', '/')
        .toLowerCase();
  }
  return p.posix.normalize(path);
}

String generateTrackId(String path) =>
    sha256.convert(utf8.encode(normalizeTrackPath(path))).toString();
