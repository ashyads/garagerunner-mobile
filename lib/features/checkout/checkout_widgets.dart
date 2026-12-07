import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';

/// `formatAmount`: ₹1,234.50 (two decimals, Indian grouping).
String formatAmount(num v) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
).format(v);

void checkoutNotReady(BuildContext context, String what) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$what is not connected yet')));
}

/// Field label (`text-[10px] font-bold text-slate-500 uppercase
/// tracking-wider`).
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.color = AppColors.slate500});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text.toUpperCase(),
        style: AppText.xs.copyWith(
          fontSize: 10,
          height: 1.4,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: color,
        ),
      ),
    );
  }
}

/// Tappable box that looks like the web picker triggers
/// (`h-10 rounded-lg border-slate-200 bg-slate-50 text-xs font-semibold`).
class BoxButton extends StatelessWidget {
  const BoxButton({
    super.key,
    required this.text,
    required this.onTap,
    this.icon,
    this.trailing = LucideIcons.chevronDown,
    this.white = false,
    this.height = 40,
  });

  final String text;
  final VoidCallback? onTap;
  final IconData? icon;
  final IconData? trailing;
  final bool white;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: Material(
        color: white ? AppColors.white : AppColors.slate50,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.slate200),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 14, color: AppColors.slate500),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.xs.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.slate700,
                      ),
                    ),
                  ),
                  if (trailing != null)
                    Icon(trailing, size: 16, color: AppColors.slate400),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Number input (`h-[38px] border-slate-200 rounded-lg bg-slate-50`),
/// optionally with the ₹/% toggle chip on the right.
class NumberBox extends StatelessWidget {
  const NumberBox({
    super.key,
    required this.fieldId,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.toggleLabel,
    this.onToggle,
    this.readOnlyText,
    this.decimals = true,
    this.warn = false,
  });

  /// Stable id for the input, so typing never rebuilds it.
  final String fieldId;
  final double value;
  final ValueChanged<double> onChanged;
  final bool enabled;
  final String? toggleLabel;
  final VoidCallback? onToggle;

  /// Shows a locked grey box with this text instead of an input.
  final String? readOnlyText;
  final bool decimals;
  final bool warn;

  static String fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final style = AppText.sm.copyWith(color: AppColors.slate700);
    if (readOnlyText != null) {
      return Container(
        height: 38,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.slate100,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.slate200),
        ),
        child: Text(
          readOnlyText!.isEmpty ? '—' : readOnlyText!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style.copyWith(color: AppColors.slate600),
        ),
      );
    }

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(
        color: warn ? AppColors.amber600 : AppColors.slate200,
      ),
    );
    return SizedBox(
      height: 38,
      child: TextFormField(
        // The field owns its text; flipping ₹/% starts it afresh.
        key: ValueKey('$fieldId-$toggleLabel'),
        initialValue: value == 0 ? '' : fmt(value),
        enabled: enabled,
        keyboardType: TextInputType.numberWithOptions(decimal: decimals),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            RegExp(decimals ? r'[0-9.]' : r'[0-9]'),
          ),
        ],
        style: style,
        onChanged: (t) => onChanged(double.tryParse(t) ?? 0),
        decoration: InputDecoration(
          isDense: true,
          hintText: '0',
          hintStyle: style.copyWith(color: AppColors.slate400),
          filled: true,
          fillColor: enabled ? AppColors.slate50 : AppColors.slate100,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          border: border,
          enabledBorder: border,
          disabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: const BorderSide(color: AppColors.blue600),
          ),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 36,
            minHeight: 28,
          ),
          suffixIcon: toggleLabel == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: InkWell(
                    onTap: enabled ? onToggle : null,
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Text(
                        toggleLabel!,
                        style: AppText.xs.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.slate700,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// "+ New Client" style link (`text-blue-600 bg-blue-50 text-[13px]`).
class GhostAddButton extends StatelessWidget {
  const GhostAddButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.blue50,
      borderRadius: BorderRadius.circular(AppRadius.md - 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md - 2),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.plus, size: 14, color: AppColors.blue600),
              const SizedBox(width: 4),
              Text(
                label,
                style: AppText.sm.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.blue600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Raised "3D" surface used across checkout: a soft ambient shadow, a
/// tight contact shadow and a solid bottom lip, so cards read as physical
/// tiles sitting on the page.
BoxDecoration raisedDecoration({
  Color color = AppColors.white,
  double radius = 20,
  double depth = 1,
  Color lip = const Color(0xFFD9E0EA),
  Color? border,
}) => BoxDecoration(
  color: color,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: border ?? const Color(0xFFE6EBF2)),
  boxShadow: [
    BoxShadow(
      color: const Color(0xFF0F172B).withValues(alpha: 0.10 * depth),
      blurRadius: 32 * depth,
      spreadRadius: -10,
      offset: Offset(0, 16 * depth),
    ),
    BoxShadow(
      color: const Color(0xFF0F172B).withValues(alpha: 0.06),
      blurRadius: 4,
      offset: const Offset(0, 1),
    ),
    BoxShadow(color: lip, offset: Offset(0, 3 * depth)),
  ],
);

/// The big checkout card: raised, 20px radius.
class CheckoutCard extends StatelessWidget {
  const CheckoutCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: raisedDecoration(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Coloured header band with a glossy top sheen and soft decorative
/// rings, used on ledger and payment cards.
class GlossyHeader extends StatelessWidget {
  const GlossyHeader({
    super.key,
    required this.colors,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final List<Color> colors;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    Widget ring(double size, double alpha) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.white.withValues(alpha: alpha),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Stack(
        children: [
          Positioned(right: -40, top: -50, child: ring(150, 0.08)),
          Positioned(right: 40, bottom: -70, child: ring(110, 0.06)),
          // Top sheen.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.center,
                  colors: [
                    AppColors.white.withValues(alpha: 0.16),
                    AppColors.white.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Step heading between the checkout cards ("1 · Visit & client").
class StepHeader extends StatelessWidget {
  const StepHeader({
    super.key,
    required this.step,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final int step;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.primary, AppColors.brandBlue],
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Text(
              '$step',
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.white,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.base.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate900,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: AppText.xs.copyWith(color: AppColors.slate500),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Shows a capped-value warning like the web's toast.
void showWarning(BuildContext context, String? message) {
  if (message == null) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.amber600),
    );
}

/// Bottom sheet of radio options: the mobile form of the web's target
/// selects ("Apply to Both", "Set discount on Both", "Apply to X").
Future<String?> pickOption(
  BuildContext context, {
  required String title,
  required String selected,
  required List<(String value, String label, String? hint, bool enabled)>
  options,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.white,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(title),
          for (final (value, label, hint, enabled) in options)
            InkWell(
              onTap: enabled ? () => Navigator.of(sheet).pop(value) : null,
              child: Opacity(
                opacity: enabled ? 1 : 0.4,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        value == selected
                            ? LucideIcons.circleDot
                            : LucideIcons.circle,
                        size: 20,
                        color: value == selected
                            ? AppColors.blue600
                            : AppColors.slate300,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: AppText.sm.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.slate900,
                              ),
                            ),
                            if (hint != null)
                              Text(
                                hint,
                                style: AppText.xs.copyWith(
                                  color: AppColors.slate500,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
}

/// Grab handle + title row for the checkout bottom sheets.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.gray300,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Text(
            title,
            style: AppText.lg.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.gray900,
            ),
          ),
        ),
      ],
    );
  }
}
