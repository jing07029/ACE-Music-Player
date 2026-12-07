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
    final json = await (await _store()).read();
    if (json?['playlists'] is! List) return [];
    return (json!['playlists'] as List)
        .whereType<Map<String, dynamic>>()
        .map(Playlist.fromJson)
        .where((p) => p.id.isNotEmpty)
        .toList();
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
