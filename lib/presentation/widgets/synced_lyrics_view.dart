import 'dart:async';
import 'dart:math';

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';

import '../../domain/models/lyric_document.dart';
import 'glass_panel.dart';

class SyncedLyricsView extends StatefulWidget {
  const SyncedLyricsView({
    super.key,
    required this.document,
    required this.activeIndex,
    required this.isLoading,
    required this.onSeekLine,
    required this.onImportLyric,
    required this.onManageDirectories,
    this.pureStageStyle = false,
    this.transparentMode = false,
  });
  final bool pureStageStyle, transparentMode;
  final LyricDocument? document;
  final int activeIndex;
  final bool isLoading;
  final ValueChanged<Duration> onSeekLine;
  final VoidCallback onImportLyric, onManageDirectories;
  @override
  State<SyncedLyricsView> createState() => _SyncedLyricsViewState();
}

class _SyncedLyricsViewState extends State<SyncedLyricsView> {
  final _controller = ScrollController();
  List<GlobalKey> _keys = [];
  Timer? _resume;
  bool _following = true;
  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _resume?.cancel();
    _following = true;
    _keys = List.generate(
      widget.document?.lines.length ?? 0,
      (_) => GlobalKey(),
    );
    _scheduleFollow();
  }

  @override
  void didUpdateWidget(covariant SyncedLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document != widget.document) {
      _reset();
    } else if (oldWidget.activeIndex != widget.activeIndex) {
      _scheduleFollow();
    }
  }

  void _scheduleFollow() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_following || widget.document?.isSynced != true) return;
    final index = widget.activeIndex;
    if (index < 0 || index >= _keys.length) return;
    final context = _keys[index].currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        alignment: 0.4,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  });
  void _manualScroll() {
    _following = false;
    _resume?.cancel();
    _resume = Timer(const Duration(milliseconds: 3500), () {
      _following = true;
      _scheduleFollow();
    });
  }

  @override
  void dispose() {
    _resume?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final document = widget.document;
    if (document == null || document.lines.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: _emptyPanel(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lyrics_outlined, size: 42),
                  const SizedBox(height: 12),
                  const Text('尚未找到歌词'),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: widget.onImportLyric,
                        child: const Text('导入 .lrc 歌词'),
                      ),
                      TextButton(
                        onPressed: widget.onManageDirectories,
                        child: const Text('管理歌词文件夹'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        if (!document.isSynced)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('纯文本歌词（无时间轴）', style: TextStyle(color: Colors.white70)),
          ),
        Expanded(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [0, 0.08, 0.92, 1],
            ).createShader(bounds),
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollStartNotification &&
                        notification.dragDetails != null ||
                    notification is ScrollUpdateNotification &&
                        notification.dragDetails != null ||
                    notification is UserScrollNotification &&
                        notification.direction != ScrollDirection.idle) {
                  _manualScroll();
                } else if (!_following &&
                    notification is ScrollEndNotification) {
                  _manualScroll();
                }
                return false;
              },
              child: SingleChildScrollView(
                controller: _controller,
                padding: const EdgeInsets.symmetric(
                  vertical: 80,
                  horizontal: 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < document.lines.length; i++)
                      _line(context, document, i),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyPanel({required Widget child}) =>
      widget.transparentMode ? child : GlassPanel(child: child);

  Widget _line(BuildContext context, LyricDocument document, int index) {
    final line = document.lines[index];
    final active = document.isSynced && index == widget.activeIndex;
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      key: _keys[index],
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              width: 3,
              color: active && !widget.transparentMode
                  ? accent
                  : Colors.transparent,
            ),
          ),
        ),
        child: InkWell(
          key: ValueKey('lyric-line-$index'),
          borderRadius: BorderRadius.circular(12),
          mouseCursor: document.isSynced
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          hoverColor: Colors.white.withValues(alpha: 0.06),
          onTap: !document.isSynced
              ? null
              : () {
                  _resume?.cancel();
                  _following = true;
                  widget.onSeekLine(
                    Duration(
                      milliseconds: max(
                        0,
                        line.timestampMs - document.offsetMs,
                      ),
                    ),
                  );
                  _scheduleFollow();
                },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 350),
                  style: TextStyle(
                    fontSize: active
                        ? (widget.pureStageStyle || widget.transparentMode
                              ? 27
                              : 22)
                        : (widget.pureStageStyle ? 19 : 16),
                    fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    color: active ? Colors.white : Colors.white70,
                    shadows: widget.pureStageStyle || widget.transparentMode
                        ? const [
                            Shadow(color: Colors.black, blurRadius: 8),
                            Shadow(color: Colors.black87, blurRadius: 22),
                          ]
                        : active
                        ? [
                            Shadow(
                              color: accent.withValues(alpha: 0.5),
                              blurRadius: 12,
                            ),
                          ]
                        : [],
                  ),
                  child: Text(line.text, textAlign: TextAlign.center),
                ),
                if (line.translation != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      line.translation!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        shadows: widget.pureStageStyle || widget.transparentMode
                            ? const [
                                Shadow(color: Colors.black, blurRadius: 8),
                                Shadow(color: Colors.black87, blurRadius: 22),
                              ]
                            : null,
                        fontSize: 14,
                        color: Colors.white70,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
