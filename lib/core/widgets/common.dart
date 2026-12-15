import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_tone.dart';
import '../theme/app_typography.dart';

/// Raised white card with 14px radius ([raisedSurface]).
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.s6),
    this.onTap,
    this.width,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double? width;

  @override
  Widget build(BuildContext context) {
    // Raised like every other list card (calendar agenda).
    return Container(
      width: width,
      decoration: raisedSurface(radius: AppRadius.xl),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Square bordered icon button from the calendar header
/// (`p-2 rounded-lg border border-gray-200 bg-white`, 18px gray-700 icon).
class HeaderIconButton extends StatelessWidget {
  const HeaderIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.badgeCount = 0,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final int badgeCount;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      width: 36,
      height: 36,
      child: Material(
        color: AppColors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.gray200, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Center(child: Icon(icon, size: 18, color: AppColors.gray700)),
        ),
      ),
    );

    final stack = Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        if (badgeCount > 0)
          Positioned(
            top: 4,
            right: 4,
            child: Container(
              constraints: const BoxConstraints(minWidth: 14),
              height: 14,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: AppColors.red500,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: AppColors.white),
              ),
              alignment: Alignment.center,
              child: Text(
                badgeCount > 99 ? '99+' : '$badgeCount',
                style: const TextStyle(
                  fontSize: 9,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: AppColors.white,
                ),
              ),
            ),
          ),
      ],
    );
    return tooltip == null ? stack : Tooltip(message: tooltip!, child: stack);
  }
}

/// Search field from the portal (`bg-[#E5E6EE] rounded-lg`, search icon
/// on the left, "Search..." placeholder).
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    this.hint = 'Search...',
    this.onChanged,
    this.initialValue,
  });

  final String hint;
  final ValueChanged<String>? onChanged;

  /// Text already in the box when it opens.
  final String? initialValue;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: TextFormField(
        initialValue: initialValue,
        onChanged: onChanged,
        style: AppText.input,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(
            LucideIcons.search,
            size: 18,
            color: AppColors.gray500,
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 40,
            minHeight: 40,
          ),
          contentPadding: const EdgeInsets.only(right: 16),
        ),
      ),
    );
  }
}

/// Booking status pill (`Badge variant="outline" rounded-md px-2.5 py-0.5`).
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, required this.colors});

  final String label;
  final StatusColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        label,
        style: AppText.xs.copyWith(
          fontWeight: FontWeight.w500,
          color: colors.foreground,
        ),
      ),
    );
  }
}

/// Workspace / user initials tile (`bg-[#3244F9] text-white font-semibold`).
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({
    super.key,
    required this.name,
    this.size = 24,
    this.radius = AppRadius.md,
    this.fontSize = 12,
  });

  final String name;
  final double size;
  final double radius;
  final double fontSize;

  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Text(
        initials(name),
        style: TextStyle(
          fontSize: fontSize,
          height: 1,
          fontWeight: FontWeight.w600,
          color: AppColors.white,
        ),
      ),
    );
  }
}

/// An SVG asset tinted to a single colour (the web uses CSS filters for this).
class SvgIcon extends StatelessWidget {
  const SvgIcon(this.asset, {super.key, this.size = 20, this.color});

  final String asset;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      colorFilter: color == null
          ? null
          : ColorFilter.mode(color!, BlendMode.srcIn),
    );
  }
}
