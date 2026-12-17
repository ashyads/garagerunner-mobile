import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_input.dart';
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

/// Fuel level from 0 to 100% (the web's `FuelSlider`): drag the slider, type
/// the % in the box, or tap a mark (Empty, 25%, 50%, 75%, Full). The box and
/// the slider follow each other. [value] is null until set.
class FuelSlider extends StatefulWidget {
  const FuelSlider({super.key, required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  State<FuelSlider> createState() => _FuelSliderState();
}

class _FuelSliderState extends State<FuelSlider> {
  late final _box = TextEditingController(text: widget.value?.toString());
  final _focus = FocusNode();

  static const _marks = [
    (0, 'Empty'),
    (25, '25%'),
    (50, '50%'),
    (75, '75%'),
    (100, 'Full'),
  ];

  @override
  void didUpdateWidget(FuelSlider old) {
    super.didUpdateWidget(old);
    // Keep the box in step when the slider or a mark moves the value.
    final text = widget.value?.toString() ?? '';
    if (!_focus.hasFocus && _box.text != text) _box.text = text;
  }

  @override
  void dispose() {
    _box.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _set(int n, {bool fromBox = false}) {
    final v = n.clamp(0, 100);
    if (!fromBox || _box.text != '$v') {
      _box.value = TextEditingValue(
        text: '$v',
        selection: TextSelection.collapsed(offset: '$v'.length),
      );
    }
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final v = value ?? 0;
    final tone = value == null
        ? AppColors.gray300
        : v <= 15
        ? AppColors.red600
        : v <= 35
        ? const Color(0xFFD97706)
        : AppColors.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Expanded(child: AppFieldLabel('Fuel Level')),
            Container(
              width: 84,
              height: 36,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.bgLight,
                border: Border.all(color: AppColors.gray300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('fuel-percent'),
                      controller: _box,
                      focusNode: _focus,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.right,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: '—',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                      ),
                      onChanged: (t) => t.isEmpty
                          ? widget.onChanged(null)
                          : _set(int.parse(t), fromBox: true),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '%',
                    style: AppText.sm.copyWith(color: AppColors.gray500),
                  ),
                ],
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 10,
            activeTrackColor: tone,
            inactiveTrackColor: AppColors.bgLight,
            thumbColor: Colors.white,
            overlayColor: AppColors.primary.withValues(alpha: 0.12),
            thumbShape: _RingThumb(tone),
            trackShape: const RoundedRectSliderTrackShape(),
            showValueIndicator: ShowValueIndicator.never,
          ),
          child: Slider(
            min: 0,
            max: 100,
            divisions: 100,
            value: v.toDouble(),
            semanticFormatterCallback: (d) => '${d.round()}%',
            onChanged: (d) {
              _focus.unfocus();
              _set(d.round());
            },
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (at, label) in _marks)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    _focus.unfocus();
                    _set(at);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      label,
                      style: AppText.xs.copyWith(
                        color: value == at
                            ? AppColors.primary
                            : AppColors.gray500,
                        fontWeight: value == at
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A white thumb with a ring in the bar's colour.
class _RingThumb extends SliderComponentShape {
  const _RingThumb(this.color);
  final Color color;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(24, 24);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    canvas.drawCircle(
      center + const Offset(0, 1),
      12,
      Paint()
        ..color = const Color(0x400B1220)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawCircle(center, 12, Paint()..color = Colors.white);
    canvas.drawCircle(
      center,
      10.5,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }
}
