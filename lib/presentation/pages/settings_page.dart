import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/audio_effect_config.dart';
import '../providers/audio_effect_provider.dart';
import '../providers/window_provider.dart';
import '../widgets/glass_panel.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audio = ref.watch(audioEffectProvider);
    final config = audio.config;
    final effects = ref.read(audioEffectProvider.notifier);
    final window = ref.watch(windowProvider);
    final windows = ref.read(windowProvider.notifier);
    final desktop = ref.watch(desktopWindowControllerProvider).isDesktop;
    Widget card(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: GlassPanel(
        blurSigma: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );
    Widget slider(
      String title,
      double value,
      double min,
      double max,
      int divisions,
      String label,
      ValueChanged<double> change,
      String key,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('$title  $label'),
        Slider(
          key: ValueKey(key),
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          label: label,
          onChanged: change,
        ),
      ],
    );
    return ListView(
      children: [
        card('声音修饰润色 · Audio DSP', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('启用声音润色'),
            subtitle: Text(config.enabled ? config.preset.displayName : '原声直出'),
            value: config.enabled,
            onChanged: effects.setEnabled,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: effects.reset,
              child: const Text('重置默认'),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in AudioEffectPreset.values)
                ChoiceChip(
                  key: ValueKey(preset.storageKey),
                  label: Text(preset.displayName),
                  selected: config.preset == preset,
                  onSelected: (_) => effects.applyPreset(preset),
                ),
            ],
          ),
          const SizedBox(height: 20),
          slider(
            '立体声声场宽度',
            config.stereoWidth,
            0,
            2.5,
            250,
            '${(config.stereoWidth * 100).round()}%（100% 为原声）',
            effects.setStereoWidth,
            'stereo-width',
          ),
          slider(
            '虚拟空间声场',
            config.spatialReverb,
            0,
            1,
            100,
            '${(config.spatialReverb * 100).round()}%',
            effects.setSpatialReverb,
            'spatial-reverb',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('动态响度均衡'),
            value: config.loudnessNormalization,
            onChanged: effects.setLoudnessNormalization,
          ),
          const SizedBox(height: 12),
          const Text('5 段均衡器'),
          const SizedBox(height: 12),
          for (var i = 0; i < 5; i++)
            slider(
              const ['60Hz', '230Hz', '910Hz', '3.6kHz', '14kHz'][i],
              config.eqGains[i],
              -12,
              12,
              240,
              '${config.eqGains[i].toStringAsFixed(1)} dB',
              (gain) => effects.setEqBand(i, gain),
              'eq-$i',
            ),
          if (audio.errorMessage != null) Text(audio.errorMessage!),
        ]),
        card('窗口与显示设置', [
          if (!desktop) const Text('窗口控制选项仅在桌面端生效'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('无边框模式'),
            subtitle: const Text('隐藏系统标题栏，启用自定义标题栏'),
            value: window.preferences.borderless,
            onChanged: desktop ? windows.setBorderless : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('全屏模式'),
            subtitle: const Text('F11'),
            value: window.preferences.fullScreen,
            onChanged: desktop ? windows.setFullScreen : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('窗口始终置顶'),
            value: window.preferences.alwaysOnTop,
            onChanged: desktop ? windows.setAlwaysOnTop : null,
          ),
          if (window.errorMessage != null) Text(window.errorMessage!),
        ]),
        card('桌面快捷键', [
          const Text(
            'Space  播放 / 暂停\n← / →  快退 / 快进 5 秒\nCtrl + ← / →  上一首 / 下一首\n↑ / ↓  音量 +5% / -5%\nM  静音切换\nF11  全屏切换\nEsc  退出全屏',
          ),
        ]),
        const SizedBox(height: 16),
      ],
    );
  }
}
