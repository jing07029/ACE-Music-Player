import 'dart:math' as math;

import '../../core/platform/local_file_picker.dart';
import '../../core/utils/audio_filter_builder.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/audio_effect_config.dart';
import '../../domain/models/audio_signal_path.dart';
import '../providers/audio_effect_provider.dart';
import '../providers/window_provider.dart';
import '../widgets/glass_panel.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audio = ref.watch(audioEffectProvider);
    final config = audio.config;
    final windowsAudio = ref.watch(windowsAudioOutputProvider);
    final effects = ref.read(audioEffectProvider.notifier);
    final desktop = ref.watch(desktopWindowControllerProvider).isDesktop;
    final window = desktop ? ref.watch(windowProvider) : null;
    final windows = desktop ? ref.read(windowProvider.notifier) : null;
    final picker = ref.watch(localFilePickerProvider);
    final permissions = !desktop && picker.isAndroid
        ? ref.watch(androidStoragePermissionsProvider)
        : null;

    Future<void> storageAction(Future<void> Function() action) async {
      try {
        await action();
        if (context.mounted) ref.invalidate(androidStoragePermissionsProvider);
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('无法完成存储操作：$error')));
        }
      }
    }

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
          onChanged: audio.effectiveExclusiveActive ? null : change,
        ),
      ],
    );

    final mixRate = audio.signalPath.sharedMixSampleRate;
    final mixMatched =
        mixRate != null &&
        audio.signalPath.driver.toLowerCase() == 'wasapi' &&
        audio.signalPath.output.sampleRate == mixRate;
    final headroom = math.max(
      computeDspHeadroomDb(
        config,
        exclusiveActive: audio.effectiveExclusiveActive,
      ),
      audio.effectiveExclusiveActive
          ? 0.0
          : audio.signalPath.sharedLimiterHeadroomDb,
    );
    final signalSummary = [
      if (mixMatched) '128-tap 匹配系统 ${mixRate / 1000} kHz',
      if (!audio.effectiveExclusiveActive)
        '防削波余量 -${headroom.toStringAsFixed(1)} dB',
    ].join(' · ');

    final verdictColor = switch (audio.signalPath.verdict) {
      AudioSignalVerdict.mobileDirect => const Color(0xFF4ADE80),
      AudioSignalVerdict.bitPerfect => const Color(0xFF4ADE80),
      AudioSignalVerdict.exclusiveResampled => const Color(0xFF60A5FA),
      AudioSignalVerdict.exclusiveSoftwareVolume => const Color(0xFF38BDF8),
      AudioSignalVerdict.highPrecisionShared => const Color(0xFF2DD4BF),
      AudioSignalVerdict.sharedMixer => const Color(0xFFFBBF24),
      AudioSignalVerdict.dspProcessed => accent,
      AudioSignalVerdict.idle => Colors.white60,
    };

    return ListView(
      children: [
        if (permissions != null)
          section('ANDROID', '存储权限与本机曲库', [
            permissions.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => OutlinedButton(
                onPressed: () =>
                    ref.invalidate(androidStoragePermissionsProvider),
                child: const Text('重新检查权限'),
              ),
              data: (status) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('音频读取权限 · ${status.audioGranted ? '已授权' : '未授权'}'),
                  if (!status.audioGranted || !status.notificationGranted)
                    TextButton(
                      onPressed: () => storageAction(() async {
                        await picker.requestAudioPermissions();
                      }),
                      child: Text(status.audioGranted ? '授权播放通知' : '授权读取音乐'),
                    ),
                  if (status.sdkInt >= 30)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('所有文件访问'),
                      subtitle: const Text('用于读取同目录 .lrc 歌词'),
                      value: status.allFilesGranted,
                      onChanged: (_) =>
                          storageAction(picker.requestAllFilesAccess),
                    ),
                ],
              ),
            ),
            OutlinedButton(
              onPressed: () => storageAction(picker.openAppSettings),
              child: const Text('打开系统应用设置'),
            ),
          ]),
        section('AUDIO DSP // 声音修饰润色', '声音控制与 Hi-Fi 无损输出', [
          Container(
            key: const ValueKey('hifi-signal-path'),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: verdictColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: verdictColor.withValues(alpha: 0.30)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: verdictColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        audio.signalPath.verdict.displayName,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: verdictColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  audio.signalPath.detail,
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
                if (signalSummary.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    signalSummary,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontFamily: 'monospace',
                      color: Colors.white.withValues(alpha: 0.50),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (desktop) ...[
            Text(
              '输出设备',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.70),
              ),
            ),
            DropdownButton<String>(
              key: const ValueKey('audio-output-device'),
              value:
                  audio.audioDevices.any((d) => d.name == config.audioDeviceId)
                  ? config.audioDeviceId
                  : 'auto',
              isExpanded: true,
              items: [
                for (final device in audio.audioDevices)
                  DropdownMenuItem(
                    value: device.name,
                    child: Text(
                      device.description,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) effects.setAudioDevice(value);
              },
            ),
            Wrap(
              key: const ValueKey('audio-exclusive-mode'),
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (mode, label, key) in [
                  (
                    AudioExclusiveMode.off,
                    AudioExclusiveMode.off.displayName,
                    'audio-exclusive-off',
                  ),
                  (
                    AudioExclusiveMode.always,
                    'WASAPI 独占直通',
                    'audio-exclusive-always',
                  ),
                ])
                  ChoiceChip(
                    key: ValueKey(key),
                    label: Text(label),
                    selected:
                        mode ==
                        (windowsAudio
                            ? config.exclusiveMode
                            : AudioExclusiveMode.off),
                    onSelected: windowsAudio
                        ? (_) => effects.setExclusiveMode(mode)
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              windowsAudio
                  ? '高精共享会自动匹配可读取的 Windows 系统混音采样率，并预留防限幅余量，适合与浏览器、游戏和语音软件同时使用。WASAPI 独占适合专心听歌或使用外接解码耳放。若独占期间 Windows 中断了其他软件的音频，切回共享后可刷新网页或重新点击播放。'
                  : '仅 Windows 支持独占输出',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.52),
              ),
            ),
            const SizedBox(height: 4),
            if (audio.effectiveExclusiveActive)
              SwitchListTile(
                key: const ValueKey('audio-exclusive-softvol'),
                contentPadding: EdgeInsets.zero,
                title: const Text('独占模式下允许软件音量调节（推荐）'),
                subtitle: Text(
                  config.exclusiveSoftwareVolume
                      ? '避免共享与独占切换时音量突变。应用音量条与滚轮随时可调，调至 100% 且无需系统衰减时可实现 Bit-Perfect 逐位无损。'
                      : '独占时锁定 100% 满音量逐位直通。请先调低耳放或系统硬件音量。应用内音量滑条将锁定，静音仍可用。',
                  style: TextStyle(
                    fontSize: 12,
                    color: config.exclusiveSoftwareVolume
                        ? Colors.white.withValues(alpha: 0.62)
                        : const Color(0xFFFCD34D),
                  ),
                ),
                value: config.exclusiveSoftwareVolume,
                onChanged: effects.setExclusiveSoftwareVolume,
              ),
            if (audio.effectiveExclusiveActive) ...[
              Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF4ADE80).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: const Color(0xFF4ADE80).withValues(alpha: 0.26),
                  ),
                ),
                child: Text(
                  'Hi-Fi WASAPI 独占直通中，全部均衡器与音效处理已自动旁路。切回高精共享后恢复音效设置。',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
          ] else if (picker.isAndroid) ...[
            const Text('支持后台播放、通知栏和锁屏控制。耳机拔出或蓝牙音频断开时自动暂停。'),
            const SizedBox(height: 8),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('启用 10 段均衡器'),
            subtitle: Text(
              config.enabled ? config.preset.displayName : '原声直出',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
            value: config.enabled,
            onChanged: audio.effectiveExclusiveActive
                ? null
                : effects.setEnabled,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: audio.effectiveExclusiveActive ? null : effects.reset,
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
                  onSelected: audio.effectiveExclusiveActive
                      ? null
                      : (_) => effects.applyPreset(preset),
                ),
            ],
          ),
          const SizedBox(height: 18),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('动态响度均衡（ReplayGain）'),
            value: config.loudnessNormalization,
            onChanged: audio.effectiveExclusiveActive
                ? null
                : effects.setLoudnessNormalization,
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          const SizedBox(height: 12),
          Text(
            'EQUALIZER // 10 段 ISO 均衡器',
            style: TextStyle(
              fontSize: 10.5,
              fontFamily: 'monospace',
              letterSpacing: 1.2,
              color: Colors.white.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < eqBandFrequencies.length; i++)
            slider(
              eqBandLabels[i],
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
        if (window != null && windows != null)
          section('WINDOW // 窗口控制', '窗口与显示设置', [
            SwitchListTile(
              key: const ValueKey('desktop-mini-on-minimize'),
              contentPadding: EdgeInsets.zero,
              title: const Text('最小化主窗口时切换桌面悬浮窗'),
              subtitle: const Text('开启后点击最小化转为桌面悬浮小窗；点击关闭（×）始终彻底退出软件'),
              value: window.preferences.minimizeToDesktopWidgetOnMinimize,
              onChanged: windows.setMinimizeToDesktopWidgetOnMinimize,
            ),
            SwitchListTile(
              key: const ValueKey('desktop-mini-always-on-top'),
              contentPadding: EdgeInsets.zero,
              title: const Text('桌面悬浮窗置顶显示（否则仅贴桌面底层）'),
              subtitle: Text(
                '关闭时仅贴于桌面底层（切回桌面可见、绝不遮挡其他软件）；开启后置顶显示在所有窗口上方',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.52),
                ),
              ),
              value: window.preferences.miniWidgetAlwaysOnTop,
              onChanged: windows.setMiniAlwaysOnTop,
            ),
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
              onChanged: windows.setBorderless,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('全屏模式'),
              subtitle: Text(
                'F11 · 全屏时隐藏标题栏与窗口按键，保留切歌与播放控制',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.52),
                ),
              ),
              value: window.preferences.fullScreen,
              onChanged: windows.setFullScreen,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('窗口始终置顶'),
              value: window.preferences.alwaysOnTop,
              onChanged: windows.setAlwaysOnTop,
            ),
            if (window.errorMessage != null)
              Text(
                window.errorMessage!,
                style: const TextStyle(color: Colors.orangeAccent),
              ),
          ]),
        if (desktop)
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
