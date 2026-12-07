import '../../domain/models/audio_effect_config.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../providers/audio_effect_provider.dart';
import '../providers/window_provider.dart';
import 'ace_icons.dart';
import 'glass_panel.dart';

/// Custom frameless desktop title bar.
/// Shown ONLY in windowed borderless mode (`borderless && !fullScreen`).
/// Completely hidden in fullscreen so fullscreen stays 100% pure without
/// any minimize/maximize/close chrome.
class DesktopTitleBar extends ConsumerWidget {
  const DesktopTitleBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDesktop = ref.watch(desktopWindowControllerProvider).isDesktop;
    final window = ref.watch(windowProvider);
    if (!isDesktop ||
        !window.preferences.borderless ||
        window.preferences.fullScreen) {
      return const SizedBox.shrink();
    }
    final actions = ref.read(windowProvider.notifier);
    final audio = ref.watch(audioEffectProvider);
    final config = audio.config;
    final dspActive = config.enabled && !audio.effectiveExclusiveActive;
    final accent = Theme.of(context).colorScheme.primary;

    return SizedBox(
      height: 36,
      child: GlassPanel(
        borderRadius: BorderRadius.zero,
        blurSigma: 12,
        tintOpacity: 0.62,
        highlightBorder: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: DragToMoveArea(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: actions.toggleMaximize,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: dspActive
                                  ? accent
                                  : Colors.white.withValues(alpha: 0.45),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              'ACE // LOSSLESS   ·   ${audio.effectiveExclusiveActive ? (config.exclusiveMode == AudioExclusiveMode.autoWhenSolo ? 'Hi-Fi · 智能独占' : 'Hi-Fi · WASAPI 独占') : (dspActive ? 'EQ10 · ${config.preset.displayName}' : '原声直出')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontFamily: 'monospace',
                                letterSpacing: 1.1,
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              AceIconButton(
                icon: AceIconType.fullscreen,
                tooltip: '全屏 (F11)',
                size: 36,
                iconSize: 14,
                onPressed: actions.toggleFullScreen,
              ),
              AceIconButton(
                icon: AceIconType.restore,
                tooltip: '切换桌面悬浮窗',
                size: 36,
                iconSize: 14,
                onPressed: actions.enterDesktopMiniMode,
              ),
              AceIconButton(
                icon: AceIconType.minimize,
                tooltip: '最小化',
                size: 36,
                iconSize: 14,
                onPressed: actions.minimize,
              ),
              AceIconButton(
                icon: window.isMaximized
                    ? AceIconType.restore
                    : AceIconType.maximize,
                tooltip: window.isMaximized ? '还原' : '最大化',
                size: 36,
                iconSize: 13,
                onPressed: actions.toggleMaximize,
              ),
              AceIconButton(
                icon: AceIconType.close,
                tooltip: '关闭',
                size: 36,
                iconSize: 14,
                dangerHover: true,
                onPressed: actions.close,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
