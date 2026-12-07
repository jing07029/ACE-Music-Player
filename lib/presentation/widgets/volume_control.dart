import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'precision_bar.dart';

const volumeLockTooltip = '独占 100% 满音量直通已锁定；可在「音效与设置」开启软件音量调节';

class VolumeWheelRegion extends StatelessWidget {
  const VolumeWheelRegion({
    super.key,
    required this.onStep,
    required this.child,
  });

  final ValueChanged<double> onStep;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerSignal: (event) {
      if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
        GestureBinding.instance.pointerSignalResolver.register(
          event,
          (_) => onStep(event.scrollDelta.dy < 0 ? 0.04 : -0.04),
        );
      }
    },
    child: child,
  );
}

class VolumeSlider extends StatelessWidget {
  const VolumeSlider({
    super.key,
    required this.sliderKey,
    required this.volume,
    required this.muted,
    required this.locked,
    required this.onChanged,
    this.showOutputLabel = false,
  });

  final Key sliderKey;
  final double volume;
  final bool muted, locked, showOutputLabel;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final silent = muted || volume == 0;
    final value = silent ? 0.0 : (locked ? 1.0 : volume);
    final slider = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (showOutputLabel && !locked)
              const Expanded(
                child: Text(
                  'OUTPUT',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontFamily: 'monospace',
                    color: Colors.white54,
                  ),
                ),
              ),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  locked
                      ? 'LOCK 100%'
                      : (silent ? 'MUTE' : '${(volume * 100).round()}%'),
                  style: TextStyle(
                    color: locked ? const Color(0xFFFCD34D) : Colors.white70,
                    fontSize: 10,
                    fontFamily: 'monospace',
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
        PrecisionBar(
          key: sliderKey,
          value: value,
          height: 20,
          trackHeight: 3,
          hoverTrackHeight: 5,
          onChanged: locked ? null : onChanged,
        ),
      ],
    );
    return locked ? Tooltip(message: volumeLockTooltip, child: slider) : slider;
  }
}
