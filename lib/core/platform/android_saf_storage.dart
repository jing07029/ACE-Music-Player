import 'dart:typed_data';

class SafLyricEntry {
  const SafLyricEntry({
    required this.uri,
    required this.name,
    required this.virtualPath,
  });

  final String uri, name, virtualPath;
}

abstract interface class AndroidSafStorage {
  Future<List<SafLyricEntry>> listLyrics(
    String directoryPath, {
    bool recursive = true,
  });
  Future<Uint8List?> readBytes(String contentUri);
  Future<bool> canReadDirectory(String directoryPath);
}
