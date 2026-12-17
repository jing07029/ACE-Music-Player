import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'atomic_file_writer.dart';

class LocalJsonReadException implements Exception {
  const LocalJsonReadException(this.filePath, this.cause);

  final String filePath;
  final Object cause;

  @override
  String toString() => '无法读取 $filePath（$cause）';
}

class LocalJsonStore {
  const LocalJsonStore(this.filePath);
  final String filePath;
  Future<Map<String, dynamic>?> read() async {
    try {
      final value = jsonDecode(await File(filePath).readAsString());
      if (value is! Map<String, dynamic>) {
        throw const FormatException('JSON 根节点必须是对象');
      }
      return value;
    } on PathNotFoundException {
      return null;
    } on FileSystemException catch (error) {
      throw LocalJsonReadException(filePath, error);
    } on FormatException catch (error) {
      throw LocalJsonReadException(filePath, error);
    }
  }

  Future<void> write(Map<String, dynamic> value) async {
    await Directory(p.dirname(filePath)).create(recursive: true);
    await writeFileAtomically(
      File(filePath),
      (temporary) => temporary.writeAsString(jsonEncode(value), flush: true),
    );
  }
}
