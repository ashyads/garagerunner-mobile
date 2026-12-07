import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/app_tone.dart';

/// One option in an action menu sheet.
class MenuAction {
  const MenuAction(
    this.label,
    this.icon,
    this.onTap, {
    this.danger = false,
    this.enabled = true,
    this.hint,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
  final bool enabled;

  /// Second line under the label.
  final String? hint;
}

/// The one bottom-sheet action menu used everywhere (row menus, "Create
/// New" from the calendar, the client and pet profiles, the drawer):
/// drag handle, title with optional subtitle, round close, then rows with
/// an icon well, label, hint and (for [chevron] menus) a trailing arrow.
Future<void> showActionMenu(
  BuildContext context, {
  String? title,
  String? subtitle,
  required List<MenuAction> actions,
  bool chevron = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.white,
  barrierColor: Tone.navy.withValues(alpha: 0.45),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (sheet) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(sheet).height * 0.85,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Tone.hairline,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ),
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.lg.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xs.copyWith(color: Tone.muted),
                        ),
                    ],
                  ),
                ),
                Material(
                  color: Tone.wash,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.of(sheet).pop(),
                    child: const SizedBox(
                      width: 34,
                      height: 34,
                      child: Icon(LucideIcons.x, size: 16, color: Tone.body),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              12,
              4,
              12,
              12 + MediaQuery.paddingOf(sheet).bottom,
            ),
            itemCount: actions.length,
            separatorBuilder: (_, _) => const SizedBox(height: 2),
            itemBuilder: (_, i) => _ActionRow(
              action: actions[i],
              chevron: chevron,
              onTap: () {
                Navigator.of(sheet).pop();
                actions[i].onTap();
              },
            ),
          ),
        ),
      ],
    ),
  ),
);

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.action,
    required this.chevron,
    required this.onTap,
  });

  final MenuAction action;
  final bool chevron;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = action;
    final fg = a.danger ? Tone.negative : Tone.ink;
    return Opacity(
      opacity: a.enabled ? 1 : 0.4,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: a.enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: a.danger ? Tone.negativeWash : Tone.wash,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: a.danger ? Tone.negativeBorder : Tone.hairline,
                    ),
                  ),
                  child: Icon(
                    a.icon,
                    size: 18,
                    color: a.danger ? Tone.negative : Tone.navy,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                      if (a.hint case final hint?)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            hint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ),
                    ],
                  ),
                ),
                if (chevron && a.enabled)
                  const Icon(
                    LucideIcons.chevronRight,
                    size: 16,
                    color: Tone.faint,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Confirm / Cancel confirmation as a bottom sheet, for negative actions reachable
/// with one tap (Logout). The confirming action sits on the LEFT and the
/// safe "No" on the right, so a stray double tap lands on No.
/// Resolves true only when Confirm is tapped.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String message,
  IconData icon = LucideIcons.triangleAlert,
  String yes = 'Confirm',
  String no = 'Cancel',
}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    backgroundColor: AppColors.white,
    barrierColor: Tone.navy.withValues(alpha: 0.45),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheet) => Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        16 + MediaQuery.paddingOf(sheet).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Tone.hairline,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 22),
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Tone.negativeWash,
              border: Border.all(color: Tone.negativeBorder),
            ),
            child: Icon(icon, size: 24, color: Tone.negative),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppText.lg.copyWith(
              fontWeight: FontWeight.w700,
              color: Tone.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppText.sm.copyWith(color: Tone.muted, height: 1.45),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _SheetButton(
                  label: yes,
                  danger: true,
                  onTap: () => Navigator.of(sheet).pop(true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SheetButton(
                  label: no,
                  onTap: () => Navigator.of(sheet).pop(false),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return ok ?? false;
}

/// 48px sheet button: red solid for the danger action, neutral white
/// outlined for the safe one.
class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: danger ? Tone.negative : AppColors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: danger ? Tone.negative : AppColors.gray200),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: Text(
              label,
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w600,
                color: danger ? AppColors.white : AppColors.gray700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
