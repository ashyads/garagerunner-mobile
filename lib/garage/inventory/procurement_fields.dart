import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_input.dart';
import '../../features/clients/clients_widgets.dart';
import 'inventory_data.dart' show fmtIsoDay;

/// Pieces the PO and GRN forms share: a date button, a field's error
/// line, a worked-out figure, a two-way toggle and the totals strip.

String isoDay(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

final _inr = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

/// "₹1,234.50" with paise (the forms' `amt`).
String amt(double n) => '${n < 0 ? '−' : ''}${_inr.format(n.abs())}';

/// A number typed into a field ("" is 0).
double numOf(String s) => double.tryParse(s.trim()) ?? 0;

/// A number as it goes back into a field: "12", "12.5".
String numText(double v) => v == v.roundToDouble()
    ? '${v.round()}'
    : v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

/// A date button under a label; empty shows "Select date".
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onPicked,
    this.first,
    this.last,
    this.required = false,
    this.error,
  });

  final String label;

  /// yyyy-mm-dd, or empty.
  final String value;
  final ValueChanged<String> onPicked;
  final DateTime? first;
  final DateTime? last;
  final bool required;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final cur = DateTime.tryParse(value);
    final lo = first ?? DateTime(today.year - 5);
    final hi = last ?? DateTime(today.year + 10);
    final init = cur == null
        ? (today.isAfter(hi) ? hi : today)
        : cur.isBefore(lo)
        ? lo
        : cur.isAfter(hi)
        ? hi
        : cur;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppFieldLabel(label, required: required),
        OutlinedButton.icon(
          onPressed: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: init,
              firstDate: lo,
              lastDate: hi,
            );
            if (d != null) onPicked(isoDay(d));
          },
          icon: const Icon(LucideIcons.calendarDays, size: 16),
          label: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              value.isEmpty ? 'Select date' : fmtIsoDay(value),
              style: TextStyle(color: value.isEmpty ? AppColors.gray500 : null),
            ),
          ),
          style: OutlinedButton.styleFrom(
            alignment: Alignment.centerLeft,
            foregroundColor: AppColors.slate900,
            minimumSize: const Size.fromHeight(46),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            side: BorderSide(
              color: error != null ? Tone.negative : AppColors.gray300,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        FieldError(error),
      ],
    );
  }
}

/// A field's red error line, or nothing.
class FieldError extends StatelessWidget {
  const FieldError(this.text, {super.key});

  final String? text;

  @override
  Widget build(BuildContext context) => text == null || text!.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 5, left: 4),
          child: Text(
            text!,
            style: AppText.xs.copyWith(color: Tone.negative, height: 1.3),
          ),
        );
}

/// A worked-out figure under a label (Disc ₹, Net, GST ₹, Amount).
class CalcCell extends StatelessWidget {
  const CalcCell({
    super.key,
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: AppText.xs.copyWith(
          fontWeight: FontWeight.w600,
          color: Tone.muted,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppText.sm.copyWith(
          fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
          color: strong ? Tone.accent : Tone.ink,
          fontFeatures: tabular,
        ),
      ),
    ],
  );
}

/// Two small segments (Excl / Incl, ₹ / %).
class SegToggle<T> extends StatelessWidget {
  const SegToggle({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 46,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: Tone.wash,
      border: Border.all(color: AppColors.gray300),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (v, label) in options)
          GestureDetector(
            onTap: () => onChanged(v),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: v == value ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                boxShadow: v == value
                    ? [
                        BoxShadow(
                          color: Tone.navy.withValues(alpha: 0.08),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                label,
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w700,
                  color: v == value ? Tone.accent : Tone.muted,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Label over value, for the bar's totals.
class SumCell extends StatelessWidget {
  const SumCell(this.label, this.value, {super.key, this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: AppText.xs.copyWith(color: Tone.muted)),
      Text(
        value,
        style: (strong ? AppText.base : AppText.sm).copyWith(
          fontWeight: FontWeight.w800,
          color: strong ? Tone.accent : Tone.ink,
          fontFeatures: tabular,
        ),
      ),
    ],
  );
}
