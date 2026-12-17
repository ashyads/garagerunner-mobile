import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_typography.dart';
import 'app_tone.dart';

/// Corner radii. The portal sets `--radius: 0.625rem` (10px).
abstract final class AppRadius {
  /// `rounded` (4px): trend badges, small logos.
  static const xs = 4.0;

  /// `rounded-md` → radius - 2px.
  static const md = 8.0;

  /// `rounded-lg` → --radius. Buttons, nav items.
  static const lg = 10.0;

  /// `rounded-xl` → radius + 4px. Cards, workspace switcher.
  static const xl = 14.0;

  /// Sheets and popovers (`rounded-[24px]`).
  static const sheet = 24.0;
}

/// Spacing follows Tailwind's 4px grid.
abstract final class AppSpace {
  static const s1 = 4.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 20.0;
  static const s6 = 24.0;
  static const s8 = 32.0;
}

/// Fixed sizes copied from the portal.
abstract final class AppSize {
  /// Default button height: `h-10` (40) plus 30% for easier tapping.
  // REVERT (button height): was 40.0.
  static const button = 52.0;

  /// Large call-to-action height (auth screens).
  static const buttonLg = 52.0;

  /// Full-width panel action height (Generate Invoice, the details
  /// screens' Edit / Checkout): the same as [button], so every button in
  /// the app (and the web dashboard on phones) is one height.
  // REVERT (button height): was 57.0 (44 plus 30%), before that 44.0.
  static const buttonCta = 52.0;

  /// Small button height (`h-9`).
  static const buttonSm = 36.0;

  /// Mobile header height (`h-14` on the calendar).
  static const header = 56.0;

  /// Bottom navigation bar height (before the safe-area inset).
  static const bottomNav = 64.0;

  /// Mobile sidebar width (shadcn `SIDEBAR_WIDTH_MOBILE` 18rem).
  static const drawer = 288.0;
}

abstract final class AppTheme {
  static ThemeData get light {
    final base = ThemeData(useMaterial3: true, brightness: Brightness.light);
    return base.copyWith(
      colorScheme: const ColorScheme.light(
        primary: AppColors.primary,
        onPrimary: AppColors.white,
        secondary: AppColors.bgLight,
        onSecondary: AppColors.navIcon,
        surface: AppColors.white,
        onSurface: AppColors.gray900,
        error: AppColors.red600,
        outline: AppColors.gray200,
      ),
      scaffoldBackgroundColor: AppColors.white,
      splashFactory: InkRipple.splashFactory,
      dividerColor: AppColors.gray200,
      dividerTheme: const DividerThemeData(
        color: AppColors.gray200,
        thickness: 1,
        space: 1,
      ),
      textTheme: base.textTheme.copyWith(
        bodySmall: AppText.xs,
        bodyMedium: AppText.sm,
        bodyLarge: AppText.base,
        titleSmall: AppText.sm.copyWith(fontWeight: FontWeight.w600),
        titleMedium: AppText.headerTitle,
        titleLarge: AppText.xl.copyWith(fontWeight: FontWeight.w700),
        labelLarge: AppText.buttonPositive,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: AppSize.header,
        titleTextStyle: AppText.headerTitle,
        iconTheme: const IconThemeData(color: AppColors.gray700, size: 18),
        systemOverlayStyle: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
        ),
      ),
      iconTheme: const IconThemeData(color: AppColors.gray700, size: 18),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.bgLight,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        hintStyle: AppText.placeholder,
        border: _inputBorder(AppColors.gray300),
        enabledBorder: _inputBorder(AppColors.gray300),
        focusedBorder: _inputBorder(AppColors.primary),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
        ),
      ),
      // Popup menus: white card, hairline border, soft navy shadow.
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: Tone.navy.withValues(alpha: 0.2),
        menuPadding: const EdgeInsets.symmetric(vertical: 6),
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Tone.hairline),
        ),
        labelTextStyle: WidgetStatePropertyAll(
          AppText.sm.copyWith(color: Tone.ink, fontWeight: FontWeight.w500),
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        width: AppSize.drawer,
        shape: RoundedRectangleBorder(),
      ),
    );
  }

  static OutlineInputBorder _inputBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.md),
    borderSide: BorderSide(color: color, width: 0.8),
  );
}
