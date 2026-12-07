const _unset = Object();

class Track {
  const Track({
    required this.id,
    required this.filePath,
    required this.fileName,
    required this.folderName,
    required this.title,
    required this.artist,
    this.album = '未知专辑',
    required this.durationMs,
    required this.format,
    this.bitrate,
    this.coverCachePath,
    this.customLyricPath,
    required this.lastModifiedMs,
  });
  final String id;
  final String filePath;
  final String fileName;
  final String folderName;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String format;
  final int? bitrate;
  final String? coverCachePath;
  final String? customLyricPath;
  final int lastModifiedMs;

  Track copyWith({
    String? id,
    String? filePath,
    String? fileName,
    String? folderName,
    String? title,
    String? artist,
    String? album,
    int? durationMs,
    String? format,
    Object? bitrate = _unset,
    Object? coverCachePath = _unset,
    Object? customLyricPath = _unset,
    int? lastModifiedMs,
  }) => Track(
    id: id ?? this.id,
    filePath: filePath ?? this.filePath,
    fileName: fileName ?? this.fileName,
    folderName: folderName ?? this.folderName,
    title: title ?? this.title,
    artist: artist ?? this.artist,
    album: album ?? this.album,
    durationMs: durationMs ?? this.durationMs,
    format: format ?? this.format,
    bitrate: identical(bitrate, _unset) ? this.bitrate : bitrate as int?,
    coverCachePath: identical(coverCachePath, _unset)
        ? this.coverCachePath
        : coverCachePath as String?,
    customLyricPath: identical(customLyricPath, _unset)
        ? this.customLyricPath
        : customLyricPath as String?,
    lastModifiedMs: lastModifiedMs ?? this.lastModifiedMs,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'filePath': filePath,
    'fileName': fileName,
    'folderName': folderName,
    'title': title,
    'artist': artist,
    'album': album,
    'durationMs': durationMs,
    'format': format,
    'bitrate': bitrate,
    'coverCachePath': coverCachePath,
    'customLyricPath': customLyricPath,
    'lastModifiedMs': lastModifiedMs,
  };

  factory Track.fromJson(Map<String, dynamic> json) => Track(
    id: json['id'] as String,
    filePath: json['filePath'] as String,
    fileName: json['fileName'] as String,
    folderName: json['folderName'] as String,
    title: json['title'] as String,
    artist: json['artist'] as String,
    album: json['album'] as String? ?? '未知专辑',
    durationMs: json['durationMs'] as int,
    format: json['format'] as String,
    bitrate: json['bitrate'] as int?,
    coverCachePath: json['coverCachePath'] as String?,
    customLyricPath: json['customLyricPath'] as String?,
    lastModifiedMs: json['lastModifiedMs'] as int,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Track &&
          id == other.id &&
          filePath == other.filePath &&
          fileName == other.fileName &&
          folderName == other.folderName &&
          title == other.title &&
          artist == other.artist &&
          album == other.album &&
          durationMs == other.durationMs &&
          format == other.format &&
          bitrate == other.bitrate &&
          coverCachePath == other.coverCachePath &&
          customLyricPath == other.customLyricPath &&
          lastModifiedMs == other.lastModifiedMs;
  @override
  int get hashCode => Object.hash(
    id,
    filePath,
    fileName,
    folderName,
    title,
    artist,
    album,
    durationMs,
    format,
    bitrate,
    coverCachePath,
    customLyricPath,
    lastModifiedMs,
  );
}
