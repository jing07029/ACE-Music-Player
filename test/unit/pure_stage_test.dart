import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ace_music_player/domain/models/pure_stage_config.dart';
import 'package:ace_music_player/data/storage/settings_repository_impl.dart';
import 'package:ace_music_player/presentation/providers/pure_stage_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';

import '../support/playback_fakes.dart';

class DelayedStageSettings extends FakeSettingsRepository {
  final loaded = Completer<PureStageConfig>();
  final firstSave = Completer<void>();
  final saves = <PureStageConfig>[];
  bool fail = false;
  @override
  Future<PureStageConfig> loadPureStageConfig() => loaded.future;
  @override
  Future<void> savePureStageConfig(PureStageConfig config) async {
    saves.add(config);
    if (saves.length == 1) await firstSave.future;
    if (fail) throw StateError('disk');
    pureStage = config;
  }
}

void main() {
  test('defaults, enum keys, tolerant JSON, immutable copy and equality', () {
    const defaults = PureStageConfig.defaults;
    expect(defaults.style, PureStageStyle.zen);
    expect(defaults.crispWallpaper, true);
    expect(defaults.autoHideHud, true);
    expect(PureStageStyle.fromStorageKey(null), PureStageStyle.zen);
    expect(PureStageStyle.fromStorageKey('future'), PureStageStyle.zen);
    expect(
      PureStageConfig.fromJson({
        'style': 99,
        'crispWallpaper': 'false',
        'autoHideHud': null,
      }),
      defaults,
    );
    for (final style in PureStageStyle.values) {
      final config = defaults.copyWith(
        style: style,
        crispWallpaper: false,
        autoHideHud: false,
      );
      expect(PureStageStyle.fromStorageKey(style.storageKey), style);
      expect(style.displayName, isNotEmpty);
      final restored = PureStageConfig.fromJson(
        jsonDecode(jsonEncode(config.toJson())) as Map<String, dynamic>,
      );
      expect(restored, config);
      expect(restored.hashCode, config.hashCode);
      expect(restored, isNot(defaults));
    }
    expect(PureStageConfig.fromJson({}), defaults);
  });
  test(
    'settings persist across repository instances and recover corrupt data',
    () async {
      SharedPreferences.setMockInitialValues({});
      final repo = SettingsRepositoryImpl();
      expect(await repo.loadPureStageConfig(), PureStageConfig.defaults);
      const config = PureStageConfig(
        style: PureStageStyle.vinylCard,
        crispWallpaper: false,
        autoHideHud: false,
      );
      await repo.savePureStageConfig(config);
      expect(await SettingsRepositoryImpl().loadPureStageConfig(), config);
      final storage = await SharedPreferences.getInstance();
      for (final raw in ['{broken', '[]', 'null', '42']) {
        await storage.setString('pureStage.config', raw);
        expect(await repo.loadPureStageConfig(), PureStageConfig.defaults);
      }
    },
  );
  test('notifier loads and persists all switches', () async {
    final settings = FakeSettingsRepository()
      ..pureStage = const PureStageConfig(style: PureStageStyle.stream);
    final container = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(settings)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(pureStageProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(pureStageProvider).config, settings.pureStage);
    await notifier.setStyle(PureStageStyle.vinylCard);
    await notifier.setCrispWallpaper(false);
    await notifier.setAutoHideHud(false);
    expect(settings.pureStage, container.read(pureStageProvider).config);
    expect(
      settings.pureStage,
      const PureStageConfig(
        style: PureStageStyle.vinylCard,
        crispWallpaper: false,
        autoHideHud: false,
      ),
    );
  });
  test('late load cannot overwrite edits; saves are serialized and recover from failure', () async {
    final settings = DelayedStageSettings();
    final container = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(settings)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(pureStageProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    final first = notifier.setStyle(PureStageStyle.stream);
    final second = notifier.setCrispWallpaper(false);
    await Future<void>.delayed(Duration.zero);
    expect(settings.saves.length, 1);
    settings.loaded.complete(PureStageConfig.defaults);
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(pureStageProvider).config.style,
      PureStageStyle.stream,
    );
    settings.firstSave.complete();
    await Future.wait([first, second]);
    expect(settings.saves.length, 2);
    expect(settings.pureStage.crispWallpaper, false);
    settings.fail = true;
    await notifier.setAutoHideHud(false);
    expect(container.read(pureStageProvider).errorMessage, contains('disk'));
    settings.fail = false;
    await notifier.setStyle(PureStageStyle.zen);
    expect(settings.pureStage, container.read(pureStageProvider).config);
    expect(container.read(pureStageProvider).errorMessage, isNull);
  });
  test('loading after disposal is harmless', () async {
    final settings = DelayedStageSettings();
    final container = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(settings)],
    );
    container.read(pureStageProvider);
    await Future<void>.delayed(Duration.zero);
    container.dispose();
    settings.loaded.complete(PureStageConfig.defaults);
    await Future<void>.delayed(Duration.zero);
  });
}
