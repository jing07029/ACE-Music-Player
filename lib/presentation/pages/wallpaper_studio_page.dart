import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/supported_formats.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/wallpaper_config.dart';
import '../providers/wallpaper_provider.dart';
import '../widgets/glass_panel.dart';

class WallpaperStudioPage extends ConsumerWidget {
  const WallpaperStudioPage({super.key, this.pickImage});
  final Future<String?> Function()? pickImage;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(wallpaperProvider);
    final config = state.config;
    final notifier = ref.read(wallpaperProvider.notifier);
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

    Widget card(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassPanel(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        if (state.errorMessage != null)
          Text(
            state.errorMessage!,
            style: const TextStyle(color: Colors.orangeAccent),
          ),
        if (state.noticeMessage != null) Text(state.noticeMessage!),
        card('壁纸模式', [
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
        card('自定义图片', [
          if (config.imagePath != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(config.imagePath!),
                height: 110,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, error, stack) =>
                    const Icon(Icons.broken_image_outlined),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              p.basename(config.imagePath!),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: state.isImporting ? null : import,
                icon: const Icon(Icons.add_photo_alternate_outlined),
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
        card('视觉微调', [
          Text('背景模糊度（Blur）  ${config.blurSigma.toStringAsFixed(1)}'),
          Slider(
            key: const ValueKey('wallpaper-blur'),
            value: config.blurSigma,
            max: 32,
            onChanged: notifier.setBlurSigma,
          ),
          Text('暗色遮罩强度（Scrim）  ${(config.scrimOpacity * 100).round()}%'),
          Slider(
            key: const ValueKey('wallpaper-scrim'),
            value: config.scrimOpacity,
            min: 0.15,
            max: 0.8,
            onChanged: notifier.setScrimOpacity,
          ),
        ]),
        card('主题强调色与动态氛围', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('切歌时融合专辑封面色调'),
            value: config.enableDynamicCoverTint,
            onChanged: notifier.setEnableDynamicCoverTint,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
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
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => notifier.setAccentColor(color),
                    child: Container(
                      width: 44,
                      height: 44,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 2,
                          color: config.accentColorValue == color
                              ? Colors.white
                              : Colors.transparent,
                        ),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(color),
                          shape: BoxShape.circle,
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
