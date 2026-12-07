import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/location/location_fix.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_menu.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_refresh.dart';
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart'
    show CheckRow, FormCard, notConnected, showFormSheet, toast;
import 'roles_screen.dart' show SettingsSearch;
import 'settings_store.dart';
import 'settings_widgets.dart';

const _viewKey = 'attendance-view';

/// Day colours from the web calendar.
Color _dayFill(DayStatus s) => switch (s) {
  DayStatus.present => const Color(0xFFE6F9F1),
  DayStatus.partial => const Color(0xFFFFF9E6),
  DayStatus.onLeave => const Color(0xFFFFE6EB),
  DayStatus.absent => const Color(0xFFF1F2F5),
};

Color _dayInk(DayStatus s) => switch (s) {
  DayStatus.present => Tone.positive,
  DayStatus.partial => const Color(0xFFB7791F),
  DayStatus.onLeave => const Color(0xFFD6336C),
  DayStatus.absent => Tone.muted,
};

/// Attendance (`/pr/settings/attendance`): the owner sees the team and their
/// own month; staff see check-in/out, leave requests and their month.
class AttendanceScreen extends ConsumerWidget {
  const AttendanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = ref.watch(settingsStore.select((s) => s.isOwner));
    final view = ref.watch(
      draftStore(_viewKey).select((d) => (d['view'] as int?) ?? 0),
    );
    final team = isOwner && view == 1;
    return SettingsPage(
      title: 'Attendance',
      body: AppRefresh(
        onRefresh: mockRefresh,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (isOwner) ...[
              Segmented(
                options: const ['My Attendance', 'Team'],
                index: view,
                onChanged: (i) =>
                    ref.read(draftStore(_viewKey).notifier).set('view', i),
              ),
              const SizedBox(height: 16),
            ],
            if (team) const _TeamView() else const _MyAttendance(),
          ],
        ),
      ),
    );
  }
}

// ── My attendance ─────────────────────────────────────────────────────────

