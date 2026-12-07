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
enum AppButtonSize { normal, small, large }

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

    final Color bg;
    final Color border;
    TextStyle text;
    if (!enabled) {
      bg = AppColors.disabled;
      border = AppColors.disabled;
      text = (positive ? AppText.buttonPositive : AppText.buttonNegative)
          .copyWith(color: AppColors.white);
    } else if (positive) {
      bg = AppColors.primary;
      border = AppColors.primary;
      text = AppText.buttonPositive;
    } else {
      bg = AppColors.white;
      border = AppColors.gray200;
      text = AppText.buttonNegative;
    }

    if (large) text = text.copyWith(fontSize: 16, height: 24 / 16);

    // Pressed state mirrors the web hover: primary/90 or gray-50.
    final overlay = positive
        ? AppColors.white.withValues(alpha: 0.10)
        : AppColors.gray50;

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

    return SizedBox(
      height: large
          ? AppSize.buttonLg
          : small
          ? AppSize.buttonSm
          : AppSize.button,
      width: expand ? double.infinity : null,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            large ? AppRadius.xl : AppRadius.lg,
          ),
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
  }
}
