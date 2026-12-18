import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/pinned_bar.dart';
import 'clients_store.dart';
import '../../core/theme/app_tone.dart';
import '../../core/names.dart';

export '../../core/theme/app_tone.dart';
export '../../core/widgets/action_menu.dart';

final _money = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);
String rupees(double v) => _money.format(v);

String dayLabel(DateTime? d) =>
    d == null ? '-' : DateFormat('d MMM yyyy').format(d);
String timeLabel(DateTime? d) =>
    d == null ? '' : DateFormat('h:mm a').format(d);
String dayTimeLabel(DateTime? d) =>
    d == null ? '-' : DateFormat('d MMM yyyy, h:mm a').format(d);

/// "in 3 days", "2 days ago", "Today".
String relativeDay(DateTime? d) {
  if (d == null) return '-';
  final now = DateTime.now();
  final days = DateTime(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days == -1) return 'Yesterday';
  if (days > 0) return days < 31 ? 'in $days days' : dayLabel(d);
  return -days < 31 ? '${-days} days ago' : dayLabel(d);
}

void notConnected(BuildContext context, String what) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text('$what is not connected yet')));

void toast(BuildContext context, String message) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(message)));

/// Client initials in a quiet bordered tile.
class ClientAvatar extends StatelessWidget {
  const ClientAvatar({super.key, required this.name, this.size = 48});

  final String name;
  final double size;

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Tone.wash],
        ),
        border: Border.all(color: Tone.hairline),
      ),
      child: Text(
        initials(name),
        style: TextStyle(
          fontSize: size * 0.34,
          height: 1,
          letterSpacing: 0.3,
          fontWeight: FontWeight.w600,
          color: Tone.navy,
        ),
      ),
    );
  }
}

IconData speciesIcon(String species) => switch (titleName(species)) {
  // GarageRunner: a vehicle in the pet's place.
  'Bike' || 'Scooter' => LucideIcons.bike,
  'Car' ||
  'Suv' ||
  'Sedan' ||
  'Hatchback' ||
  'Muv' ||
  'Pickup' ||
  'Van' => LucideIcons.car,
  'Dog' => LucideIcons.dog,
  'Cat' => LucideIcons.cat,
  'Bird' => LucideIcons.bird,
  'Rabbit' => LucideIcons.rabbit,
  _ => LucideIcons.pawPrint,
};

/// A pet as a soft accent chip: species glyph, name and breed (client and
/// invoice cards). [species] is "Dog", "Cat", ...
class PetChip extends StatelessWidget {
  const PetChip({
    super.key,
    required this.name,
    this.breed = '',
    this.species = '',
    this.deceased = false,
    this.maxWidth = 150,
  });

  final String name;
  final String breed;
  final String species;
  final bool deceased;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
        decoration: BoxDecoration(
          color: deceased ? Tone.wash : Tone.selectedWash,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              speciesIcon(species),
              size: 14,
              color: deceased ? Tone.faint : Tone.accent,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    speciesIcon(species) == LucideIcons.pawPrint
                        ? titleName(name)
                        : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w700,
                      color: deceased ? Tone.muted : Tone.ink,
                    ),
                  ),
                  if (breed.isNotEmpty)
                    Text(
                      titleName(breed),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.xs.copyWith(
                        fontSize: 10.5,
                        color: Tone.muted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Round pet avatar: neutral well with the species glyph (`PetAvatar`).
class PetAvatar extends StatelessWidget {
  PetAvatar({super.key, required Pet pet, this.size = 40, this.ring = false})
    : species = pet.species,
      deceased = pet.deceased;

  /// For a pet known only by its species (list rows).
  const PetAvatar.of({
    super.key,
    required this.species,
    this.deceased = false,
    this.size = 40,
    this.ring = false,
  });

  final String species;
  final bool deceased;
  final double size;

  /// White ring, for overlapping stacks.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Tone.wash,
        border: Border.all(
          color: ring ? Colors.white : Tone.hairline,
          width: ring ? 2 : 1,
        ),
      ),
      child: Icon(
        speciesIcon(species),
        size: size * 0.48,
        color: deceased ? Tone.faint : Tone.body,
      ),
    );
  }
}