class _MyAttendance extends ConsumerWidget {
  const _MyAttendance();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsStore);
    final stats = s.monthStats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TodayCard(day: s.today()),
        const SizedBox(height: 12),
        AppButton.negative(
          label: 'Request Leave(s)',
          icon: LucideIcons.calendarPlus,
          expand: true,
          onPressed: () => _openLeaveRequest(context, ref),
        ),
        const SizedBox(height: 20),
        const SectionLabel('This month'),
        Row(
          children: [
            for (final (i, st) in const [
              DayStatus.present,
              DayStatus.absent,
              DayStatus.partial,
              DayStatus.onLeave,
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _StatTile(
                  label: st.label,
                  value: st == DayStatus.onLeave
                      ? _leaveDaysIn(s.leaves, s.month)
                      : stats[st]!,
                  status: st,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        AttendanceCalendar(state: s),
      ],
    );
  }

  /// Days in [month] covered by a non-revoked leave.
  static int _leaveDaysIn(List<LeaveRequest> leaves, DateTime month) {
    final last = DateTime(month.year, month.month + 1, 0).day;
    var n = 0;
    for (var d = 1; d <= last; d++) {
      final day = DateTime(month.year, month.month, d);
      if (leaves.any((l) => l.live && l.covers(day))) {
        n++;
      }
    }
    return n;
  }
}

class _TodayCard extends ConsumerWidget {
  const _TodayCard({required this.day});

  final AttendanceDay? day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(settingsStore.notifier);
    final inAt = day?.checkIn;
    final outAt = day?.checkOut;
    final now = DateTime.now();
    final locating = ref.watch(
      draftStore(_viewKey).select((d) => d['locating'] == true),
    );

    /// Location first (asked once), then the check-in / check-out.
    Future<void> mark({required bool checkingIn}) async {
      final draft = ref.read(draftStore(_viewKey).notifier);
      draft.set('locating', true);
      try {
        final fix = await ref.read(locationFixProvider)(context);
        if (fix == null) return;
        checkingIn ? store.checkIn(fix) : store.checkOut(fix);
        if (context.mounted) {
          toast(
            context,
            '${checkingIn ? 'Checked in' : 'Checked out'} at '
            '${fmtTime(DateTime.now())}',
          );
        }
      } finally {
        draft.set('locating', false);
      }
    }

    Widget slot(String label, DateTime? t, GeoFix? at) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.xs.copyWith(color: Tone.muted)),
          const SizedBox(height: 2),
          Text(
            t == null ? '—' : fmtTime(t),
            style: AppText.base.copyWith(
              color: Tone.ink,
              fontWeight: FontWeight.w700,
              fontFeatures: tabular,
            ),
          ),
          if (at != null) ...[const SizedBox(height: 4), _PlaceLine(at)],
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: surface(radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.sun, size: 16, color: Tone.navy),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Today · ${DateFormat('EEE, d MMM', 'en_IN').format(now)}',
                  style: AppText.sm.copyWith(
                    color: Tone.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (day != null)
                StatusPill(
                  outAt != null ? 'Present' : 'Checked in',
                  color: _dayInk(
                    outAt != null ? DayStatus.present : DayStatus.partial,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              slot('Check-in', inAt, day?.checkInAt),
              const SizedBox(width: 12),
              slot('Check-out', outAt, day?.checkOutAt),
            ],
          ),
          const SizedBox(height: 14),
          if (inAt == null || outAt == null) ...[
            AppButton.positive(
              label: locating
                  ? 'Getting location…'
                  : inAt == null
                  ? 'Check-In (Today)'
                  : 'Check-Out (Today)',
              icon: locating
                  ? LucideIcons.locateFixed
                  : inAt == null
                  ? LucideIcons.logIn
                  : LucideIcons.logOut,
              expand: true,
              onPressed: locating ? null : () => mark(checkingIn: inAt == null),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.mapPin, size: 12, color: Tone.faint),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Your location is recorded when you check in and out',
                    textAlign: TextAlign.center,
                    style: AppText.xs.copyWith(color: Tone.faint, fontSize: 11),
                  ),
                ),
              ],
            ),
          ] else
            Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _dayFill(DayStatus.present),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.circleCheck,
                    size: 16,
                    color: Tone.positive,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Checked Out',
                    style: AppText.sm.copyWith(
                      color: Tone.positive,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "📍 12.97160, 77.59460 · ±12 m".
class _PlaceLine extends StatelessWidget {
  const _PlaceLine(this.at);

  final GeoFix at;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(LucideIcons.mapPin, size: 11, color: Tone.muted),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            '${at.coords} · ${at.precision}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.xs.copyWith(
              color: Tone.muted,
              fontSize: 10.5,
              fontFeatures: tabular,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.status,
  });

  final String label;
  final int value;
  final DayStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: _dayFill(status),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: AppText.xl.copyWith(
              color: _dayInk(status),
              fontWeight: FontWeight.w700,
              fontFeatures: tabular,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.xs.copyWith(color: Tone.body, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// Month grid with the web's attendance colours; tap a day for details.
class AttendanceCalendar extends ConsumerWidget {
  const AttendanceCalendar({
    super.key,
    required this.state,
    this.counts = false,
  });

  final SettingsState state;

  /// Day counts in the legend, as on the staff profile.
  final bool counts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(settingsStore.notifier);
    final m = state.month;
    final first = DateTime(m.year, m.month);
    final daysIn = DateTime(m.year, m.month + 1, 0).day;
    final lead = first.weekday % 7; // Sunday first.
    final today = dateOnly(DateTime.now());

    DayStatus? statusOf(DateTime d) {
      final leaves = state.leavesOn(d).where((l) => l.live);
      if (leaves.isNotEmpty) return DayStatus.onLeave;
      return state.days[d]?.status;
    }

    final tally = <DayStatus, int>{};
    if (counts) {
      for (var d = 1; d <= daysIn; d++) {
        final st = statusOf(DateTime(m.year, m.month, d));
        if (st != null) tally[st] = (tally[st] ?? 0) + 1;
      }
    }

    Widget navBtn(IconData icon, int by) => Material(
      color: Tone.wash,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => store.shiftMonth(by),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 16, color: Tone.body),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: surface(radius: 18),
      child: Column(
        children: [
          Row(
            children: [
              navBtn(LucideIcons.chevronLeft, -1),
              Expanded(
                child: Text(
                  DateFormat('MMMM yyyy', 'en_IN').format(m),
                  textAlign: TextAlign.center,
                  style: AppText.base.copyWith(
                    color: Tone.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              navBtn(LucideIcons.chevronRight, 1),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final w in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                Expanded(
                  child: Text(
                    w,
                    textAlign: TextAlign.center,
                    style: AppText.xs.copyWith(
                      color: Tone.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              for (var i = 0; i < lead; i++) const SizedBox.shrink(),
              for (var d = 1; d <= daysIn; d++)
                _DayCell(
                  day: DateTime(m.year, m.month, d),
                  status: statusOf(DateTime(m.year, m.month, d)),
                  today: DateTime(m.year, m.month, d) == today,
                  onTap: () =>
                      _openDay(context, ref, DateTime(m.year, m.month, d)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final st in const [
                DayStatus.present,
                DayStatus.partial,
                DayStatus.onLeave,
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _dayFill(st),
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(
                          color: _dayInk(st).withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${st == DayStatus.onLeave ? (counts ? 'On Leave' : 'Leave') : st.label}'
                      '${counts ? ' (${tally[st] ?? 0})' : ''}',
                      style: AppText.xs.copyWith(color: Tone.body),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.status,
    required this.today,
    required this.onTap,
  });

  final DateTime day;
  final DayStatus? status;
  final bool today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final st = status;
    final fill = st == null || st == DayStatus.absent ? null : _dayFill(st);
    return Material(
      color: fill ?? Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: today
            ? const BorderSide(color: Tone.navy, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Center(
          child: Text(
            '${day.day}',
            style: AppText.sm.copyWith(
              color: st == null ? Tone.body : _dayInk(st),
              fontWeight: today || fill != null
                  ? FontWeight.w700
                  : FontWeight.w500,
              fontFeatures: tabular,
            ),
          ),
        ),
      ),
    );
  }
}

/// Tapping a day: its leave (with status and Revoke) or its check times.
void _openDay(BuildContext context, WidgetRef ref, DateTime day) {
  final s = ref.read(settingsStore);
  final leaves = s.leavesOn(day);
  final record = s.days[day];
  if (leaves.isEmpty && record == null) {
    toast(context, 'No attendance on ${fmtDay(day)}');
    return;
  }
  showFormSheet<void>(
    context,
    title: fmtDay(day),
    subtitle: DateFormat('EEEE', 'en_IN').format(day),
    icon: LucideIcons.calendarDays,
    canvas: true,
    tall: false,
    body: (sheet) => Consumer(
      builder: (sheet, ref, _) {
        final live = ref.watch(settingsStore).leavesOn(day);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (record != null)
              FormCard(
                title: 'Attendance',
                icon: LucideIcons.clock,
                children: [
                  _Line('Status', record.status.label),
                  _Line(
                    'Check-in',
                    record.checkIn == null ? '—' : fmtTime(record.checkIn!),
                  ),
                  _Line(
                    'Check-out',
                    record.checkOut == null ? '—' : fmtTime(record.checkOut!),
                  ),
                  if (record.checkInAt != null)
                    _Line(
                      'Checked in at',
                      '${record.checkInAt!.coords}\n'
                          '${record.checkInAt!.precision}',
                    ),
                  if (record.checkOutAt != null)
                    _Line(
                      'Checked out at',
                      '${record.checkOutAt!.coords}\n'
                          '${record.checkOutAt!.precision}',
                    ),
                ],
              ),
            for (final l in live) _LeaveCard(leave: l),
          ],
        );
      },
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: AppText.sm.copyWith(color: Tone.muted)),
          ),
          Text(
            value,
            textAlign: TextAlign.right,
            style: AppText.sm.copyWith(
              color: Tone.ink,
              fontWeight: FontWeight.w600,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _LeaveCard extends ConsumerWidget {
  const _LeaveCard({required this.leave});

  final LeaveRequest leave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = leave;
    final (label, color) = switch (l.status) {
      LeaveStatus.pending => ('Pending', const Color(0xFFB7791F)),
      LeaveStatus.approved => ('Approved', Tone.positive),
      LeaveStatus.rejected => ('Rejected', Tone.negative),
      LeaveStatus.revoked => ('Revoked', Tone.muted),
    };
    String when(DateTime d) =>
        l.allDay ? fmtDay(d) : '${fmtDay(d)}, ${fmtTime(d)}';
    return FormCard(
      title: 'Leave request',
      icon: LucideIcons.plane,
      trailing: StatusPill(label, color: color),
      children: [
        _Line('From', when(l.start)),
        _Line('To', when(l.end)),
        _Line('Type', l.allDay ? 'Full day' : 'Partial day'),
        if (l.reason.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            l.reason,
            style: AppText.sm.copyWith(color: Tone.body, height: 1.4),
          ),
        ],
        if (l.live) ...[
          const SizedBox(height: 12),
          AppButton.negative(
            label: 'Revoke',
            icon: LucideIcons.undo2,
            expand: true,
            onPressed: () async {
              final ok = await showConfirmSheet(
                context,
                title: 'Revoke leave?',
                message: 'This leave request will be withdrawn.',
                icon: LucideIcons.undo2,
              );
              if (!ok) return;
              ref.read(settingsStore.notifier).revokeLeave(l.id);
              if (context.mounted) toast(context, 'Leave revoked');
            },
          ),
        ],
      ],
    );
  }
}

// ── Leave request ─────────────────────────────────────────────────────────

/// `LeaveRequestModal`: multiple days, full day, dates, times and reason.
void _openLeaveRequest(BuildContext context, WidgetRef ref) {
  final key = 'leave-${DateTime.now().microsecondsSinceEpoch}';
  final today = dateOnly(DateTime.now());
  showFormSheet<void>(
    context,
    title: 'Request Leave',
    subtitle: 'Sent to your workspace owner for approval',
    icon: LucideIcons.calendarPlus,
    canvas: true,
    primary: 'Submit Request',
    onSubmit: () {
      final d = ref.read(draftStore(key));
      final multiple = (d['multiple'] as bool?) ?? false;
      final allDay = (d['allDay'] as bool?) ?? true;
      final start = (d['start'] as DateTime?) ?? today;
      final end = multiple ? (d['end'] as DateTime?) ?? start : start;
      final from =
          (d['from'] as TimeOfDay?) ?? const TimeOfDay(hour: 9, minute: 0);
      final to =
          (d['to'] as TimeOfDay?) ?? const TimeOfDay(hour: 13, minute: 0);
      if (end.isBefore(start)) {
        toast(context, 'End date must be on or after the start date');
        return;
      }
      DateTime at(DateTime day, TimeOfDay t) =>
          DateTime(day.year, day.month, day.day, t.hour, t.minute);
      if (!allDay && !at(start, to).isAfter(at(start, from))) {
        toast(context, 'End time must be after the start time');
        return;
      }
      ref
          .read(settingsStore.notifier)
          .requestLeave(
            start: allDay ? start : at(start, from),
            end: allDay ? end : at(end, to),
            allDay: allDay,
            reason: (d['reason'] as String?) ?? '',
          );
      Navigator.of(context).pop();
      toast(context, 'Leave request sent');
    },
    body: (sheet) => Consumer(
      builder: (sheet, ref, _) {
        final draft = ref.read(draftStore(key).notifier);
        final d = ref.watch(draftStore(key));
        final multiple = (d['multiple'] as bool?) ?? false;
        final allDay = (d['allDay'] as bool?) ?? true;
        final start = (d['start'] as DateTime?) ?? today;
        final end = (d['end'] as DateTime?) ?? start;
        final from =
            (d['from'] as TimeOfDay?) ?? const TimeOfDay(hour: 9, minute: 0);
        final to =
            (d['to'] as TimeOfDay?) ?? const TimeOfDay(hour: 13, minute: 0);

        Future<void> pickDate(String k, DateTime initial) async {
          final v = await showDatePicker(
            context: sheet,
            initialDate: initial,
            firstDate: today.subtract(const Duration(days: 30)),
            lastDate: today.add(const Duration(days: 365)),
          );
          if (v != null) draft.set(k, v);
        }

        Future<void> pickTime(String k, TimeOfDay initial) async {
          final v = await showTimePicker(context: sheet, initialTime: initial);
          if (v != null) draft.set(k, v);
        }

        Widget labelled(String label, Widget child) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppFieldLabel(label, required: true),
            const SizedBox(height: 6),
            child,
          ],
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormCard(
              title: 'Duration',
              icon: LucideIcons.calendarRange,
              children: [
                CheckRow(
                  label: 'Multiple days',
                  value: multiple,
                  onChanged: (v) => draft.set('multiple', v),
                ),
                CheckRow(
                  label: 'Full day',
                  subtitle: allDay ? null : 'Pick the hours you will be away',
                  value: allDay,
                  onChanged: (v) => draft.set('allDay', v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: labelled(
                        multiple ? 'Start date' : 'Date',
                        PickerField(
                          icon: LucideIcons.calendar,
                          text: fmtDay(start),
                          onTap: () => pickDate('start', start),
                        ),
                      ),
                    ),
                    if (multiple) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: labelled(
                          'End date',
                          PickerField(
                            icon: LucideIcons.calendar,
                            text: fmtDay(end.isBefore(start) ? start : end),
                            onTap: () => pickDate('end', end),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (!allDay) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: labelled(
                          'Start time',
                          PickerField(
                            icon: LucideIcons.clock,
                            text: from.format(sheet),
                            onTap: () => pickTime('from', from),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: labelled(
                          'End time',
                          PickerField(
                            icon: LucideIcons.clock,
                            text: to.format(sheet),
                            onTap: () => pickTime('to', to),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            FormCard(
              title: 'Reason',
              icon: LucideIcons.messageSquareText,
              children: [
                AppInput(
                  label: 'Reason',
                  hideLabel: true,
                  hint: 'Reason for leave (optional)',
                  maxLines: 3,
                  initialValue: (d['reason'] as String?) ?? '',
                  onChanged: (v) => draft.set('reason', v),
                ),
              ],
            ),
            FormCard(
              title: 'Approval Status',
              icon: LucideIcons.shieldCheck,
              children: [
                Row(
                  children: [
                    const StatusPill('Pending', color: Color(0xFFB7791F)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Your owner will approve or decline.',
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

// ── Team ──────────────────────────────────────────────────────────────────

class _TeamView extends ConsumerWidget {
  const _TeamView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsStore);
    final team = s.visibleTeam;
    final present = s.team.where((m) => m.status == DayStatus.present).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSearch(
          hint: 'Search staff',
          initial: s.teamQuery,
          onChanged: ref.read(settingsStore.notifier).setTeamQuery,
        ),
        const SizedBox(height: 14),
        SectionLabel(
          "Today's Status",
          trailing: Text(
            '$present / ${s.team.length} present',
            style: AppText.xs.copyWith(
              color: Tone.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (team.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: surface(radius: 16),
            child: Text(
              'No staff match your search.',
              textAlign: TextAlign.center,
              style: AppText.sm.copyWith(color: Tone.muted),
            ),
          )
        else
          Container(
            decoration: surface(radius: 16),
            child: Column(
              children: [
                for (final (i, m) in team.indexed) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 64, color: Tone.hairline),
                  InkWell(
                    onTap: () => notConnected(context, 'Staff attendance'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Initials(m.name, size: 38),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.sm.copyWith(
                                    color: Tone.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  m.role,
                                  style: AppText.xs.copyWith(color: Tone.muted),
                                ),
                              ],
                            ),
                          ),
                          StatusPill(m.status.label, color: _dayInk(m.status)),
                          const SizedBox(width: 6),
                          rowChevron,
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
