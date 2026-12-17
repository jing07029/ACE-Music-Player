import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/playlist.dart';
import '../../domain/repositories/playlist_repository.dart';
import 'local_json_store.dart';

class PlaylistRepositoryImpl implements PlaylistRepository {
  PlaylistRepositoryImpl({this.directory});
  final Directory? directory;
  Future<void> _pending = Future.value();
  Future<LocalJsonStore> _store() async => LocalJsonStore(
    p.join(
      (directory ?? await getApplicationSupportDirectory()).path,
      'playlists.json',
    ),
  );
  @override
  Future<List<Playlist>> loadPlaylists() async {
    final store = await _store();
    final json = await store.read();
    if (json == null) return [];
    try {
      return [
        for (final entry in json['playlists'] as List)
          _parsePlaylist(entry as Map<String, dynamic>),
      ];
    } on Object catch (error) {
      throw LocalJsonReadException(store.filePath, error);
    }
  }

  Playlist _parsePlaylist(Map<String, dynamic> json) {
    final playlist = Playlist.fromJson(json);
    final trackIds = json['trackIds'];
    if (playlist.id.isEmpty ||
        (trackIds != null &&
            (trackIds is! List || trackIds.any((id) => id is! String)))) {
      throw const FormatException('歌单 ID 或曲目列表无效');
    }
    return playlist;
  }

  @override
  Future<void> savePlaylists(List<Playlist> playlists) {
    final json = {
      'schemaVersion': 1,
      'playlists': playlists.map((p) => p.toJson()).toList(),
    };
    final result = _pending.then((_) async => (await _store()).write(json));
    _pending = result.catchError((Object _) {});
    return result;
  }
}
