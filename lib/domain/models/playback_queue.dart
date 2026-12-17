import 'dart:math';

import 'track.dart';
import 'playback_mode.dart';

class PlaybackQueue {
  PlaybackQueue._(
    List<Track> tracks,
    this.currentIndex,
    this.mode,
    List<int> order,
    this.shuffleCursor, [
    List<String> history = const [],
  ]) : tracks = List.unmodifiable(tracks),
       shuffleOrder = List.unmodifiable(order),
       shuffleHistory = List.unmodifiable(history);
  factory PlaybackQueue() =>
      PlaybackQueue._([], -1, PlaybackMode.repeatAll, [], -1);
  final List<Track> tracks;
  final int currentIndex;
  final PlaybackMode mode;
  final List<int> shuffleOrder;
  final int shuffleCursor;
  final List<String> shuffleHistory;
  static const _maxShuffleHistory = 100;
  Track? get currentTrack => currentIndex < 0 ? null : tracks[currentIndex];

  static List<int> _shuffle(int length, Random? random) {
    final result = List.generate(length, (i) => i);
    final rng = random ?? Random();
    for (var i = length - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final value = result[i];
      result[i] = result[j];
      result[j] = value;
    }
    return result;
  }

  PlaybackQueue setQueue(
    List<Track> tracks, {
    int startIndex = 0,
    PlaybackMode? mode,
    Random? random,
  }) {
    final selectedMode = mode ?? this.mode;
    if (tracks.isEmpty) return PlaybackQueue._([], -1, selectedMode, [], -1);
    final index = startIndex.clamp(0, tracks.length - 1);
    final order = selectedMode == PlaybackMode.shuffle
        ? _shuffle(tracks.length, random)
        : <int>[];
    if (order.isNotEmpty) {
      order.remove(index);
      order.insert(0, index);
    }
    return PlaybackQueue._(
      tracks,
      index,
      selectedMode,
      order,
      order.isEmpty ? -1 : 0,
    );
  }

  PlaybackQueue setMode(PlaybackMode newMode, {Random? random}) =>
      newMode == mode
      ? this
      : setQueue(
          tracks,
          startIndex: currentIndex,
          mode: newMode,
          random: random,
        );
  PlaybackQueue? next({required bool isAutoComplete, Random? random}) {
    if (tracks.isEmpty) return null;
    if (isAutoComplete && mode == PlaybackMode.repeatOne) return this;
    if (isAutoComplete &&
        mode == PlaybackMode.sequence &&
        currentIndex == tracks.length - 1) {
      return null;
    }
    if (mode != PlaybackMode.shuffle) {
      return PlaybackQueue._(
        tracks,
        (currentIndex + 1) % tracks.length,
        mode,
        [],
        -1,
      );
    }
    if (tracks.length == 1) return this;
    final history = [
      ...shuffleHistory.skip(
        max(0, shuffleHistory.length + 1 - _maxShuffleHistory),
      ),
      currentTrack!.id,
    ];
    if (shuffleCursor + 1 < shuffleOrder.length) {
      return PlaybackQueue._(
        tracks,
        shuffleOrder[shuffleCursor + 1],
        mode,
        shuffleOrder,
        shuffleCursor + 1,
        history,
      );
    }
    final order = _shuffle(tracks.length, random);
    if (order.length > 1 && order.first == currentIndex) {
      final first = order[0];
      order[0] = order[1];
      order[1] = first;
    }
    return PlaybackQueue._(tracks, order.first, mode, order, 0, history);
  }

  PlaybackQueue? previous({Random? random}) {
    if (tracks.isEmpty) return null;
    if (mode != PlaybackMode.shuffle) {
      return PlaybackQueue._(
        tracks,
        (currentIndex - 1 + tracks.length) % tracks.length,
        mode,
        [],
        -1,
      );
    }
    final history = shuffleHistory.toList();
    while (history.isNotEmpty) {
      final id = history.removeLast();
      final index = tracks.indexWhere((track) => track.id == id);
      if (index >= 0) {
        return PlaybackQueue._(
          tracks,
          index,
          mode,
          shuffleOrder,
          shuffleOrder.indexOf(index),
          history,
        );
      }
    }
    final cursor =
        (shuffleCursor - 1 + shuffleOrder.length) % shuffleOrder.length;
    return PlaybackQueue._(
      tracks,
      shuffleOrder[cursor],
      mode,
      shuffleOrder,
      cursor,
    );
  }

  PlaybackQueue reconcileWithLibrary(
    List<Track> updatedTracks, {
    Random? random,
  }) {
    final byId = {for (final track in updatedTracks) track.id: track};
    final retained = [
      for (final track in tracks)
        if (byId.containsKey(track.id)) byId[track.id]!,
    ];
    if (retained.isEmpty) return setQueue([], mode: mode);
    final current = retained.indexWhere((t) => t.id == currentTrack?.id);
    final index = current < 0
        ? currentIndex.clamp(0, retained.length - 1)
        : current;
    if (mode != PlaybackMode.shuffle) {
      return setQueue(retained, startIndex: index);
    }
    final positions = {
      for (var i = 0; i < retained.length; i++) retained[i].id: i,
    };
    final order = [
      for (final old in shuffleOrder)
        if (positions.containsKey(tracks[old].id)) positions[tracks[old].id]!,
    ];
    return PlaybackQueue._(
      retained,
      index,
      mode,
      order,
      order.indexOf(index),
      shuffleHistory.where(positions.containsKey).toList(),
    );
  }
}