/// Overlapping pet avatars (`flex -space-x-2`).
class PetStack extends StatelessWidget {
  const PetStack({super.key, required this.pets, this.size = 34, this.max = 3});

  final List<Pet> pets;
  final double size;
  final int max;

  @override
  Widget build(BuildContext context) {
    final shown = pets.take(max).toList();
    final step = size * 0.68;
    return SizedBox(
      width: shown.isEmpty ? 0 : step * (shown.length - 1) + size,
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: step * i,
              child: PetAvatar(pet: shown[i], size: size, ring: true),
            ),
        ],
      ),
    );
  }
}

/// Small rounded tag.
class Pill extends StatelessWidget {
  const Pill(
    this.text, {
    super.key,
    required this.fg,
    required this.bg,
    this.icon,
  });

  final String text;
  final Color fg;
  final Color bg;
  final IconData? icon;

  factory Pill.group(String name, [Color? c]) => Pill(
    name,
    fg: c ?? const Color(0xFF0072ED),
    bg: (c ?? const Color(0xFF0072ED)).withValues(alpha: 0.12),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(icon == null ? 8 : 6, 3, 8, 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: AppText.xs.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

const highPayingPill = Pill(
  'High Paying',
  fg: Color(0xFFB45309),
  bg: Color(0xFFFEF3C7),
  icon: LucideIcons.star,
);

const appUserPill = Pill(
  'FurrCrew',
  fg: AppColors.primary,
  bg: Color(0xFFE8EAFE),
  icon: LucideIcons.smartphone,
);

const priorityPill = Pill(
  'Priority',
  fg: Color(0xFFBE123C),
  bg: Color(0xFFFFE4E6),
  icon: LucideIcons.flag,
);

const deceasedPill = Pill(
  'Deceased',
  fg: Colors.white,
  bg: AppColors.textSecondary,
);

Pill statusPill(String status) => switch (status) {
  'Paid' => const Pill('Paid', fg: Color(0xFF047857), bg: Color(0xFFD1FAE5)),
  'Due' => const Pill('Due', fg: Color(0xFFB91C1C), bg: Color(0xFFFEE2E2)),
  'Refunded' => const Pill(
    'Refunded',
    fg: Color(0xFF475569),
    bg: Color(0xFFE2E8F0),
  ),
  _ => Pill(status, fg: const Color(0xFFB45309), bg: const Color(0xFFFEF3C7)),
};

/// Raised white section card with an optional title row.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.icon,
    this.action,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final String? title;
  final IconData? icon;
  final Widget? action;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: raisedSurface(radius: 16),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF0FF),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, size: 16, color: AppColors.primary),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    title!,
                    style: AppText.base.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.slate900,
                    ),
                  ),
                ),
                ?action,
              ],
            ),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }
}

/// Label over value (the web's `text-gray-600` / `font-medium` pairs).
class InfoTile extends StatelessWidget {
  const InfoTile({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.icon,
    this.onTap,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: AppText.xs.copyWith(color: AppColors.slate500)),
        const SizedBox(height: 3),
        Row(
          children: [
            Flexible(
              child: Text(
                value,
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w600,
                  color: valueColor ?? AppColors.slate900,
                ),
              ),
            ),
            if (icon != null) ...[
              const SizedBox(width: 4),
              Icon(icon, size: 14, color: AppColors.primary),
            ],
          ],
        ),
      ],
    );
    if (onTap == null) return body;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: body,
    );
  }
}

/// Two-column grid of [InfoTile]s that never overflows.
class InfoGrid extends StatelessWidget {
  const InfoGrid({super.key, required this.tiles, this.gap = 16});

  final List<Widget> tiles;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2) ...[
          if (i > 0) SizedBox(height: gap),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: tiles[i]),
              const SizedBox(width: 12),
              Expanded(
                child: i + 1 < tiles.length
                    ? tiles[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Empty state inside a card.
class EmptyNote extends StatelessWidget {
  const EmptyNote({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.slate100,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 22, color: AppColors.slate400),
          ),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppText.sm.copyWith(color: AppColors.slate500),
          ),
        ],
      ),
    );
  }
}

