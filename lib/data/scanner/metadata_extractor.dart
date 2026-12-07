import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/filename_parser.dart';
import '../../core/utils/track_id.dart';
import '../../domain/models/track.dart';
import 'cover_cache_manager.dart';

class MetadataExtractor {
  const MetadataExtractor();

  /// Called only inside the scanner's batch isolate in production.
  Future<Track> extract(
    String filePath,
    int lastModifiedMs,
    CoverCacheManager covers,
  ) async {
    final name = p.basename(filePath);
    final fallback = parseFilename(name);
    AudioMetadata? metadata;
    try {
      metadata = readMetadata(File(filePath), getImage: true);
    } catch (_) {
      // Invalid/unsupported individual files still appear using their filename.
    }
    String? cover;
    if (metadata != null && metadata.pictures.isNotEmpty) {
      final picture = metadata.pictures.first;
      try {
        cover = await covers.cache(picture.bytes, mimeType: picture.mimetype);
      } on FileSystemException {
        // A cover cache failure must not hide an otherwise readable track.
      }
    }
    String text(String? value, String fallback) =>
        value == null || value.trim().isEmpty ? fallback : value.trim();
    return Track(
      id: generateTrackId(filePath),
      filePath: filePath,
      fileName: name,
      folderName: p.basename(p.dirname(filePath)),
      title: text(metadata?.title, fallback.title),
      artist: text(metadata?.artist, fallback.artist),
      album: text(metadata?.album, '未知专辑'),
      durationMs: metadata?.duration?.inMilliseconds ?? 0,
      format: p.extension(filePath).substring(1).toLowerCase(),
      bitrate: metadata?.bitrate,
      coverCachePath: cover,
      lastModifiedMs: lastModifiedMs,
    );
  }
}
