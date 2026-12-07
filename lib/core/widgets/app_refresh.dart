import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';

import '../theme/app_typography.dart';
import '../theme/app_tone.dart';

/// Stand-in fetch until the screens' APIs are wired: the indicator shows
/// for a moment, then settles.
Future<void> mockRefresh() =>
    Future<void>.delayed(const Duration(milliseconds: 900));

enum _Mode { idle, armed, refreshing }

/// Pull-to-refresh for any vertical scroll view below it (ListView,
/// CustomScrollView, SingleChildScrollView).
///
/// At the top the page stretches down with a bounce and reveals, behind
/// the content, a ring that fills as you pull, a faint line and "Pull to
/// refresh". Past [trigger] it reads "Release to refresh"; letting go runs
/// [onRefresh] while the content is held down under a spinner.
///
/// [topInset] moves the indicator below the status bar for screens whose
/// content starts at the very top (profile heroes).
class AppRefresh extends StatefulWidget {
  const AppRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.topInset = 0,
    this.trigger = 80,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final double topInset;
  final double trigger;

  @override
  State<AppRefresh> createState() => _AppRefreshState();
}

class _AppRefreshState extends State<AppRefresh> {
  static const _band = 56.0;

  // Per-gesture UI state, kept out of the app stores on purpose.
  final _pull = ValueNotifier(0.0);
  final _mode = ValueNotifier(_Mode.idle);

  @override
  void dispose() {
    _pull.dispose();
    _mode.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    // Finger lifted while armed: start, even if no bounce frame follows.
    final released =
        n is ScrollEndNotification ||
        (n is UserScrollNotification && n.direction == ScrollDirection.idle);
    if (released) {
      if (_mode.value == _Mode.armed) _run();
      return false;
    }
    if (n is! ScrollUpdateNotification) return false;
    final pull = math.max(0.0, n.metrics.minScrollExtent - n.metrics.pixels);
    _pull.value = pull;
    if (_mode.value == _Mode.refreshing) return false;

    final dragging = n.dragDetails != null;
    if (dragging) {
      final armed = pull >= widget.trigger;
      if (armed && _mode.value != _Mode.armed) HapticFeedback.mediumImpact();
      _mode.value = armed ? _Mode.armed : _Mode.idle;
    } else if (_mode.value == _Mode.armed) {
      _run();
    }
    return false;
  }

  Future<void> _run() async {
    _mode.value = _Mode.refreshing;
    try {
      await Future.wait([
        widget.onRefresh(),
        // Long enough to read, even when the fetch is instant.
        Future<void>.delayed(const Duration(milliseconds: 600)),
      ]);
    } finally {
      if (mounted) _mode.value = _Mode.idle;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hold = widget.topInset + _band;
    return Stack(
      children: [
        // Behind the content: only visible where the content pulls away.
        Positioned(
          top: widget.topInset,
          left: 0,
          right: 0,
          height: _band,
          child: ValueListenableBuilder(
            valueListenable: _mode,
            builder: (_, mode, _) => ValueListenableBuilder(
              valueListenable: _pull,
              builder: (_, pull, _) => _Indicator(
                mode: mode,
                progress: mode == _Mode.refreshing
                    ? 1
                    : (pull / widget.trigger).clamp(0.0, 1.0),
              ),
            ),
          ),
        ),
        ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
          ),
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: ValueListenableBuilder(
              valueListenable: _mode,
              builder: (_, mode, child) => AnimatedPadding(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.only(
                  top: mode == _Mode.refreshing ? hold : 0,
                ),
                child: child,
              ),
              child: widget.child,
            ),
          ),
        ),
      ],
    );
  }
}

class _Indicator extends StatelessWidget {
  const _Indicator({required this.mode, required this.progress});

  final _Mode mode;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final label = switch (mode) {
      _Mode.idle => 'Pull to refresh',
      _Mode.armed => 'Release to refresh',
      _Mode.refreshing => 'Refreshing…',
    };
    return Opacity(
      opacity: progress.clamp(0.0, 1.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: mode == _Mode.refreshing
                    ? const CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: Tone.navy,
                        backgroundColor: Tone.hairline,
                      )
                    : CustomPaint(painter: _Ring(progress)),
              ),
              const SizedBox(width: 10),
              Text(
                label,
                style: AppText.xs.copyWith(
                  color: mode == _Mode.idle ? Tone.muted : Tone.navy,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // The faint line grows with the pull.
          Container(
            width: 24 + 96 * progress,
            height: 1,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(1),
              gradient: LinearGradient(
                colors: [
                  Tone.hairline.withValues(alpha: 0),
                  const Color(0xFFD5D9E2),
                  Tone.hairline.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Light track with a navy arc for the pull progress.
class _Ring extends CustomPainter {
  _Ring(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = Tone.hairline;
    canvas.drawOval(rect, track);
    if (progress <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      track
        ..color = Tone.navy
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.progress != progress;
}