/// Confirmation dialog (`ConfirmationDialog`): neutral Cancel, red action.
/// A destructive action sits left of Cancel; any other sits right.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirm = 'Delete',
  bool danger = true,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        title,
        style: AppText.lg.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.slate900,
        ),
      ),
      content: Text(
        message,
        style: AppText.sm.copyWith(color: AppColors.slate600),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Builder(
          builder: (_) {
            final cancel = Expanded(
              child: AppButton.negative(
                label: 'Cancel',
                expand: true,
                onPressed: () => Navigator.of(d).pop(false),
              ),
            );
            final act = Expanded(
              child: danger
                  ? _DangerButton(
                      label: confirm,
                      onTap: () => Navigator.of(d).pop(true),
                    )
                  : AppButton.positive(
                      label: confirm,
                      expand: true,
                      onPressed: () => Navigator.of(d).pop(true),
                    ),
            );
            // The action we want taken sits on the right; a destructive
            // one (Delete) sits on the left as a deliberate small hurdle.
            return Row(
              children: danger
                  ? [act, const SizedBox(width: 10), cancel]
                  : [cancel, const SizedBox(width: 10), act],
            );
          },
        ),
      ],
    ),
  );
  return ok ?? false;
}

class _DangerButton extends StatelessWidget {
  const _DangerButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.red500,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox(
          height: AppSize.button,
          child: Center(
            child: Text(
              label,
              style: AppText.buttonPositive.copyWith(color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-height form sheet (the web's `AppDrawer mobileDirection="bottom"`):
/// drag handle, icon + title header, scrolling body, sticky Cancel /
/// primary footer. [canvas] puts the body on the grey canvas so grouped
/// [FormCard]s read as raised panels.
Future<T?> showFormSheet<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext sheet) body,
  String? subtitle,
  IconData? icon,
  bool canvas = false,
  String? primary,
  bool Function()? canSubmit,
  VoidCallback? onSubmit,
  Widget? headerAction,
  bool tall = true,

  /// Pinned under the title, above the scrolling body (a search bar).
  Widget? pinned,

  /// Replaces the Cancel / [primary] bar, for sheets whose buttons change
  /// as they step along (Back / Continue / Confirm).
  Widget Function(BuildContext sheet)? footer,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.white,
  barrierColor: Tone.navy.withValues(alpha: 0.45),
  clipBehavior: Clip.antiAlias,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (sheet) => FractionallySizedBox(
    heightFactor: tall ? 0.92 : null,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
      child: Column(
        mainAxisSize: tall ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Tone.hairline)),
            ),
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Tone.hairline,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                Row(
                  children: [
                    if (icon != null) ...[
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Tone.navySoft, Tone.navy],
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Tone.navy.withValues(alpha: 0.22),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Icon(icon, size: 18, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                    ],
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
                    ?headerAction,
                    const SizedBox(width: 6),
                    Material(
                      color: Tone.wash,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.of(sheet).pop(),
                        child: const SizedBox(
                          width: 34,
                          height: 34,
                          child: Icon(
                            LucideIcons.x,
                            size: 16,
                            color: Tone.body,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (pinned != null) ...[
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: pinned,
                  ),
                ],
              ],
            ),
          ),
          if (tall)
            // The form scrolls behind the pinned Cancel / primary bar.
            Expanded(
              child: PinnedBarLayout(
                background: canvas ? Tone.canvas : Colors.white,
                bar: footer != null
                    ? PinnedActionBar(child: footer(sheet))
                    : primary == null
                    ? null
                    : PinnedActionBar(
                        child: _FormSheetActions(
                          sheet: sheet,
                          primary: primary,
                          canSubmit: canSubmit,
                          onSubmit: onSubmit,
                        ),
                      ),
                body: Builder(
                  builder: (inner) => SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      pinnedBarInset(inner),
                    ),
                    child: body(sheet),
                  ),
                ),
              ),
            )
          else ...[
            Flexible(
              child: ColoredBox(
                color: canvas ? Tone.canvas : Colors.white,
                child: SingleChildScrollView(
                  // With no action bar below, the last row clears the
                  // phone's navigation bar itself.
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    primary == null && footer == null
                        ? MediaQuery.paddingOf(sheet).bottom + 20
                        : 20,
                  ),
                  child: body(sheet),
                ),
              ),
            ),
            if (footer != null)
              PinnedActionBar(child: footer(sheet))
            else if (primary != null)
              PinnedActionBar(
                child: _FormSheetActions(
                  sheet: sheet,
                  primary: primary,
                  canSubmit: canSubmit,
                  onSubmit: onSubmit,
                ),
              ),
          ],
        ],
      ),
    ),
  ),
);

