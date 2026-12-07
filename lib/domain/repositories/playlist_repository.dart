import '../models/playlist.dart';

abstract interface class PlaylistRepository {
  Future<List<Playlist>> loadPlaylists();
  Future<void> savePlaylists(List<Playlist> playlists);
}
