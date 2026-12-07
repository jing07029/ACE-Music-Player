import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class LocalJsonStore {
  const LocalJsonStore(this.filePath);
  final String filePath;
  Future<Map<String, dynamic>?> read() async {
    try {
      final value = jsonDecode(await File(filePath).readAsString());
      return value is Map<String, dynamic> ? value : null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<void> write(Map<String, dynamic> value) async {
    await Directory(p.dirname(filePath)).create(recursive: true);
    final temporary = File('$filePath.tmp');
    try {
      await temporary.writeAsString(jsonEncode(value), flush: true);
      // rename replaces an existing file on supported native platforms, without
      // deleting the old index first (so a failed write leaves it intact).
      await temporary.rename(filePath);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }
}
