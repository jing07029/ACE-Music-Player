import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/supported_formats.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/wallpaper_config.dart';
import '../providers/wallpaper_provider.dart';
import '../widgets/ace_icons.dart';
import '../widgets/glass_panel.dart';

class WallpaperStudioPage extends ConsumerWidget {
  const WallpaperStudioPage({super.key, this.pickImage});
  final Future<String?> Function()? pickImage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(wallpaperProvider);
    final config = state.config;
    final notifier = ref.read(wallpaperProvider.notifier);
    final accent = Theme.of(context).colorScheme.primary;

    Future<void> import() async {
      try {
        final path = pickImage != null
            ? await pickImage!()
            : (await openFile(
                acceptedTypeGroups: [
                  XTypeGroup(
                    label: '壁纸图片',
                    extensions: supportedWallpaperExtensions
                        .map((e) => e.substring(1))
                        .toList(),
                  ),
                ],
              ))?.path;
        if (path != null && context.mounted) {
          await notifier.importCustomWallpaper(path);
        }
      } catch (error) {
        if (context.mounted) notifier.reportError(error);
      }
    }

    Widget section(String tag, String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassPanel(
        blurSigma: 0,
        tintOpacity: 0.36,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
              const SizedBox(height: 14),
              ...children,
            ],
          ),
        ),
      ),
    );

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 14),
      children: [
        if (state.errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              state.errorMessage!,
              style: const TextStyle(color: Colors.orangeAccent),
            ),
          ),
        if (state.noticeMessage != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              state.noticeMessage!,
              style: TextStyle(color: accent, fontSize: 12.5),
            ),
          ),
        section('MODE // 背景模式', '壁纸模式', [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mode in WallpaperMode.values)
                ChoiceChip(
                  key: ValueKey(mode.storageKey),
                  label: Text(mode.displayName),
                  selected: config.mode == mode,
                  onSelected: (_) => notifier.setMode(mode),
                ),
            ],
          ),
        ]),
        section('CUSTOM IMAGE // 本地图片', '自定义图片', [
          if (config.imagePath != null) ...[
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Image.file(
                  File(config.imagePath!),
                  height: 120,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(
                    height: 80,
                    child: Center(
                      child: AceIcon(
                        AceIconType.wallpaper,
                        size: 28,
                        color: Colors.white38,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              p.basename(config.imagePath!),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontFamily: 'monospace',
                color: Colors.white.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: state.isImporting ? null : import,
                icon: const AceIcon(
                  AceIconType.wallpaper,
                  size: 14,
                  color: Color(0xFF0E1218),
                ),
                label: Text(state.isImporting ? '正在导入' : '更换壁纸'),
              ),
              OutlinedButton(
                onPressed: config.imagePath == null || state.isImporting
                    ? null
                    : notifier.clearCustomWallpaper,
                child: const Text('清除壁纸'),
              ),
              TextButton(
                onPressed: state.isImporting ? null : notifier.resetDefaults,
                child: const Text('恢复默认'),
              ),
            ],
          ),
        ]),
        section('OPTICS // 光学微调', '视觉微调', [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('背景模糊度（Blur）', style: TextStyle(fontSize: 13)),
              Text(
                config.blurSigma.toStringAsFixed(1),
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: accent,
                ),
              ),
            ],
          ),
          Slider(
            key: const ValueKey('wallpaper-blur'),
            value: config.blurSigma,
            max: 32,
            onChanged: notifier.setBlurSigma,
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('暗色遮罩强度（Scrim）', style: TextStyle(fontSize: 13)),
              Text(
                '${(config.scrimOpacity * 100).round()}%',
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: accent,
                ),
              ),
            ],
          ),
          Slider(
            key: const ValueKey('wallpaper-scrim'),
            value: config.scrimOpacity,
            min: 0.15,
            max: 0.8,
            onChanged: notifier.setScrimOpacity,
          ),
        ]),
        section('PALETTE // 强调色与氛围', '主题强调色与动态氛围', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('切歌时融合专辑封面色调'),
            value: config.enableDynamicCoverTint,
            onChanged: notifier.setEnableDynamicCoverTint,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: const Text('自动取色'),
                selected: config.accentColorValue == null,
                onSelected: (_) => notifier.setAccentColor(null),
              ),
              for (final color in accentColorPresets)
                Semantics(
                  label: '强调色 ${color.toRadixString(16)}',
                  selected: config.accentColorValue == color,
                  child: InkWell(
                    key: ValueKey('accent-$color'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => notifier.setAccentColor(color),
                    child: Container(
                      width: 34,
                      height: 34,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          width: 1.5,
                          color: config.accentColorValue == color
                              ? const Color(0xFFF6F4EE)
                              : Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(color),
                          borderRadius: BorderRadius.circular(2.5),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ]),
      ],
    );
  }
}