/// Cancel + primary pair in a [showFormSheet] footer.
class _FormSheetActions extends StatelessWidget {
  const _FormSheetActions({
    required this.sheet,
    required this.primary,
    this.canSubmit,
    this.onSubmit,
  });

  final BuildContext sheet;
  final String primary;
  final bool Function()? canSubmit;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: AppButton.negative(
          label: 'Cancel',
          expand: true,
          onPressed: () => Navigator.of(sheet).pop(),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: _SubmitButton(
          label: primary,
          canSubmit: canSubmit,
          onSubmit: onSubmit,
        ),
      ),
    ],
  );
}

/// White grouped panel inside a [showFormSheet] body: uppercase label,
/// optional trailing widget, then the fields.
class FormCard extends StatelessWidget {
  const FormCard({
    super.key,
    required this.title,
    required this.children,
    this.icon,
    this.trailing,
  });

  final String title;
  final IconData? icon;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: surface(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: Tone.muted),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: AppText.xs.copyWith(
                    color: Tone.muted,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// Re-evaluates [canSubmit] on every rebuild of the sheet's store.
class _SubmitButton extends StatelessWidget {
  const _SubmitButton({required this.label, this.canSubmit, this.onSubmit});

  final String label;
  final bool Function()? canSubmit;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    return AppButton.positive(label: label, expand: true, onPressed: onSubmit);
  }
}

/// Selectable chip used in filters and forms.
class ChoiceChipX extends StatelessWidget {
  const ChoiceChipX({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : Tone.body;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: selected ? Tone.navy : Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: selected ? Tone.navy : Tone.hairline),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: Tone.navy.withValues(alpha: 0.18),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected && icon == null) ...[
                  Icon(LucideIcons.check, size: 13, color: fg),
                  const SizedBox(width: 5),
                ],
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
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? Colors.white : Tone.body,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Section heading inside forms and sheets.
class FormSection extends StatelessWidget {
  const FormSection(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: AppText.base.copyWith(
                fontWeight: FontWeight.w600,
                color: Tone.ink,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Checkbox row (`AppCheckbox`).
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: Checkbox(
                value: value,
                onChanged: (v) => onChanged(v ?? false),
                activeColor: AppColors.primary,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w500,
                      color: AppColors.gray900,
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
          ],
        ),
      ),
    );
  }
}

/// Small rounded icon button used in card corners.
class MiniIconButton extends StatelessWidget {
  const MiniIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color = AppColors.slate600,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final b = Material(
      color: AppColors.slate100,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
    return tooltip == null ? b : Tooltip(message: tooltip!, child: b);
  }
}

/// Red error banner at the top of a form sheet.
class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.red50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.circleAlert,
            size: 16,
            color: AppColors.red500,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message!,
              style: AppText.sm.copyWith(color: const Color(0xFFB91C1C)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Selectable row in a form sheet (radio-style): icon or [leading], label,
/// optional [subtitle], and a check circle.
class OptionTile extends StatelessWidget {
  const OptionTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.leading,
    this.subtitle,
  });

  final String label;
  final IconData? icon;
  final Widget? leading;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 160),
    decoration: BoxDecoration(
      color: selected ? Tone.selectedWash : Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: selected ? Tone.accent : Tone.hairline,
        width: selected ? 1.5 : 1,
      ),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              ?leading,
              if (leading == null && icon != null)
                Icon(
                  icon,
                  size: 18,
                  color: selected ? Tone.accent : Tone.muted,
                ),
              if (leading != null || icon != null) const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w600,
                        color: selected ? Tone.ink : Tone.body,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected ? LucideIcons.circleCheck : LucideIcons.circle,
                size: 18,
                color: selected ? Tone.accent : Tone.faint,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Says why a server action failed; nothing is shown when it worked.
void showFailure(BuildContext context, String? error) {
  if (error == null || !context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(error)));
}
