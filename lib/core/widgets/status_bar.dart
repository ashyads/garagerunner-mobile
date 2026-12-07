import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Status-bar (clock, network, battery) icon colour for the area under it.
///
/// Wrap a dark header in `StatusBarStyle(light: true, ...)` and the icons
/// turn white while it sits under the status bar; elsewhere the app-wide
/// default (dark icons on white) applies. Flutter reads the region at the
/// top edge for the status bar and the one at the bottom edge for the
/// system navigation bar, and the innermost region wins.
class StatusBarStyle extends StatelessWidget {
  const StatusBarStyle({
    super.key,
    required this.child,
    this.light = false,
    this.lightNav = false,
  });

  /// White status-bar icons (for dark headers).
  final bool light;

  /// White system navigation-bar icons (for the dark bottom nav).
  final bool lightNav;
  final Widget child;

  static SystemUiOverlayStyle style({
    bool light = false,
    bool lightNav = false,
  }) => SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: light ? Brightness.light : Brightness.dark,
    // iOS reads the bar's background brightness instead.
    statusBarBrightness: light ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: lightNav
        ? Brightness.light
        : Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: style(light: light, lightNav: lightNav),
    child: child,
  );
}
