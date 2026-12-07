import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/pure_stage_config.dart';
import 'playback_provider.dart';

final pureStageProvider = NotifierProvider<PureStageNotifier, PureStageState>(
  PureStageNotifier.new,
);

class PureStageState {
  const PureStageState({
    this.config = PureStageConfig.defaults,
    this.errorMessage,
  });
  final PureStageConfig config;
  final String? errorMessage;
}

class PureStageNotifier extends Notifier<PureStageState> {
  int _revision = 0;
  Future<void> _pendingSave = Future.value();
  @override
  PureStageState build() {
    final revision = _revision;
    Future.microtask(() async {
      try {
        final config = await ref
            .read(settingsRepositoryProvider)
            .loadPureStageConfig();
        if (ref.mounted && revision == _revision) {
          state = PureStageState(config: config);
        }
      } catch (error) {
        _error(error);
      }
    });
    return const PureStageState();
  }

  void _error(Object error) {
    if (ref.mounted) {
      state = PureStageState(
        config: state.config,
        errorMessage: '听歌舞台设置失败：$error',
      );
    }
  }

  Future<void> _update(PureStageConfig config) {
    ++_revision;
    state = PureStageState(config: config);
    final settings = ref.read(settingsRepositoryProvider);
    _pendingSave = _pendingSave
        .then((_) => settings.savePureStageConfig(config))
        .catchError((Object error) => _error(error));
    return _pendingSave;
  }

  Future<void> setStyle(PureStageStyle value) =>
      _update(state.config.copyWith(style: value));
  Future<void> setCrispWallpaper(bool value) =>
      _update(state.config.copyWith(crispWallpaper: value));
  Future<void> setAutoHideHud(bool value) =>
      _update(state.config.copyWith(autoHideHud: value));
}
