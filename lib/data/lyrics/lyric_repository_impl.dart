import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import '../../core/platform/android_saf_storage.dart';
import '../../domain/models/lyric_document.dart';
import '../../domain/models/track.dart';
import '../../domain/repositories/lyric_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import 'lrc_decoder.dart';
import 'lrc_parser.dart';
import 'lyric_matcher.dart';

class LyricRepositoryImpl implements LyricRepository {
  LyricRepositoryImpl({
    required SettingsRepository settingsRepository,
    LyricMatcher? matcher,
    AndroidSafStorage? safStorage,
    EmbeddedLyricReader? embeddedLyricReader,
  }) : _settings = settingsRepository,
       matcher = matcher ?? LyricMatcher(safStorage: safStorage),
       _safStorage = safStorage,
       _readEmbedded = embeddedLyricReader ?? _defaultEmbeddedReader;

  final SettingsRepository _settings;
  final LyricMatcher matcher;
  final AndroidSafStorage? _safStorage;
  final EmbeddedLyricReader _readEmbedded;

  static Future<String?> _defaultEmbeddedReader(Track track) async =>
      Isolate.run(() => readMetadata(File(track.filePath)).lyrics);

  @override
  Future<LyricDocument?> resolveForTrack(
    Track track, {
    List<String> additionalSearchDirectories = const [],
  }) async => matcher.resolveForTrack(
    track,
    loadFromFile: loadFromFile,
    readEmbeddedLyrics: _readEmbedded,
    searchDirectories: [
      ...additionalSearchDirectories,
      ...await loadLyricDirectories(),
    ],
  );

  @override
  Future<LyricDocument> loadFromFile(
    String filePath, {
    LyricSourceType sourceType = LyricSourceType.customBound,
  }) async {
    final bytes = filePath.startsWith('content://')
        ? await _safStorage?.readBytes(filePath)
        : await File(filePath).readAsBytes();
    if (bytes == null) {
      throw FileSystemException('无法读取 SAF 歌词文件', filePath);
    }
    return parseLrc(
      decodeLyricBytes(bytes),
      sourcePath: filePath,
      sourceType: sourceType,
    );
  }

  @override
  Future<List<String>> loadLyricDirectories() =>
      _settings.loadLyricDirectories();

  @override
  Future<void> saveLyricDirectories(List<String> directories) =>
      _settings.saveLyricDirectories(directories);
}
