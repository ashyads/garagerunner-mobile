import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/common.dart';
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart';
import '../settings/settings_widgets.dart' show Segmented;
import 'calendar_store.dart';

const _draft = 'calendar-settings';

/// Calendar Settings (`CalendarSettings.tsx`): slot duration, whose
/// calendar to show, the default view and how cards are coloured. Every
/// choice is inline, so nothing opens over the sheet.
void openCalendarSettings(BuildContext context, WidgetRef ref) {
  final s = ref.read(calendarStore);
  final draft = ref.read(draftStore(_draft).notifier)
    ..reset({
      'slot': s.prefs.slotDuration,
      // The web starts from the staff currently shown.
      'member': s.staffFilter,
      'view': s.prefs.viewMode,
      'color': s.prefs.colorMode,
    });

  showFormSheet<void>(
    context,
    title: 'Calendar Settings',
    subtitle: 'Slots, staff, view and card colours',
    icon: LucideIcons.settings2,
    canvas: true,
    primary: 'Save Changes',
    onSubmit: () async {
      final d = ref.read(draftStore(_draft));
      if (d['_busy'] == true) return;
      draft.setAll({'_busy': true, '_error': null});
      final err = await ref
          .read(calendarStore.notifier)
          .saveSettings(
            CalendarPrefs(
              slotDuration: d['slot'] as int,
              memberId: d['member'] as int?,
              viewMode: d['view'] as CalendarViewMode,
              colorMode: d['color'] as CalendarColorMode,
            ),
          );
      if (!context.mounted) return;
      if (err != null) {
        draft.setAll({'_busy': false, '_error': err});
        return;
      }
      draft.set('_busy', false);
      Navigator.of(context).pop();
    },
    body: (_) => const _SettingsBody(),
  );
}

class _SettingsBody extends ConsumerWidget {
  const _SettingsBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(draftStore(_draft));
    final draft = ref.read(draftStore(_draft).notifier);
    final staff = ref.watch(calendarStore.select((s) => s.staff));
    final slot = d['slot'] as int? ?? 15;
    final member = d['member'] as int?;
    final view = d['view'] as CalendarViewMode? ?? CalendarViewMode.week;
    final color = d['color'] as CalendarColorMode? ?? CalendarColorMode.booking;
    const slots = CalendarPrefs.slotDurations;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormError(d['_error'] as String?),
        if (d['_busy'] == true)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        FormCard(
          title: 'Calendar Slot Duration',
          icon: LucideIcons.clock3,
          children: [
            Segmented(
              options: [for (final m in slots) '$m Min'],
              index: slots.indexOf(slot).clamp(0, slots.length - 1),
              onChanged: (i) => draft.set('slot', slots[i]),
            ),
            const SizedBox(height: 8),
            Text(
              'Each row of the day timeline is one slot; tapping an empty '
              'slot books at its start.',
              style: AppText.xs.copyWith(color: Tone.muted),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FormCard(
          title: 'Show Calendar For',
          icon: LucideIcons.users,
          children: [
            OptionTile(
              label: 'All Staff',
              leading: const InitialsAvatar(
                name: 'All Staff',
                size: 28,
                radius: 8,
                fontSize: 10,
              ),
              selected: member == null,
              onTap: () => draft.set('member', null),
            ),
            for (final m in staff) ...[
              const SizedBox(height: 8),
              OptionTile(
                label: m.name,
                leading: InitialsAvatar(
                  name: m.name,
                  size: 28,
                  radius: 8,
                  fontSize: 10,
                ),
                selected: member == m.id,
                onTap: () => draft.set('member', m.id),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        FormCard(
          title: 'Calendar View',
          icon: LucideIcons.layoutTemplate,
          children: [
            Row(
              children: [
                for (final (i, v) in CalendarViewMode.values.indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _ViewTile(
                      mode: v,
                      selected: v == view,
                      onTap: () => draft.set('view', v),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'On a phone, Day and Week both open the day timeline; Week '
              'applies on the web.',
              style: AppText.xs.copyWith(color: Tone.muted),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FormCard(
          title: 'Card Color',
          icon: LucideIcons.palette,
          children: [
            for (final (i, c) in CalendarColorMode.values.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              OptionTile(
                label: c.label,
                icon: switch (c) {
                  CalendarColorMode.booking => LucideIcons.calendarCheck,
                  CalendarColorMode.service => LucideIcons.stethoscope,
                  CalendarColorMode.category => LucideIcons.layers,
                },
                subtitle: switch (c) {
                  CalendarColorMode.booking => 'The colour set on each booking',
                  CalendarColorMode.service => 'Each service keeps its colour',
                  CalendarColorMode.category =>
                    'Services share their category colour',
                },
                selected: c == color,
                onTap: () => draft.set('color', c),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Day / Week / List tile: icon over label, like the web's view buttons.
class _ViewTile extends StatelessWidget {
  const _ViewTile({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final CalendarViewMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Tone.accent : Tone.muted;
    return AnimatedContainer(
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
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              children: [
                Icon(
                  switch (mode) {
                    CalendarViewMode.day => LucideIcons.calendarDays,
                    CalendarViewMode.week => LucideIcons.calendarRange,
                    CalendarViewMode.list => LucideIcons.list,
                  },
                  size: 22,
                  color: fg,
                ),
                const SizedBox(height: 6),
                Text(
                  mode.api,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: selected ? Tone.ink : Tone.body,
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
