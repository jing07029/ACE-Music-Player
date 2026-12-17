import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/android_media_bridge.dart';
import '../../data/storage/settings_repository_impl.dart';
import '../../domain/models/playback_mode.dart';
import '../../domain/models/playback_preferences.dart';
import '../../domain/models/playback_queue.dart';
import '../../domain/models/track.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../services/audio/audio_player_service.dart';
import '../../services/audio/media_kit_audio_player_service.dart';
import 'library_provider.dart';

final audioPlayerServiceProvider = Provider<AudioPlayerService>((ref) {
  final service = MediaKitAudioPlayerService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepositoryImpl(),
);
final playbackProvider = NotifierProvider<PlaybackNotifier, PlaybackState>(
  PlaybackNotifier.new,
);
const _unset = Object();

class PlaybackState {
  PlaybackState({
    PlaybackQueue? queue,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isPlaying = false,
    this.volume = 0.8,
    this.isMuted = false,
    this.errorMessage,
  }) : queue = queue ?? PlaybackQueue();
  final PlaybackQueue queue;
  final Duration position;
  final Duration duration;
  final bool isPlaying;
  final double volume;
  final bool isMuted;
  final String? errorMessage;
  Track? get currentTrack => queue.currentTrack;
  PlaybackMode get mode => queue.mode;
  PlaybackState copyWith({
    PlaybackQueue? queue,
    Duration? position,
    Duration? duration,
    bool? isPlaying,
    double? volume,
    bool? isMuted,
    Object? errorMessage = _unset,
  }) => PlaybackState(
    queue: queue ?? this.queue,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    isPlaying: isPlaying ?? this.isPlaying,
    volume: volume ?? this.volume,
    isMuted: isMuted ?? this.isMuted,
    errorMessage: identical(errorMessage, _unset)
        ? this.errorMessage
        : errorMessage as String?,
  );
}

class PlaybackNotifier extends Notifier<PlaybackState> {
  late AudioPlayerService _audio;
  late SettingsRepository _settings;
  late AndroidMediaBridge _media;
  final _mediaSyncClock = Stopwatch();
  PlaybackState? _lastMediaState;
  bool _opening = false;
  Future<void> _pending = Future.value();
  bool _opened = false;
  int _playGeneration = 0;
  int? _pendingCompletionGeneration;
  String? _lastTrackId;
  double _lastNonZeroVolume = 0.8;
  bool _hasVolumeInput = false;
  bool _flushingVolume = false;
  Completer<void>? _pendingVolume;
  Timer? _volumeSaveTimer;
  PlaybackPreferences? _unsavedVolume;
  Future<void> _pendingSave = Future.value();

  @override
  PlaybackState build() {
    _audio = ref.read(audioPlayerServiceProvider);
    _settings = ref.read(settingsRepositoryProvider);
    _media = ref.read(androidMediaBridgeProvider);
    ref.onDispose(() {
      _volumeSaveTimer?.cancel();
      final preferences = _unsavedVolume;
      if (preferences != null) unawaited(_persist(preferences));
    });
    final library = ref.read(libraryProvider.notifier);
    Future<void> guard(Set<String> ids) async {
      if (ids.contains(state.currentTrack?.id)) await stopForFileDeletion();
    }

    library.beforeFileDeletion = guard;
    ref.onDispose(() {
      if (identical(library.beforeFileDeletion, guard)) {
        library.beforeFileDeletion = null;
      }
    });
    void listen<T>(Stream<T> stream, void Function(T) callback) {
      final subscription = stream.listen(
        (event) {
          if (ref.mounted) callback(event);
        },
        onError: (Object error) {
          if (ref.mounted) _error(error);
        },
      );
      ref.onDispose(() => unawaited(subscription.cancel()));
    }

    listen(
      _media.commandStream,
      (command) => unawaited(_onMediaCommand(command)),
    );
    listenSelf((_, next) => _syncMedia(next));
    listen(_audio.positionStream, (v) => state = state.copyWith(position: v));
    listen(_audio.durationStream, (v) => state = state.copyWith(duration: v));
    listen(_audio.playingStream, (v) => state = state.copyWith(isPlaying: v));
    listen(_audio.volumeStream, (v) {
      if (!_flushingVolume && !state.isMuted && v.isFinite) {
        state = state.copyWith(volume: v.clamp(0.0, 1.0));
      }
    });
    listen(_audio.errorStream, _error);
    listen(_audio.completedStream, (completed) {
      final generation = _playGeneration;
      if (!completed ||
          !_opened ||
          _pendingCompletionGeneration == generation) {
        return;
      }
      _pendingCompletionGeneration = generation;
      unawaited(
        _run(() async {
          try {
            if (!ref.mounted || !_opened || generation != _playGeneration) {
              return;
            }
            if (state.mode == PlaybackMode.repeatOne) {
              await _audio.seek(Duration.zero);
              await _audio.play();
              if (ref.mounted) _syncMedia(state, seekPosition: Duration.zero);
            } else {
              final queue = state.queue.next(isAutoComplete: true);
              if (queue == null) {
                await _audio.pause();
                state = state.copyWith(isPlaying: false);
              } else {
                await _open(queue);
              }
            }
          } finally {
            if (_pendingCompletionGeneration == generation) {
              _pendingCompletionGeneration = null;
            }
          }
        }),
      );
    });
    ref.listen(libraryProvider, (previous, next) {
      if (next.isLoading || next.isScanning) return;
      if (previous != null &&
          identical(previous.index, next.index) &&
          previous.isLoading == next.isLoading &&
          previous.isScanning == next.isScanning) {
        return;
      }
      unawaited(
        _run(() async {
          final oldId = state.currentTrack?.id;
          final queue = state.queue.reconcileWithLibrary(next.index.tracks);
          if (oldId != null && !next.index.tracks.any((t) => t.id == oldId)) {
            ++_playGeneration;
            _opened = false;
            await _audio.stop();
            _stopMedia();
            state = state.copyWith(
              queue: queue,
              position: Duration.zero,
              duration: Duration.zero,
              isPlaying: false,
            );
          } else {
            state = state.copyWith(queue: queue);
          }
          _restore();
        }),
      );
    });
    _pending = Future.microtask(() async {
      try {
        final prefs = await _settings.loadPlaybackPreferences();
        if (!ref.mounted) return;
        _lastTrackId = prefs.lastTrackId;
        state = state.copyWith(queue: state.queue.setMode(prefs.mode));
        if (!_hasVolumeInput) {
          if (prefs.volume > 0) _lastNonZeroVolume = prefs.volume;
          state = state.copyWith(volume: prefs.volume, isMuted: prefs.isMuted);
          await _queueVolume();
        } else if (_unsavedVolume != null) {
          _scheduleVolumeSave();
        }
        if (ref.mounted) _restore();
      } catch (error) {
        if (ref.mounted) _error(error);
      }
    });
    return PlaybackState();
  }

  Future<void> _onMediaCommand(AndroidMediaCommand command) =>
      switch (command.action) {
        'play' => _run(() async {
          if (_opened) {
            await _audio.play();
          } else {
            await _openSelection();
          }
        }),
        'pause' => _run(_audio.pause),
        'togglePlayPause' => togglePlayPause(),
        'next' => next(),
        'previous' => previous(),
        'seek' when command.positionMs != null => seek(
          Duration(milliseconds: command.positionMs!),
        ),
        'stop' => stop(),
        'duckStart' => _run(() => _audio.setDucked(true)),
        'duckEnd' => _run(() => _audio.setDucked(false)),
        _ => Future.value(),
      };

  void _syncMedia(PlaybackState current, {Duration? seekPosition}) {
    if (_opening) return;
    final track = current.currentTrack;
    if (track == null) {
      if (_lastMediaState != null) _stopMedia();
      return;
    }
    final previous = _lastMediaState;
    final changed =
        !identical(track, previous?.currentTrack) ||
        current.isPlaying != previous?.isPlaying ||
        current.duration != previous?.duration;
    final periodic =
        current.isPlaying &&
        current.position != previous?.position &&
        _mediaSyncClock.elapsed >= const Duration(seconds: 5);
    if (!changed && seekPosition == null && !periodic) return;
    _lastMediaState = current;
    _mediaSyncClock
      ..reset()
      ..start();
    _sendToMedia(
      _media.updatePlaybackState(
        track: track,
        isPlaying: current.isPlaying,
        position: seekPosition ?? current.position,
        duration: current.duration,
      ),
    );
  }

  void _stopMedia() {
    _lastMediaState = null;
    _mediaSyncClock.stop();
    _sendToMedia(_media.stopService());
  }

  void _sendToMedia(Future<void> update) {
    unawaited(
      update.catchError((Object error) {
        if (ref.mounted) _error(error);
      }),
    );
  }

  void _restore() {
    final library = ref.read(libraryProvider);
    if (library.isLoading ||
        state.currentTrack != null ||
        _lastTrackId == null) {
      return;
    }
    final index = library.index.tracks.indexWhere((t) => t.id == _lastTrackId);
    if (index >= 0) {
      state = state.copyWith(
        queue: state.queue.setQueue(library.index.tracks, startIndex: index),
        duration: Duration(
          milliseconds: library.index.tracks[index].durationMs,
        ),
      );
    }
  }

  void _error(Object error) =>
      state = state.copyWith(errorMessage: '播放失败，请检查音频文件：$error');
  Future<void> _run(Future<void> Function() action) {
    _pending = _pending.then((_) async {
      if (!ref.mounted) return;
      try {
        await action();
      } catch (error) {
        if (ref.mounted) _error(error);
      }
    });
    return _pending;
  }

  PlaybackPreferences _preferences() => PlaybackPreferences(
    lastTrackId: _lastTrackId,
    volume: state.volume,
    isMuted: state.isMuted,
    mode: state.mode,
  );

  Future<void> _persist(PlaybackPreferences preferences) {
    _pendingSave = _pendingSave
        .then((_) => _settings.savePlaybackPreferences(preferences))
        .catchError((Object error) {
          if (ref.mounted) _error(error);
        });
    return _pendingSave;
  }

  Future<void> _save() {
    _volumeSaveTimer?.cancel();
    _unsavedVolume = null;
    return _persist(_preferences());
  }

  Future<void> flushPendingSaves() {
    _volumeSaveTimer?.cancel();
    _volumeSaveTimer = null;
    return _unsavedVolume == null ? _pendingSave : _save();
  }

  void _scheduleVolumeSave() {
    _volumeSaveTimer?.cancel();
    _unsavedVolume = _preferences();
    _volumeSaveTimer = Timer(const Duration(milliseconds: 300), () {
      unawaited(_save());
    });
  }

  Future<void> _queueVolume() {
    final pending = _pendingVolume ??= Completer<void>();
    if (!_flushingVolume) unawaited(_flushVolume());
    return pending.future;
  }

  Future<void> _flushVolume() async {
    _flushingVolume = true;
    while (_pendingVolume != null) {
      final pending = _pendingVolume!;
      _pendingVolume = null;
      try {
        if (ref.mounted) {
          await _audio.setVolume(state.isMuted ? 0 : state.volume);
        }
      } catch (error) {
        if (ref.mounted) _error(error);
      } finally {
        pending.complete();
      }
    }
    _flushingVolume = false;
  }

  Future<void> _open(PlaybackQueue queue) async {
    final track = queue.currentTrack;
    if (track == null) return;
    ++_playGeneration;
    final wasOpened = _opened;
    _opened = false;
    _opening = true;
    try {
      if (wasOpened) await _audio.stop();
      if (!ref.mounted) return;
      state = state.copyWith(
        queue: queue,
        position: Duration.zero,
        duration: Duration(milliseconds: track.durationMs),
        isPlaying: false,
        errorMessage: null,
      );
      await _audio.open(track.filePath);
      if (!ref.mounted) return;
      _opened = true;
    } finally {
      _opening = false;
      if (ref.mounted) _syncMedia(state);
    }
    _lastTrackId = track.id;
    await _save();
  }

  Future<void> playTrack(Track track, {List<Track>? queue}) => _run(() async {
    final tracks = queue != null && queue.any((t) => t.id == track.id)
        ? queue
        : [track];
    await _open(
      state.queue.setQueue(
        tracks,
        startIndex: tracks.indexWhere((t) => t.id == track.id),
      ),
    );
  });
  Future<void> playQueue(
    List<Track> tracks, {
    int startIndex = 0,
    PlaybackMode? mode,
  }) {
    if (tracks.isEmpty) return Future.value();
    final snapshot = List<Track>.of(tracks);
    return _run(() async {
      final queue = mode == null ? state.queue : state.queue.setMode(mode);
      await _open(
        queue.setQueue(
          snapshot,
          startIndex: startIndex.clamp(0, snapshot.length - 1),
        ),
      );
    });
  }

  Future<void> togglePlayPause() => _run(() async {
    if (_opened) {
      await _audio.playOrPause();
      return;
    }
    await _openSelection();
  });

  Future<void> _openSelection() {
    final queue = state.queue;
    return _open(
      queue.currentTrack == null
          ? queue.setQueue(ref.read(libraryProvider).index.tracks)
          : queue,
    );
  }

  /// Await the same command queue so a pending open cannot retain the file.
  /// Let stop failures propagate to abort disk deletion safely.
  Future<void> stopForFileDeletion() {
    final result = _pending.then((_) => _stop());
    _pending = result.catchError((Object error) {
      if (ref.mounted) _error(error);
    });
    return result;
  }

  Future<void> stop() => _run(_stop);

  Future<void> _stop() async {
    ++_playGeneration;
    _opened = false;
    await _audio.stop();
    if (ref.mounted) {
      state = state.copyWith(isPlaying: false, position: Duration.zero);
      _stopMedia();
    }
  }

  Future<void> next() => _run(() async {
    final queue = state.queue.next(isAutoComplete: false);
    if (queue != null) await _open(queue);
  });
  Future<void> previous() => _run(() async {
    final queue = state.queue.previous();
    if (queue != null) await _open(queue);
  });
  Future<void> seek(Duration position, {String? expectedTrackId}) => _run(
    () async {
      if (!_opened ||
          (expectedTrackId != null &&
              state.currentTrack?.id != expectedTrackId)) {
        return;
      }
      final target = Duration(
        microseconds: position.inMicroseconds.clamp(
          0,
          state.duration.inMicroseconds < 0 ? 0 : state.duration.inMicroseconds,
        ),
      );
      await _audio.seek(target);
      if (ref.mounted) _syncMedia(state, seekPosition: target);
    },
  );
  Future<void> cycleMode() => _run(() async {
    state = state.copyWith(queue: state.queue.setMode(state.mode.nextMode));
    await _save();
  });
  Future<void> setVolume(double volume) {
    final value = volume.isFinite ? volume.clamp(0.0, 1.0) : state.volume;
    _hasVolumeInput = true;
    if (value > 0) _lastNonZeroVolume = value;
    state = state.copyWith(volume: value, isMuted: false);
    _scheduleVolumeSave();
    return _queueVolume();
  }

  Future<void> adjustVolume(double delta) {
    if (!delta.isFinite || delta == 0 || (state.isMuted && delta < 0)) {
      return Future.value();
    }
    return setVolume((state.isMuted ? 0 : state.volume) + delta);
  }

  Future<void> toggleMute() async {
    _hasVolumeInput = true;
    final muted = !state.isMuted;
    final volume = !muted && state.volume == 0
        ? _lastNonZeroVolume
        : state.volume;
    state = state.copyWith(isMuted: muted, volume: volume);
    await Future.wait([_queueVolume(), _save()]);
  }
}
