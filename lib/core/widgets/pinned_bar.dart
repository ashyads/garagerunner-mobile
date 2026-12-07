import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_tone.dart';

/// Frosted action bar pinned to the bottom of a form page or sheet. Content
/// scrolls behind it, softly blurred.
class PinnedActionBar extends StatelessWidget {
  const PinnedActionBar({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 12),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.9),
          border: const Border(top: BorderSide(color: Tone.hairline)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(padding: padding, child: child),
        ),
      ),
    ),
  );
}

/// Lays [body] out full height with [bar] floating over its bottom edge.
/// The body sees the bar's height as its bottom `MediaQuery` padding: give
/// scroll views [pinnedBarInset] as their bottom padding so the last field
/// can scroll clear of the bar.
class PinnedBarLayout extends StatelessWidget {
  const PinnedBarLayout({
    super.key,
    required this.body,
    required this.bar,
    this.background = Colors.transparent,
  });

  final Widget body;
  final Widget? bar;
  final Color background;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: background,
    // Hosts (sheets, pages) already handle the keyboard.
    resizeToAvoidBottomInset: false,
    extendBody: true,
    body: body,
    bottomNavigationBar: bar,
  );
}

/// Bottom padding for a scroll view under a [PinnedBarLayout] (or a
/// `Scaffold(extendBody: true)` with a pinned bar): the bar's height plus
/// [gap].
double pinnedBarInset(BuildContext context, [double gap = 20]) =>
    MediaQuery.paddingOf(context).bottom + gap;
