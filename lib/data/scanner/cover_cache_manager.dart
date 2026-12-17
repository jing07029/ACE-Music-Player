import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../storage/atomic_file_writer.dart';

class CoverCacheManager {
  const CoverCacheManager(this.cacheDirectory);
  final String cacheDirectory;
  Future<String> cache(List<int> bytes, {String? mimeType}) async {
    final png =
        bytes.length >= 8 &&
        bytes[0] == 137 &&
        bytes[1] == 80 &&
        bytes[2] == 78 &&
        bytes[3] == 71;
    final webp =
        bytes.length >= 12 &&
        String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
        String.fromCharCodes(bytes.skip(8).take(4)) == 'WEBP';
    final ext = png
        ? 'png'
        : webp
        ? 'webp'
        : mimeType == 'image/png'
        ? 'png'
        : mimeType == 'image/webp'
        ? 'webp'
        : 'jpg';
    final directory = Directory(p.join(cacheDirectory, 'covers'));
    await directory.create(recursive: true);
    final file = File(p.join(directory.path, '${sha256.convert(bytes)}.$ext'));
    if (await file.exists() && await file.length() > 0) return file.path;
    await writeFileAtomically(
      file,
      (temporary) => temporary.writeAsBytes(bytes, flush: true),
    );
    return file.path;
  }
}
