import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';

/// The portal's two button variants (`components/ui/button.tsx`).
///
/// * positive: solid `--primary`, white semibold text (calendar "Create New").
/// * negative: white with a gray-200 outline, gray-700 medium text
///   (inventory "Import"). Use it for Cancel / Close and other secondary
///   actions.
///
/// Both are 40px high (`h-10`), 10px radius, 14px text. Disabled buttons
/// turn #CCCBCB with white text.
enum AppButtonVariant { positive, negative }

/// [large] is the full-width call to action on auth screens (52px, 16px text).
///
/// [cta] is the web checkout's Generate Invoice button:
/// `w-full h-11 bg-blue-600 hover:bg-blue-700 text-white rounded-xl text-xs
/// font-bold shadow-sm flex items-center justify-center gap-2` (44px high,
/// 14px radius, 14px text, 16px icon, 8px gap, small shadow).
enum AppButtonSize { normal, small, large, cta }

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.positive,
    this.size = AppButtonSize.normal,
    this.icon,
    this.expand = false,
  });

  const AppButton.positive({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = AppButtonSize.normal,
    this.icon,
    this.expand = false,
  }) : variant = AppButtonVariant.positive;

  const AppButton.negative({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = AppButtonSize.normal,
    this.icon,
    this.expand = false,
  }) : variant = AppButtonVariant.negative;

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final positive = variant == AppButtonVariant.positive;
    final small = size == AppButtonSize.small;
    final large = size == AppButtonSize.large;
    final cta = size == AppButtonSize.cta;

    final Color bg;
    final Color border;
    TextStyle text;
    if (!enabled) {
      bg = AppColors.disabled;
      border = AppColors.disabled;
      text = (positive ? AppText.buttonPositive : AppText.buttonNegative)
          .copyWith(color: AppColors.white);
    } else if (positive) {
      // REVERT (action colour): the old shade was AppColors.primary
      // (#3244F9). Swap these two lines back to revert.
      // bg = AppColors.primary;
      // border = AppColors.primary;
      bg = AppColors.action;
      border = AppColors.action;
      text = AppText.buttonPositive;
    } else {
      bg = AppColors.white;
      border = AppColors.gray200;
      text = AppText.buttonNegative;
    }

    // Every size uses the same 14px label so buttons read alike across
    // the app. REVERT (button text): large was 16px (`height: 24 / 16`) and
    // cta was the web's `text-xs font-bold` (12px, w700).
    // if (large) text = text.copyWith(fontSize: 16, height: 24 / 16);
    // if (cta) {
    //   text = text.copyWith(
    //     fontSize: 12,
    //     height: 16 / 12,
    //     fontWeight: FontWeight.w700,
    //   );
    // }

    // Pressed state mirrors the web hover: `hover:bg-blue-700`, or gray-50.
    // REVERT (action colour): positive buttons used a 10% white wash over
    // AppColors.primary before. Swap these lines back to revert.
    // final overlay = positive
    //     ? AppColors.white.withValues(alpha: 0.10)
    //     : AppColors.gray50;
    final overlay = positive ? AppColors.blue700 : AppColors.gray50;

    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: large ? 18 : 16, color: text.color),
          SizedBox(width: small ? 6 : 8),
        ],
        Flexible(
          child: Text(
            label,
            style: text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    final radius = BorderRadius.circular(
      large || cta ? AppRadius.xl : AppRadius.lg,
    );
    final button = SizedBox(
      height: switch (size) {
        AppButtonSize.large => AppSize.buttonLg,
        AppButtonSize.cta => AppSize.buttonCta,
        AppButtonSize.small => AppSize.buttonSm,
        AppButtonSize.normal => AppSize.button,
      },
      width: expand ? double.infinity : null,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          overlayColor: WidgetStatePropertyAll(overlay),
          splashColor: overlay,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: small ? 12 : 16),
            child: child,
          ),
        ),
      ),
    );
    if (!cta) return button;
    // `shadow-sm`.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 2,
            spreadRadius: -1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: button,
    );
  }
}
