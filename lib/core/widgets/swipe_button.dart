import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';

/// Swipe to confirm: a thumb on a track, dragged to the end to run
/// [onSwiped] (for an action that shouldn't happen on a stray tap, as
/// Create & Start Job Card). While dragging, the track fills behind the
/// thumb and turns from a light wash to the action blue, and the label
/// fades. Let go short of the end and it springs back; reach it and the
/// thumb shows a tick, [onSwiped] runs, then it resets.
///
/// Screen readers get a plain button (Semantics tap runs [onSwiped]).
class SwipeButton extends StatefulWidget {
  const SwipeButton({
    super.key,
    required this.label,
    required this.onSwiped,
    this.icon = LucideIcons.chevronsRight,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onSwiped;
  final IconData icon;

  /// Off: greyed out, and the thumb doesn't move (e.g. nothing to bill yet).
  final bool enabled;

  /// How far (0–1) the thumb must travel to count.
  static const threshold = 0.9;

  @override
  State<SwipeButton> createState() => _SwipeButtonState();
}

class _SwipeButtonState extends State<SwipeButton>
    with SingleTickerProviderStateMixin {
  static const _height = AppSize.button;
  static const _pad = 4.0;
  static const _thumb = _height - _pad * 2;

  /// 0 at rest, 1 at the end.
  late final _t = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  bool _done = false;

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails d, double travel) {
    if (!widget.enabled || _done || travel <= 0) return;
    _t.value = (_t.value + d.delta.dx / travel).clamp(0.0, 1.0);
  }

  Future<void> _release() async {
    if (_done || !widget.enabled) return;
    if (_t.value >= SwipeButton.threshold) {
      setState(() => _done = true);
      HapticFeedback.mediumImpact();
      await _t.animateTo(1, curve: Curves.easeOut);
      widget.onSwiped();
      // Ready again (the form may stay open, e.g. with fields to fix).
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      setState(() => _done = false);
      _t.animateBack(0, curve: Curves.easeOutCubic);
    } else {
      _t.animateBack(0, curve: Curves.easeOutBack);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    hint: 'Swipe right to confirm',
    enabled: widget.enabled,
    onTap: widget.enabled ? widget.onSwiped : null,
    excludeSemantics: true,
    child: AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: widget.enabled ? 1 : 0.45,
      child: LayoutBuilder(
        builder: (context, box) {
          final travel = box.maxWidth - _thumb - _pad * 2;
          return AnimatedBuilder(
            animation: _t,
            builder: (context, _) {
              final t = _t.value;
              // A light wash at rest, the action blue at the end.
              final fill = Color.lerp(
                AppColors.action.withValues(alpha: 0.14),
                AppColors.action,
                Curves.easeIn.transform(t),
              )!;
              final x = _pad + travel * t;
              return SizedBox(
                height: _height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color.lerp(
                      const Color(0xFFF2F5FF),
                      const Color(0xFFE3EBFF),
                      t,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                    border: Border.all(
                      color: Color.lerp(
                        AppColors.action.withValues(alpha: 0.25),
                        AppColors.action,
                        t,
                      )!,
                    ),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // The trail behind the thumb.
                      Positioned(
                        left: _pad,
                        top: _pad,
                        bottom: _pad,
                        width: x - _pad + _thumb,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: fill,
                            borderRadius: BorderRadius.circular(
                              AppRadius.xl - _pad,
                            ),
                          ),
                        ),
                      ),
                      // The label, fading as the trail covers it.
                      Positioned.fill(
                        left: _thumb + _pad * 2,
                        child: Center(
                          child: Opacity(
                            opacity: (1 - t * 1.6).clamp(0.0, 1.0),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    widget.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.buttonNegative.copyWith(
                                      color: AppColors.action,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  LucideIcons.chevronsRight,
                                  size: 16,
                                  color: AppColors.action.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // The thumb.
                      Positioned(
                        left: x,
                        top: _pad,
                        child: GestureDetector(
                          key: const ValueKey('swipe-thumb'),
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragUpdate: (d) => _drag(d, travel),
                          onHorizontalDragEnd: (_) => _release(),
                          onHorizontalDragCancel: _release,
                          child: Container(
                            width: _thumb,
                            height: _thumb,
                            decoration: BoxDecoration(
                              color: _done ? AppColors.white : AppColors.action,
                              borderRadius: BorderRadius.circular(
                                AppRadius.xl - _pad,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.action.withValues(
                                    alpha: 0.35,
                                  ),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Icon(
                              _done ? LucideIcons.check : widget.icon,
                              size: 20,
                              color: _done ? AppColors.action : AppColors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    ),
  );
}
