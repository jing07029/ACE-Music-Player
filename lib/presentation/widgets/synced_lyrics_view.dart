import 'dart:async';
import 'dart:math';

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';

import '../../domain/models/lyric_document.dart';
import 'ace_icons.dart';
import 'glass_panel.dart';

/// Folia-inspired airy fluid synced lyrics renderer with smooth distance-based
/// opacity/scale cascade, generous typography, soft edge fade mask, and smart
/// manual-scroll pause/resume.
class SyncedLyricsView extends StatefulWidget {
  const SyncedLyricsView({
    super.key,
    required this.document,
    required this.activeIndex,
    required this.isLoading,
    required this.onSeekLine,
    this.onImportLyric,
    this.onManageDirectories,
    this.pureStageStyle = false,
    this.transparentMode = false,
  });

  final LyricDocument? document;
  final int activeIndex;
  final bool isLoading, pureStageStyle, transparentMode;
  final ValueChanged<Duration> onSeekLine;
  final VoidCallback? onImportLyric, onManageDirectories;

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
        alignment: 0.42,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  });

  void _manualScroll() {
    _following = false;
    _resume?.cancel();
    _resume = Timer(const Duration(milliseconds: 3500), () {
      if (!mounted) return;
      _following = true;
      _scheduleFollow();
      WidgetsBinding.instance.scheduleFrame();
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
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    final document = widget.document;
    if (document == null || document.lines.isEmpty) {
      if (widget.onImportLyric == null && widget.onManageDirectories == null) {
        return const Center(
          child: Text(
            '暂无歌词',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 14,
              shadows: [Shadow(color: Colors.black54, blurRadius: 12)],
            ),
          ),
        );
      }
      return Center(
        child: SingleChildScrollView(
          child: GlassPanel(
            tintOpacity: widget.transparentMode ? 0.34 : 0.56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AceIcon(
                    AceIconType.lyrics,
                    size: 32,
                    color: Colors.white54,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '尚未找到歌词',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (widget.onImportLyric != null)
                        FilledButton(
                          onPressed: widget.onImportLyric,
                          child: const Text('导入 .lrc 歌词'),
                        ),
                      if (widget.onManageDirectories != null)
                        OutlinedButton(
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
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '纯文本歌词（无时间轴）',
              style: TextStyle(
                fontSize: 11.5,
                letterSpacing: 0.6,
                color: Colors.white.withValues(alpha: 0.58),
              ),
            ),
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
              stops: [0, 0.10, 0.90, 1],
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
              child: RepaintBoundary(
                child: SingleChildScrollView(
                  controller: _controller,
                  padding: const EdgeInsets.symmetric(
                    vertical: 92,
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
        ),
      ],
    );
  }

  Widget _line(BuildContext context, LyricDocument document, int index) {
    final line = document.lines[index];
    final active = document.isSynced && index == widget.activeIndex;
    final distance = document.isSynced && widget.activeIndex >= 0
        ? (index - widget.activeIndex).abs()
        : 0;
    final accent = Theme.of(context).colorScheme.primary;
    final stage = widget.pureStageStyle || widget.transparentMode;

    // Folia-inspired progressive depth attenuation
    final alpha = active
        ? 1.0
        : !document.isSynced
        ? 0.82
        : distance == 1
        ? 0.56
        : distance == 2
        ? 0.36
        : 0.24;

    final fontSize = active ? (stage ? 28.0 : 23.0) : (stage ? 18.0 : 16.0);

    final shadows = stage
        ? [
            const Shadow(color: Colors.black, blurRadius: 8),
            Shadow(
              color: active ? accent.withValues(alpha: 0.38) : Colors.black87,
              blurRadius: 22,
            ),
          ]
        : active
        ? [Shadow(color: accent.withValues(alpha: 0.35), blurRadius: 14)]
        : const <Shadow>[];

    return Padding(
      key: _keys[index],
      padding: EdgeInsets.symmetric(vertical: stage ? 10 : 7),
      child: InkWell(
        key: ValueKey('lyric-line-$index'),
        borderRadius: BorderRadius.circular(6),
        mouseCursor: document.isSynced
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        hoverColor: Colors.white.withValues(alpha: 0.05),
        onTap: !document.isSynced
            ? null
            : () {
                _resume?.cancel();
                _following = true;
                widget.onSeekLine(
                  Duration(
                    milliseconds: max(0, line.timestampMs - document.offsetMs),
                  ),
                );
                _scheduleFollow();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 300),
            opacity: alpha,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  style: TextStyle(
                    fontSize: fontSize,
                    height: 1.35,
                    letterSpacing: active ? 0.4 : 0.1,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    color: const Color(0xFFFAF8F3),
                    shadows: shadows,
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
                        fontSize: active ? 15 : 13.5,
                        height: 1.35,
                        color: Colors.white.withValues(
                          alpha: active ? 0.78 : 0.60,
                        ),
                        shadows: stage
                            ? const [
                                Shadow(color: Colors.black87, blurRadius: 8),
                              ]
                            : null,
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
