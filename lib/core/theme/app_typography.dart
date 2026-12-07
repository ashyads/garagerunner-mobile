import 'package:flutter/painting.dart';

import 'app_colors.dart';

/// Type scale copied from the portal.
///
/// The portal loads Inter but never applies it, so every page renders in the
/// platform UI font (`ui-sans-serif, system-ui`): Roboto on Android and
/// SF Pro on iOS. Flutter's default font is the same, so no `fontFamily` is
/// set here. To switch to Inter later, set `fontFamily` once in
/// `AppTheme.light`.
///
/// Tailwind sizes and line heights:
/// text-xs 12/16 · text-sm 14/20 · text-base 16/24 · text-lg 18/28
/// text-xl 20/28 · text-2xl 24/32 · text-4xl 36/40
abstract final class AppText {
  static TextStyle _s(
    double size,
    double lineHeight,
    FontWeight weight, [
    Color color = AppColors.gray900,
  ]) => TextStyle(
    fontSize: size,
    height: lineHeight / size,
    fontWeight: weight,
    color: color,
    letterSpacing: 0,
  );

  // Raw scale
  static final xs = _s(12, 16, FontWeight.w400);
  static final sm = _s(14, 20, FontWeight.w400);
  static final base = _s(16, 24, FontWeight.w400);
  static final lg = _s(18, 28, FontWeight.w400);
  static final xl = _s(20, 28, FontWeight.w400);
  static final xxl = _s(24, 32, FontWeight.w400);

  // ── Semantic styles (each names the web element it copies) ──

  /// Mobile page header title (`text-base font-semibold text-gray-900`).
  static final headerTitle = _s(16, 24, FontWeight.w600, AppColors.gray900);

  /// Calendar header date-range chip (`text-sm font-semibold text-gray-800`).
  static final headerChip = _s(14, 20, FontWeight.w600, AppColors.gray800);

  /// Card title, e.g. "Top Breeds" (`text-lg font-semibold`).
  static final cardTitle = _s(18, 28, FontWeight.w600, AppColors.textDark);

  /// Dashboard stat value (`text-4xl font-bold`, #404563).
  static final statValue = _s(36, 40, FontWeight.w700, AppColors.textSecondary);

  /// Dashboard stat label (`text-sm font-semibold text-slate-500`).
  static final statLabel = _s(14, 20, FontWeight.w600, AppColors.slate500);

  /// Dashboard period select (`text-xs text-slate-500`).
  static final statPeriod = _s(12, 16, FontWeight.w400, AppColors.slate500);

  /// Trend badge (`text-xs font-medium text-white`).
  static final badge = _s(12, 16, FontWeight.w500, AppColors.white);

  /// Sidebar item (`text-xs font-medium`, mobile breakpoint).
  static final navItem = _s(12, 16, FontWeight.w500, AppColors.navText);

  /// Sidebar "Others" item (`text-xs`, regular).
  static final navItemRegular = _s(12, 16, FontWeight.w400, AppColors.navText);

  /// Workspace name in the switcher (`text-xs font-semibold #2B2829`).
  static final workspaceName = _s(12, 15, FontWeight.w600, AppColors.navIcon);

  /// Workspace phone | user line (`text-[10px] #707070`).
  static final workspaceMeta = _s(
    10,
    15,
    FontWeight.w400,
    AppColors.workspaceMeta,
  );

  /// List tabs (`text-md font-medium`, Today / Upcoming / Past).
  static final tab = _s(16, 24, FontWeight.w500, AppColors.textInactive);

  /// Table cell primary text (`font-semibold text-gray-900`, 14px).
  static final cellStrong = _s(14, 20, FontWeight.w600, AppColors.gray900);

  /// Table cell secondary text (`font-medium` #433E3F).
  static final cellBody = _s(14, 20, FontWeight.w500, AppColors.bgAvatar);

  /// Table cell caption (`text-xs text-gray-500`).
  static final cellCaption = _s(12, 16, FontWeight.w400, AppColors.gray500);

  /// Buttons (`text-sm`): positive is semibold, negative is medium.
  static final buttonPositive = _s(14, 20, FontWeight.w600, AppColors.white);
  static final buttonNegative = _s(14, 20, FontWeight.w500, AppColors.gray700);

  /// Empty state title / body (`text-lg font-medium`, `text-sm`, gray-500).
  static final emptyTitle = _s(18, 28, FontWeight.w500, AppColors.gray500);
  static final emptyBody = _s(14, 20, FontWeight.w400, AppColors.gray500);

  /// Input text and placeholder (`text-base`, placeholder gray-500).
  static final input = _s(16, 24, FontWeight.w400, AppColors.textDark);
  static final placeholder = _s(16, 24, FontWeight.w400, AppColors.gray500);

  /// Section label above a group (`text-xs font-medium`).
  static final sectionLabel = _s(12, 16, FontWeight.w500, AppColors.textMuted);
}
