import 'package:material_ui/material_ui.dart';

/// Rhine × Folia razor-thin precision interactive bar (2px hairline resting,
/// smoothly expands to 4px on hover/drag with a crisp vertical needle cursor).
class PrecisionBar extends StatefulWidget {
  const PrecisionBar({
    super.key,
    required this.value,
    this.min = 0,
    this.max = 1,
    this.onChangeStart,
    this.onChanged,
    this.onChangeEnd,
    this.height = 16,
    this.trackHeight = 2.0,
    this.hoverTrackHeight = 4.0,
    this.activeColor,
    this.inactiveColor,
    this.showNeedle = true,
    this.gestureScope,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final double height;
  final double trackHeight;
  final double hoverTrackHeight;
  final Color? activeColor;
  final Color? inactiveColor;
  final bool showNeedle;
  final Object? gestureScope;
  bool get _enabled => onChanged != null && max > min;

  @override
  State<PrecisionBar> createState() => _PrecisionBarState();
}

class _PrecisionBarState extends State<PrecisionBar> {
  bool _hovered = false;
  bool _dragging = false;
  double? _lastDragValue;

  @override
  void didUpdateWidget(covariant PrecisionBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget._enabled || widget.gestureScope != oldWidget.gestureScope) {
      _dragging = false;
      _lastDragValue = null;
    }
  }

  void _finishDrag() {
    if (!_dragging) return;
    final value = _lastDragValue ?? widget.value;
    setState(() {
      _dragging = false;
      _lastDragValue = null;
    });
    widget.onChangeEnd?.call(value);
  }

  double _valueForLocalX(double dx, double width) {
    if (width <= 0 || widget.max <= widget.min) return widget.min;
    final ratio = (dx / width).clamp(0.0, 1.0);
    return widget.min + ratio * (widget.max - widget.min);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget._enabled;
    final fraction = widget.max > widget.min
        ? ((widget.value - widget.min) / (widget.max - widget.min)).clamp(
            0.0,
            1.0,
          )
        : 0.0;
    final accent = widget.activeColor ?? Theme.of(context).colorScheme.primary;
    final inactive =
        widget.inactiveColor ?? Colors.white.withValues(alpha: 0.14);
    final activeHeight = (_hovered || _dragging) && enabled
        ? widget.hoverTrackHeight
        : widget.trackHeight;

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            key: ValueKey((widget.gestureScope, enabled)),
            behavior: HitTestBehavior.opaque,
            onTapDown: !enabled
                ? null
                : (details) {
                    final next = _valueForLocalX(
                      details.localPosition.dx,
                      width,
                    );
                    widget.onChangeStart?.call(next);
                    widget.onChanged?.call(next);
                    widget.onChangeEnd?.call(next);
                  },
            onHorizontalDragStart: !enabled
                ? null
                : (details) {
                    final next = _valueForLocalX(
                      details.localPosition.dx,
                      width,
                    );
                    _dragging = true;
                    _lastDragValue = next;
                    setState(() {});
                    widget.onChangeStart?.call(next);
                    widget.onChanged?.call(next);
                  },
            onHorizontalDragUpdate: !enabled
                ? null
                : (details) {
                    if (!_dragging) return;
                    final next = _valueForLocalX(
                      details.localPosition.dx,
                      width,
                    );
                    _lastDragValue = next;
                    widget.onChanged?.call(next);
                  },
            onHorizontalDragEnd: !enabled ? null : (_) => _finishDrag(),
            onHorizontalDragCancel: enabled ? _finishDrag : null,
            child: SizedBox(
              height: widget.height,
              width: double.infinity,
              child: Stack(
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    height: activeHeight,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: inactive,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 90),
                    height: activeHeight,
                    width: width * fraction,
                    decoration: BoxDecoration(
                      color: enabled ? accent : Colors.white24,
                      borderRadius: BorderRadius.circular(1),
                      boxShadow: enabled && (_hovered || _dragging)
                          ? [
                              BoxShadow(
                                color: accent.withValues(alpha: 0.45),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                  ),
                  if (widget.showNeedle && enabled && fraction > 0)
                    Positioned(
                      left: (width * fraction - 1.2).clamp(
                        0.0,
                        (width - 2.4).clamp(0.0, double.infinity),
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: _hovered || _dragging ? 3 : 2,
                        height: _hovered || _dragging ? 12 : 8,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6F4EE),
                          borderRadius: BorderRadius.circular(1),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.6),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
