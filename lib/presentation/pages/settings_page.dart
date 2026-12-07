import 'dart:io';

import '../../core/utils/audio_filter_builder.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
    final accent = Theme.of(context).colorScheme.primary;

    Widget section(String tag, String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: GlassPanel(
        blurSigma: 0,
        tintOpacity: 0.36,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tag,
                style: TextStyle(
                  fontSize: 9.5,
                  fontFamily: 'monospace',
                  letterSpacing: 1.4,
                  color: accent.withValues(alpha: 0.80),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontSize: 13)),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontFamily: 'monospace',
                color: accent,
              ),
            ),
          ],
        ),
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
        section('AUDIO DSP // 声音修饰润色', '声音修饰润色 · Audio DSP', [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            margin: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: accent.withValues(alpha: 0.24)),
            ),
            child: Text(
              '128-tap 高精度重采样 · 自动防削波余量 -${computeDspHeadroomDb(config).toStringAsFixed(1)} dB${config.enabled ? '' : '（原声直出零滤波）'}',
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: accent.withValues(alpha: 0.92),
              ),
            ),
          ),
          SwitchListTile(
            key: const ValueKey('audio-exclusive-mode'),
            contentPadding: EdgeInsets.zero,
            title: const Text('WASAPI 独占直通输出（Bit-Perfect 无损）'),
            subtitle: Text(
              Platform.isWindows
                  ? '仅 Windows 有线耳机/DAC 推荐开启：绕过系统混音器以原始采样率直出，开启期间其他软件将静音'
                  : '仅 Windows 支持独占输出',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.52),
              ),
            ),
            value: config.exclusiveAudioMode,
            onChanged: Platform.isWindows
                ? effects.setExclusiveAudioMode
                : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('启用声音润色'),
            subtitle: Text(
              config.enabled ? config.preset.displayName : '原声直出',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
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
          const SizedBox(height: 18),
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
          const SizedBox(height: 10),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          const SizedBox(height: 12),
          Text(
            'EQUALIZER // 5 段均衡器',
            style: TextStyle(
              fontSize: 10.5,
              fontFamily: 'monospace',
              letterSpacing: 1.2,
              color: Colors.white.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < 5; i++)
            slider(
              const ['60Hz', '230Hz', '910Hz', '3.6kHz', '14kHz'][i],
              config.eqGains[i],
              -12,
              12,
              240,
              '${config.eqGains[i] >= 0 ? '+' : ''}${config.eqGains[i].toStringAsFixed(1)} dB',
              (gain) => effects.setEqBand(i, gain),
              'eq-$i',
            ),
          if (audio.errorMessage != null)
            Text(
              audio.errorMessage!,
              style: const TextStyle(color: Colors.orangeAccent),
            ),
        ]),
        section('WINDOW // 窗口控制', '窗口与显示设置', [
          SwitchListTile(
            key: const ValueKey('desktop-mini-on-close'),
            contentPadding: EdgeInsets.zero,
            title: const Text('关闭主窗口时保留桌面悬浮窗'),
            subtitle: Text(
              '仅贴于桌面底层（不遮挡其他软件窗口），可在桌面切歌、还原或彻底退出',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.52),
              ),
            ),
            value: window.preferences.minimizeToDesktopWidgetOnClose,
            onChanged: desktop
                ? windows.setMinimizeToDesktopWidgetOnClose
                : null,
          ),
          if (desktop)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  onPressed: windows.enterDesktopMiniMode,
                  child: const Text('立即切换桌面悬浮窗'),
                ),
              ),
            ),
          if (!desktop) const Text('窗口控制选项仅在桌面端生效'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('无边框模式'),
            subtitle: Text(
              '隐藏系统标题栏，启用自定义标题栏（全屏时自动隐藏全部窗控）',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.52),
              ),
            ),
            value: window.preferences.borderless,
            onChanged: desktop ? windows.setBorderless : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('全屏模式'),
            subtitle: Text(
              'F11 · 全屏时自动隐藏状态栏与窗口按键，保持界面纯净',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.52),
              ),
            ),
            value: window.preferences.fullScreen,
            onChanged: desktop ? windows.setFullScreen : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('窗口始终置顶'),
            value: window.preferences.alwaysOnTop,
            onChanged: desktop ? windows.setAlwaysOnTop : null,
          ),
          if (window.errorMessage != null)
            Text(
              window.errorMessage!,
              style: const TextStyle(color: Colors.orangeAccent),
            ),
        ]),
        section('SHORTCUTS // 键盘快捷键', '桌面快捷键', [
          const Text(
            'Space  播放 / 暂停\n'
            '← / →  快退 / 快进 5 秒\n'
            'Ctrl + ← / →  上一首 / 下一首\n'
            '↑ / ↓  音量 +5% / -5%\n'
            'M  静音切换\n'
            'F11  全屏切换\n'
            'Esc  退出纯净听歌 / 退出全屏\n'
            '1 / 2 / 3  纯净舞台风格秒切（极简 / 流光 / 黑胶）',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.7,
              fontFamily: 'monospace',
              color: Color(0xFFD8D6D0),
            ),
          ),
        ]),
        const SizedBox(height: 16),
      ],
    );
  }
}
