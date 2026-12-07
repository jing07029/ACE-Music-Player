import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import '../providers/audio_effect_provider.dart';
import '../providers/window_provider.dart';
import 'glass_panel.dart';

class DesktopTitleBar extends ConsumerWidget {
  const DesktopTitleBar({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final window = ref.watch(windowProvider);
    if (!ref.watch(desktopWindowControllerProvider).isDesktop ||
        !(window.preferences.borderless || window.preferences.fullScreen)) {
      return const SizedBox.shrink();
    }
    final actions = ref.read(windowProvider.notifier);
    final config = ref.watch(audioEffectProvider).config;
    return SizedBox(
      height: 38,
      child: GlassPanel(
        borderRadius: BorderRadius.zero,
        tintOpacity: 0.35,
        child: Row(
          children: [
            Expanded(
              child: DragToMoveArea(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onDoubleTap: actions.toggleMaximize,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'ACE // LOSSLESS   ·   ${config.enabled ? 'DSP · ${config.preset.displayName}' : '原声直出'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: window.preferences.fullScreen
                  ? '退出全屏 (F11)'
                  : '全屏 (F11)',
              iconSize: 16,
              onPressed: actions.toggleFullScreen,
              icon: Icon(
                window.preferences.fullScreen
                    ? Icons.fullscreen_exit
                    : Icons.fullscreen,
              ),
            ),
            IconButton(
              tooltip: '最小化',
              iconSize: 16,
              onPressed: actions.minimize,
              icon: const Icon(Icons.remove),
            ),
            IconButton(
              tooltip: window.isMaximized ? '还原' : '最大化',
              iconSize: 16,
              onPressed: actions.toggleMaximize,
              icon: Icon(
                window.isMaximized ? Icons.filter_none : Icons.crop_square,
              ),
            ),
            IconButton(
              tooltip: '关闭',
              iconSize: 16,
              onPressed: actions.close,
              style: ButtonStyle(
                overlayColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.hovered)
                      ? Colors.red.withValues(alpha: 0.25)
                      : null,
                ),
              ),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}
