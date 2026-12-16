import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Form input (`components/app/AppInput.tsx`): label above, 40px field on
/// the `bg-light` fill with a gray-300 border and primary focus ring.
///
/// Uncontrolled: give [initialValue] and read changes from [onChanged]
/// (write them into a store).
class AppInput extends StatelessWidget {
  const AppInput({
    super.key,
    required this.label,
    this.initialValue,
    this.onChanged,
    this.hint,
    this.keyboardType,
    this.maxLines = 1,
    this.maxLength,
    this.required = false,
    this.enabled = true,
    this.prefixText,
    this.error,
    this.hideLabel = false,
    this.numeric = false,
    this.controller,
    this.inputFormatters,
    this.obscure = false,
    this.suffix,
  });

  final String label;
  final String? initialValue;
  final ValueChanged<String>? onChanged;
  final String? hint;
  final TextInputType? keyboardType;
  final int maxLines;
  final int? maxLength;
  final bool required;
  final bool enabled;
  final String? prefixText;
  final String? error;
  final bool hideLabel;

  /// Decimal number keyboard and filter.
  final bool numeric;

  /// For a field the screen also writes to (a suggested message that
  /// follows the form). Leave [initialValue] null with it.
  final TextEditingController? controller;

  /// Hides what is typed (passwords).
  final bool obscure;

  /// Shown at the end of the box (e.g. a show-password eye).
  final Widget? suffix;

  /// Extra filters on what is typed (ignored when [numeric]).
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!hideLabel) AppFieldLabel(label, required: required),
        TextFormField(
          controller: controller,
          initialValue: controller == null ? initialValue : null,
          onChanged: onChanged,
          enabled: enabled,
          obscureText: obscure,
          maxLines: obscure ? 1 : maxLines,
          minLines: maxLines > 1 && !obscure ? 3 : 1,
          maxLength: maxLength,
          keyboardType: numeric
              ? const TextInputType.numberWithOptions(decimal: true)
              : keyboardType,
          inputFormatters: numeric
              ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
              : inputFormatters,
          style: AppText.sm.copyWith(color: AppColors.textDark),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppText.sm.copyWith(color: AppColors.gray500),
            prefixText: prefixText,
            suffixIcon: suffix,
            errorText: error,
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 11,
            ),
          ),
        ),
      ],
    );
  }
}

/// Field label (`text-sm font-medium text-gray-700`, red asterisk).
class AppFieldLabel extends StatelessWidget {
  const AppFieldLabel(this.text, {super.key, this.required = false});

  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(
        TextSpan(
          text: text,
          children: [
            if (required)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: AppColors.red500),
              ),
          ],
        ),
        style: AppText.sm.copyWith(
          fontWeight: FontWeight.w500,
          color: AppColors.gray700,
        ),
      ),
    );
  }
}
