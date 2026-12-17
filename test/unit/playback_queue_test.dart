import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ace_music_player/domain/models/playback_mode.dart';
import 'package:ace_music_player/domain/models/playback_queue.dart';

import 'track_model_test.dart' show sampleTrack;

void main() {
  final tracks = List.generate(6, (i) => sampleTrack(id: '$i'));
  test('empty and immutable queue', () {
    final queue = PlaybackQueue();
    expect(queue.currentIndex, -1);
    expect(queue.currentTrack, isNull);
    expect(queue.next(isAutoComplete: true), isNull);
    expect(queue.previous(), isNull);
    final source = tracks.toList();
    final filled = queue.setQueue(source);
    source.clear();
    expect(filled.tracks, hasLength(6));
    expect(() => filled.tracks.clear(), throwsUnsupportedError);
  });
  test('mode serialization and cycle', () {
    for (final mode in PlaybackMode.values) {
      expect(PlaybackMode.fromStorageKey(mode.storageKey), mode);
      expect(mode.nextMode.index, (mode.index + 1) % 4);
    }
    expect(PlaybackMode.fromStorageKey('unknown'), PlaybackMode.repeatAll);
  });
  test('sequence completion stops; manual next wraps; previous wraps', () {
    final queue = PlaybackQueue().setQueue(
      tracks,
      startIndex: 5,
      mode: PlaybackMode.sequence,
    );
    expect(queue.next(isAutoComplete: true), isNull);
    expect(queue.next(isAutoComplete: false)!.currentIndex, 0);
    expect(queue.previous()!.currentIndex, 4);
    expect(
      queue
          .setQueue(tracks)
          .setQueue(tracks, startIndex: 0)
          .previous()!
          .currentIndex,
      5,
    );
  });
  test('repeat all wraps; repeat one repeats only on completion', () {
    final queue = PlaybackQueue().setQueue(tracks, startIndex: 5);
    expect(queue.next(isAutoComplete: true)!.currentIndex, 0);
    final single = queue.setMode(PlaybackMode.repeatOne);
    expect(single.next(isAutoComplete: true)!.currentIndex, 5);
    expect(single.next(isAutoComplete: false)!.currentIndex, 0);
  });
  test(
    'seeded Fisher-Yates, anchored current, strict previous and cycle boundary',
    () {
      final queue = PlaybackQueue().setQueue(
        tracks,
        startIndex: 3,
        mode: PlaybackMode.shuffle,
        random: Random(7),
      );
      final expected = List.generate(6, (i) => i);
      final rng = Random(7);
      for (var i = 5; i > 0; i--) {
        final j = rng.nextInt(i + 1);
        final temp = expected[i];
        expected[i] = expected[j];
        expected[j] = temp;
      }
      expected.remove(3);
      expected.insert(0, 3);
      expect(queue.shuffleOrder, expected);
      expect(queue.shuffleCursor, 0);
      expect(queue.previous(random: Random(88))!.currentIndex, expected.last);
      final next = queue.next(isAutoComplete: false)!;
      expect(next.previous()!.currentIndex, 3);
      expect(next.previous()!.shuffleOrder, expected);
      var end = queue;
      for (var i = 1; i < 6; i++) {
        end = end.next(isAutoComplete: true)!;
      }
      final restarted = end.next(isAutoComplete: true, random: Random(3))!;
      expect(restarted.currentIndex, isNot(end.currentIndex));
      expect(restarted.shuffleOrder.toSet(), {0, 1, 2, 3, 4, 5});
      final previous = restarted.previous()!;
      expect(previous.currentTrack?.id, end.currentTrack?.id);
      expect(previous.shuffleOrder[previous.shuffleCursor], end.currentIndex);
      expect(previous.previous()!.currentTrack?.id, end.shuffleHistory.last);
      expect(
        PlaybackQueue()
            .setQueue([tracks.first], mode: PlaybackMode.shuffle)
            .next(isAutoComplete: true)!
            .currentIndex,
        0,
      );
      expect(
        queue
            .setMode(PlaybackMode.repeatAll)
            .setMode(PlaybackMode.shuffle, random: Random(1))
            .shuffleOrder
            .first,
        3,
      );
    },
  );
  test('reconcile refreshes metadata, drops deleted tracks and keeps shuffle cursor', () {
    final queue = PlaybackQueue()
        .setQueue(
          tracks,
          startIndex: 3,
          mode: PlaybackMode.shuffle,
          random: Random(2),
        )
        .next(isAutoComplete: false)!;
    final current = queue.currentTrack!;
    final updated = [
      for (final t in tracks)
        if (t.id != '3') t.copyWith(title: '新标题'),
    ];
    final retained = queue.reconcileWithLibrary(updated);
    expect(queue.shuffleHistory, ['3']);
    expect(retained.shuffleHistory, isEmpty);
    expect(retained.currentTrack!.id, current.id);
    expect(retained.currentTrack!.title, '新标题');
    expect(
      retained.shuffleOrder[retained.shuffleCursor],
      retained.currentIndex,
    );
    final removedCurrent = retained.reconcileWithLibrary(
      updated.where((t) => t.id != current.id).toList(),
    );
    expect(removedCurrent.currentTrack!.id, isNot(current.id));
    expect(
      removedCurrent.shuffleOrder[removedCurrent.shuffleCursor],
      removedCurrent.currentIndex,
    );
    expect(removedCurrent.reconcileWithLibrary([]).currentTrack, isNull);
  });
}
