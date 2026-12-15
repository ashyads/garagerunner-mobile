import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../data/garage_data.dart';

/// Registration number styled like an Indian number plate (`NumberPlate`
/// on the dashboard): a blue "IND" strip and the spaced-out number. The
/// plate is how people at a garage identify a car, so it gets a distinct,
/// scannable look.
class NumberPlate extends StatelessWidget {
  const NumberPlate(this.plate, {super.key, this.large = false});

  final String plate;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xB31F2340)),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: const Color(0xFF1D3F9C),
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(horizontal: large ? 4 : 3),
              child: Text(
                'IND',
                style: TextStyle(
                  fontSize: large ? 8 : 7,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: large ? 8 : 6,
                vertical: large ? 4 : 3,
              ),
              child: Text(
                formatPlate(plate),
                maxLines: 1,
                style: TextStyle(
                  fontSize: large ? 13 : 11,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  letterSpacing: (large ? 13 : 11) * 0.06,
                  color: const Color(0xFF1F2340),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Per-stage accent colours for cards, tabs and the move sheet
/// (`STAGE_STYLE` in `JobCard.tsx`).
class StageStyle {
  const StageStyle(this.soft, this.text, this.bar);

  /// Tinted fill behind counts.
  final Color soft;
  final Color text;

  /// The stage's dot / solid colour.
  final Color bar;

  static StageStyle of(JobStage s) => switch (s) {
    JobStage.received => const StageStyle(
      Color(0xFFF1F5F9),
      Color(0xFF475569),
      Color(0xFF94A3B8),
    ),
    JobStage.inProgress => StageStyle(
      AppColors.primary.withValues(alpha: 0.1),
      AppColors.primary,
      AppColors.primary,
    ),
    JobStage.estimateReady => const StageStyle(
      Color(0xFFF5F3FF),
      Color(0xFF7C3AED),
      Color(0xFF8B5CF6),
    ),
    JobStage.waitingParts => const StageStyle(
      Color(0xFFFFFBEB),
      Color(0xFFD97706),
      Color(0xFFF59E0B),
    ),
    JobStage.ready => const StageStyle(
      Color(0xFFECFDF5),
      Color(0xFF059669),
      Color(0xFF10B981),
    ),
    JobStage.delivered => const StageStyle(
      Color(0xFFF3F4F6),
      Color(0xFF6B7280),
      Color(0xFF9CA3AF),
    ),
  };
}

/// Small round avatar with the first letter, in one of the dashboard's
/// avatar gradients (`ManagerChip`), or a dashed "Unassigned" ring.
class ManagerChip extends StatelessWidget {
  const ManagerChip({super.key, this.name});

  final String? name;

  static const _gradients = [
    [Color(0xFF8B5CF6), Color(0xFF6366F1)],
    [Color(0xFF0EA5E9), Color(0xFF22D3EE)],
    [Color(0xFF10B981), Color(0xFF2DD4BF)],
    [Color(0xFFF97316), Color(0xFFFBBF24)],
    [Color(0xFFEC4899), Color(0xFFFB7185)],
  ];

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 12, height: 1.3);
    final n = name;
    if (n == null || n.isEmpty) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.gray300),
            ),
            child: const Icon(
              Icons.person_outline,
              size: 12,
              color: AppColors.gray400,
            ),
          ),
          const SizedBox(width: 6),
          Text('Unassigned', style: style.copyWith(color: AppColors.gray400)),
        ],
      );
    }
    final g = _gradients[n.codeUnitAt(0) % _gradients.length];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: g,
            ),
          ),
          child: Text(
            n[0],
            style: const TextStyle(
              fontSize: 10,
              height: 1,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            n,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(
              fontWeight: FontWeight.w500,
              color: AppColors.gray600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Selected / unselected look shared by the form's pickers (the app's
/// [OptionTile] style: accent border and wash when on).
BoxDecoration pickDecoration(bool on, {Color? accent}) => BoxDecoration(
  color: on
      ? (accent == null ? Tone.selectedWash : Tone.negativeWash)
      : Colors.white,
  borderRadius: BorderRadius.circular(12),
  border: Border.all(
    color: on ? (accent ?? Tone.accent) : Tone.hairline,
    width: on ? 1.5 : 1,
  ),
);

/// A row of equal-width choices (Fuel Level, Priority).
class EvenChoices extends StatelessWidget {
  const EvenChoices({
    super.key,
    required this.options,
    required this.selected,
    required this.onTap,
    this.danger,
  });

  final List<(String, IconData?)> options;
  final String selected;
  final ValueChanged<String> onTap;

  /// The option shown in red when on ("Urgent").
  final String? danger;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, (label, icon)) in options.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(child: _choice(label, icon)),
      ],
    ],
  );

  Widget _choice(String label, IconData? icon) {
    final on = label == selected;
    final red = on && label == danger;
    final fg = red ? Tone.negative : (on ? Tone.accent : Tone.body);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 42,
      decoration: pickDecoration(on, accent: red ? Tone.negative : null),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onTap(label),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sm.copyWith(
                    fontSize: 13,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
