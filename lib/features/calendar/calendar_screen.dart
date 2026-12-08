import 'dart:math' as math;
import '../checkout/checkout_entry.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_menu.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../shell/nav_config.dart';
import '../shell/navigation.dart';
import 'calendar_settings_sheet.dart';
import 'calendar_store.dart';
import '../clients/clients_screen.dart' show createClient;
import '../clients/clients_widgets.dart' show ClientAvatar, PetChip;
import '../appointments/appointment_detail_screen.dart' show openAppointment;
import '../appointments/new_appointment_screen.dart' show openNewAppointment;

/// Calendar: the web dashboard calendar (`CalendarSimple.tsx`, mobile part)
/// rebuilt for a phone: month picker, swipeable week strip, staff chips,
/// a day timeline or agenda list, and a Create New button.
class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(calendarStore.select((s) => s.view));

    return ColoredBox(
      color: AppColors.white,
      child: Stack(
        children: [
          Column(
            children: [
              const _CalendarHeader(),
              const _WeekStrip(),
              const _StaffChips(),
              const _DaySummary(),
              const _LoadBar(),
              Expanded(
                child: AppRefresh(
                  onRefresh: ref.read(calendarStore.notifier).refresh,
                  child: view == CalendarView.timeline
                      ? const _Timeline()
                      : const _Agenda(),
                ),
              ),
            ],
          ),
          Positioned(
            right: 16,
            bottom: 16,
            child: CreateFab(onTap: () => openCreateSheet(context, ref)),
          ),
        ],
      ),
    );
  }
}

void _notReady(BuildContext context, String what) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$what is not connected yet')));
}

String _time(DateTime t) => DateFormat('h:mm a').format(t);

String _rupees(int v) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
).format(v);

// ── Header ────────────────────────────────────────────────

class _CalendarHeader extends ConsumerWidget {
  const _CalendarHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(calendarStore);
    final store = ref.read(calendarStore.notifier);

    return PageHeader(
      leading: Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: s.selectedDate,
              firstDate: DateTime(2020),
              lastDate: DateTime(2035),
            );
            if (picked != null) store.selectDate(picked);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    DateFormat('MMMM yyyy').format(s.selectedDate),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.lg.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.gray900,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  LucideIcons.chevronDown,
                  size: 18,
                  color: AppColors.gray500,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        _ViewToggle(value: s.view, onChanged: store.setView),
        HeaderIconButton(
          icon: LucideIcons.settings2,
          tooltip: 'Calendar Settings',
          onTap: () => openCalendarSettings(context, ref),
        ),
        HeaderIconButton(
          icon: LucideIcons.bell,
          tooltip: 'Notifications',
          badgeCount: s.notificationCount,
          onTap: () =>
              openDestination(context, ref, AppDestination.notifications),
        ),
      ],
    );
  }
}

/// Calendar / list segmented control (`bg-[#F3F4F6] p-1 rounded-lg`).
class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.value, required this.onChanged});

  final CalendarView value;
  final ValueChanged<CalendarView> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(CalendarView v, IconData icon, String tip) {
      final on = v == value;
      return Tooltip(
        message: tip,
        child: GestureDetector(
          onTap: () => onChanged(v),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 32,
            height: 28,
            decoration: BoxDecoration(
              color: on ? AppColors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.xs + 2),
              boxShadow: on
                  ? const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 2,
                        offset: Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              icon,
              size: 16,
              color: on ? AppColors.gray900 : AppColors.gray400,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.gray100,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(CalendarView.timeline, LucideIcons.calendarDays, 'Calendar view'),
          seg(CalendarView.list, LucideIcons.list, 'List view'),
        ],
      ),
    );
  }
}

// ── Week strip ────────────────────────────────────────────

class _WeekStrip extends ConsumerWidget {
  const _WeekStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(calendarStore);
    final store = ref.read(calendarStore.notifier);
    final today = DateTime.now();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() > 200) store.shiftWeek(v < 0 ? 1 : -1);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
        child: Row(
          children: [
            for (final day in s.weekDays)
              Expanded(
                child: _DayCell(
                  day: day,
                  selected: sameDay(day, s.selectedDate),
                  today: sameDay(day, today),
                  count: s.countOn(day),
                  onTap: () => store.selectDate(day),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.selected,
    required this.today,
    required this.count,
    required this.onTap,
  });

  final DateTime day;
  final bool selected;
  final bool today;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final numberColor = selected
        ? AppColors.white
        : today
        ? AppColors.primary
        : AppColors.gray900;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            DateFormat('E').format(day).substring(0, 1),
            style: AppText.xs.copyWith(
              fontWeight: FontWeight.w500,
              color: today ? AppColors.primary : AppColors.gray500,
            ),
          ),
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: today && !selected
                  ? Border.all(color: AppColors.primary, width: 1.2)
                  : null,
            ),
            child: Text(
              '${day.day}',
              style: AppText.base.copyWith(
                fontWeight: FontWeight.w600,
                color: numberColor,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: count == 0
                  ? Colors.transparent
                  : selected
                  ? AppColors.primary
                  : AppColors.gray300,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Staff filter ──────────────────────────────────────────

class _StaffChips extends ConsumerWidget {
  const _StaffChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(calendarStore);
    final store = ref.read(calendarStore.notifier);

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        children: [
          _StaffChip(
            label: 'All Staff',
            count: s.staffCount(null),
            selected: s.staffFilter == null,
            onTap: () => store.filterStaff(null),
          ),
          for (final m in s.staff) ...[
            const SizedBox(width: 8),
            _StaffChip(
              label: m.name,
              avatar: m.name,
              count: s.staffCount(m.id),
              selected: s.staffFilter == m.id,
              onTap: () =>
                  store.filterStaff(s.staffFilter == m.id ? null : m.id),
            ),
          ],
        ],
      ),
    );
  }
}

class _StaffChip extends StatelessWidget {
  const _StaffChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.avatar,
  });

  final String label;
  final String? avatar;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.bgSelected : AppColors.white,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.gray200,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(avatar == null ? 12 : 4, 0, 10, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (avatar != null) ...[
                InitialsAvatar(
                  name: avatar!,
                  size: 26,
                  radius: 13,
                  fontSize: 10,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w500,
                  color: selected ? AppColors.primary : AppColors.gray700,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$count',
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.primary : AppColors.gray400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Day summary ───────────────────────────────────────────

class _DaySummary extends ConsumerWidget {
  const _DaySummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(calendarStore);
    final list = s.dayBookings;
    final open = list.where((b) => b.status.open).length;
    final title = s.isToday
        ? 'Today'
        : DateFormat('EEEE, d MMM').format(s.selectedDate);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: title,
                    style: AppText.base.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.gray900,
                    ),
                  ),
                  TextSpan(
                    text: list.isEmpty
                        ? '  ·  No appointments'
                        : '  ·  ${list.length} appointment'
                              '${list.length == 1 ? '' : 's'}'
                              '${open > 0 ? ', $open to go' : ''}',
                    style: AppText.sm.copyWith(color: AppColors.gray500),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!s.isToday)
            TextButton(
              onPressed: ref.read(calendarStore.notifier).goToday,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                visualDensity: VisualDensity.compact,
                textStyle: AppText.sm.copyWith(fontWeight: FontWeight.w600),
              ),
              child: const Text('Today'),
            )
          else
            const SizedBox(height: 32),
        ],
      ),
    );
  }
}

// ── Timeline (day grid) ───────────────────────────────────

const _startHour = 7;
const _endHour = 22;
const _gutter = 56.0;

/// Pixels per hour for the Calendar Slot Duration: finer slots get more
/// room so each one stays tappable (the web gives every slot 60px).
double _hourHeightFor(int slotMinutes) => switch (slotMinutes) {
  15 => 128.0,
  30 => 96.0,
  _ => 72.0,
};

double _offsetOf(DateTime t, double hourHeight) =>
    ((t.hour - _startHour) * 60 + t.minute) / 60 * hourHeight;

class _Timeline extends ConsumerStatefulWidget {
  const _Timeline();

  @override
  ConsumerState<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends ConsumerState<_Timeline> {
  // Opens scrolled to the current time, like the web grid.
  late final _scroll = ScrollController(
    initialScrollOffset: math.max(
      0,
      _offsetOf(
            DateTime.now(),
            _hourHeightFor(ref.read(calendarStore).prefs.slotDuration),
          ) -
          120,
    ),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(calendarStore);
    final bookings = s.dayBookings;
    final now = DateTime.now();
    const hours = _endHour - _startHour;
    final slot = s.prefs.slotDuration;
    final hourHeight = _hourHeightFor(slot);
    final slotsPerHour = 60 ~/ slot;

    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 200) return;
        ref
            .read(calendarStore.notifier)
            .selectDate(s.selectedDate.add(Duration(days: v < 0 ? 1 : -1)));
      },
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.only(top: 12, bottom: 96),
        child: SizedBox(
          height: hours * hourHeight,
          child: LayoutBuilder(
            builder: (context, c) {
              final laneWidth = c.maxWidth - _gutter - 12;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var h = 0; h <= hours; h++) ...[
                    Positioned(
                      top: h * hourHeight - 7,
                      left: 0,
                      width: _gutter - 8,
                      child: Text(
                        DateFormat(
                          'h a',
                        ).format(DateTime(2000, 1, 1, _startHour + h)),
                        textAlign: TextAlign.right,
                        style: AppText.xs.copyWith(
                          fontSize: 11,
                          color: AppColors.gray400,
                        ),
                      ),
                    ),
                    Positioned(
                      top: h * hourHeight,
                      left: _gutter,
                      right: 0,
                      child: Container(height: 1, color: AppColors.gray100),
                    ),
                    // Fainter lines between the slots of this hour.
                    if (h < hours)
                      for (var k = 1; k < slotsPerHour; k++)
                        Positioned(
                          top: h * hourHeight + k * hourHeight / slotsPerHour,
                          left: _gutter,
                          right: 0,
                          child: Container(
                            height: 1,
                            color: AppColors.gray100.withValues(alpha: 0.5),
                          ),
                        ),
                  ],
                  // Tap an empty slot to book it.
                  Positioned(
                    left: _gutter,
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTapUp: (d) {
                        final mins =
                            (d.localPosition.dy / hourHeight * 60 / slot)
                                .floor() *
                            slot;
                        final day = s.selectedDate;
                        openNewAppointment(
                          context,
                          date: DateTime(
                            day.year,
                            day.month,
                            day.day,
                            _startHour,
                          ).add(Duration(minutes: mins)),
                        );
                      },
                    ),
                  ),
                  for (final p in _layout(bookings))
                    Positioned(
                      top: _offsetOf(p.booking.start, hourHeight) + 1,
                      height: math.max(
                        p.booking.durationMin / 60 * hourHeight - 2,
                        28,
                      ),
                      left: _gutter + 4 + p.lane * laneWidth / p.lanes,
                      width: laneWidth / p.lanes - 4,
                      child: _EventCard(
                        booking: p.booking,
                        onTap: () => openAppointment(context, p.booking.id),
                      ),
                    ),
                  if (s.isToday &&
                      now.hour >= _startHour &&
                      now.hour < _endHour)
                    Positioned(
                      top: _offsetOf(now, hourHeight) - 9,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(child: _NowLine(time: now)),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Placed {
  const _Placed(this.booking, this.lane, this.lanes);
  final Booking booking;
  final int lane;
  final int lanes;
}

/// Side-by-side lanes for overlapping bookings (`groupOverlappingEvents`).
List<_Placed> _layout(List<Booking> sorted) {
  final out = <_Placed>[];
  var cluster = <Booking>[];
  var laneEnds = <DateTime>[];
  var lanesOf = <int>[];
  DateTime? clusterEnd;

  void flush() {
    final n = laneEnds.length;
    for (var i = 0; i < cluster.length; i++) {
      out.add(_Placed(cluster[i], lanesOf[i], n));
    }
    cluster = [];
    laneEnds = [];
    lanesOf = [];
    clusterEnd = null;
  }

  for (final b in sorted) {
    if (clusterEnd != null && !b.start.isBefore(clusterEnd!)) flush();
    var lane = laneEnds.indexWhere((e) => !b.start.isBefore(e));
    if (lane == -1) {
      lane = laneEnds.length;
      laneEnds.add(b.end);
    } else {
      laneEnds[lane] = b.end;
    }
    cluster.add(b);
    lanesOf.add(lane);
    if (clusterEnd == null || b.end.isAfter(clusterEnd!)) clusterEnd = b.end;
  }
  if (cluster.isNotEmpty) flush();
  return out;
}

class _NowLine extends StatelessWidget {
  const _NowLine({required this.time});

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 18,
      child: Row(
        children: [
          SizedBox(
            width: _gutter,
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.blue600,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  DateFormat('h:mm').format(time),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.white,
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: Container(height: 1.5, color: AppColors.blue600)),
        ],
      ),
    );
  }
}

/// The card tint: the server's `cardColor` (from the Card Color setting)
/// as a soft wash with a strong edge, else the status colours.
StatusColors cardColors(Booking b) {
  final c = b.cardColor;
  if (c == null) return b.status.colors;
  return StatusColors(
    Color.alphaBlend(c.withValues(alpha: 0.14), AppColors.white),
    Color.lerp(c, const Color(0xFF000000), 0.3)!,
    c.withValues(alpha: 0.4),
  );
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.booking, required this.onTap});

  final Booking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final c = cardColors(b);
    final cancelled = b.status == BookingStatus.cancelled;
    final strike = cancelled ? TextDecoration.lineThrough : null;

    // Raised like every other appointment card, on its status tint.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: raisedShadows,
      ),
      child: Material(
        color: c.background,
        borderRadius: BorderRadius.circular(AppRadius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: c.foreground, width: 3)),
            ),
            padding: const EdgeInsets.fromLTRB(8, 4, 6, 4),
            child: LayoutBuilder(
              builder: (context, box) {
                final tall = box.maxHeight >= 52;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${b.petName} · ${b.service}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.xs.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.gray900,
                        decoration: strike,
                      ),
                    ),
                    if (tall) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${_time(b.start)} – ${_time(b.end)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: c.foreground,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        b.clientName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(
                          fontSize: 11,
                          color: AppColors.gray500,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// ── Agenda (list) ─────────────────────────────────────────

class _Agenda extends ConsumerWidget {
  const _Agenda();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(calendarStore.select((s) => s.dayBookings));
    if (list.isEmpty) return const _EmptyDay();

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 16),
      itemBuilder: (_, i) => _AgendaCard(
        booking: list[i],
        onTap: () => openAppointment(context, list[i].id),
      ),
    );
  }
}

/// One appointment in the list view, in the invoice card's three bands:
/// the visit (service, status, time and length), who it's for (client and
/// pet), and a tinted strip with the price and the staff member.
class _AgendaCard extends ConsumerWidget {
  const _AgendaCard({required this.booking, required this.onTap});

  final Booking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = booking;
    final staff = ref.watch(
      calendarStore.select((s) => s.staffById(b.staffId)),
    );
    final cancelled = b.status == BookingStatus.cancelled;
    final end = b.start.add(Duration(minutes: b.durationMin));
    final time = DateFormat('h:mm a');
    final meta = AppText.xs.copyWith(color: Tone.muted);

    return Opacity(
      opacity: cancelled ? 0.7 : 1,
      child: Container(
        decoration: raisedSurface(),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── The visit ──
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  b.service.isEmpty ? 'Appointment' : b.service,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.base.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: Tone.ink,
                                    decoration: cancelled
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              StatusBadge(
                                label: b.status.label,
                                colors: b.status.colors,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                LucideIcons.clock3,
                                size: 12,
                                color: Tone.faint,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  '${time.format(b.start)} – ${time.format(end)}'
                                  '  ·  ${b.durationMin} min',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: meta.copyWith(fontFeatures: tabular),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // ── Who it's for ──
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: Row(
                        children: [
                          ClientAvatar(
                            name: b.clientName.isEmpty ? '?' : b.clientName,
                            size: 40,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              b.clientName.isEmpty ? 'Walk-in' : b.clientName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.sm.copyWith(
                                fontWeight: FontWeight.w700,
                                color: Tone.ink,
                              ),
                            ),
                          ),
                          if (b.petName.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            PetChip(
                              name: b.petName,
                              breed: b.petBreed,
                              maxWidth: 140,
                            ),
                          ],
                        ],
                      ),
                    ),

                    // ── Price and staff ──
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF8F9FB),
                        border: Border(top: BorderSide(color: Tone.hairline)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'PRICE',
                                  style: AppText.xs.copyWith(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.8,
                                    color: Tone.faint,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _rupees(b.price),
                                  style: AppText.lg.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: Tone.ink,
                                    fontFeatures: tabular,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (staff != null) ...[
                            const SizedBox(width: 12),
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.stethoscope,
                                    size: 13,
                                    color: Tone.muted,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      staff.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.xs.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: Tone.body,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // The Card Color setting's colour, as a left edge.
            if (b.cardColor case final c?)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 4,
                child: IgnorePointer(child: ColoredBox(color: c)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Empty state copied from the web list view.
/// The divider under the summary; a progress line while a week loads and
/// the reason when it failed.
class _LoadBar extends ConsumerWidget {
  const _LoadBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(calendarStore.select((s) => s.loading));
    final error = ref.watch(calendarStore.select((s) => s.error));
    return Column(
      children: [
        SizedBox(
          height: 2,
          child: loading
              ? const LinearProgressIndicator(
                  minHeight: 2,
                  color: AppColors.primary,
                  backgroundColor: AppColors.gray200,
                )
              : const Divider(height: 1, color: AppColors.gray200),
        ),
        if (error != null)
          Material(
            color: AppColors.red50,
            child: InkWell(
              onTap: ref.read(calendarStore.notifier).refresh,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.wifiOff,
                      size: 16,
                      color: AppColors.red600,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        error,
                        style: AppText.sm.copyWith(color: AppColors.red600),
                      ),
                    ),
                    Text(
                      'Retry',
                      style: AppText.sm.copyWith(
                        color: AppColors.red600,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _EmptyDay extends ConsumerWidget {
  const _EmptyDay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(calendarStore.select((s) => s.loading));
    final canView = ref.watch(calendarStore.select((s) => s.canView));
    if (!canView) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 48, 24, 96),
        children: [
          const Icon(LucideIcons.lock, size: 48, color: AppColors.gray300),
          const SizedBox(height: 16),
          Text(
            'No calendar access',
            style: AppText.emptyTitle,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            "Your role can't view appointments. Ask the workspace owner.",
            style: AppText.emptyBody,
            textAlign: TextAlign.center,
          ),
        ],
      );
    }
    if (loading) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 64, 24, 96),
        children: [
          const Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Loading appointments…',
            style: AppText.emptyBody,
            textAlign: TextAlign.center,
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 96),
      children: [
        const Icon(LucideIcons.calendar, size: 48, color: AppColors.gray300),
        const SizedBox(height: 16),
        Text(
          'No bookings found',
          style: AppText.emptyTitle,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'Nothing is booked for this day.',
          style: AppText.emptyBody,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Center(
          child: AppButton.positive(
            label: 'Create New Appointment',
            icon: LucideIcons.plus,
            onPressed: () => openNewAppointment(
              context,
              date: ref.read(calendarStore).selectedDate,
            ),
          ),
        ),
      ],
    );
  }
}

// ── Create New ────────────────────────────────────────────

/// The app's one floating action button (calendar, client profile,
/// Invoices +, Receipts' Receive Payment). With [label] it widens to show
/// the text beside [icon]; colour, radius, height and shadow stay the same.
class CreateFab extends StatelessWidget {
  const CreateFab({
    super.key,
    required this.onTap,
    this.icon = LucideIcons.plus,
    this.label,
    this.tooltip,
  });

  final VoidCallback onTap;
  final IconData icon;
  final String? label;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final content = label == null
        ? SizedBox(
            width: 56,
            height: 56,
            child: Icon(icon, size: 26, color: AppColors.white),
          )
        : Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: AppColors.white),
                const SizedBox(width: 8),
                Text(
                  label!,
                  style: AppText.buttonPositive.copyWith(
                    color: AppColors.white,
                  ),
                ),
              ],
            ),
          );
    final fab = Material(
      // REVERT (action colour): the old shade was AppColors.primary
      // (#3244F9). Swap these lines back to revert.
      // color: AppColors.primary,
      // shadowColor: AppColors.primary.withValues(alpha: 0.4),
      color: AppColors.action,
      elevation: 4,
      shadowColor: AppColors.action.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(AppRadius.xl + 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.xl + 2),
        child: content,
      ),
    );
    return tooltip == null ? fab : Tooltip(message: tooltip, child: fab);
  }
}

/// The web FAB menu (`Create New`). Callers with context (a client or
/// pet profile) pass their own [actions]; the sheet itself is the shared
/// [showActionMenu], so every "Create New" looks the same.
void openCreateSheet(
  BuildContext context,
  WidgetRef ref, {
  String? subtitle,
  List<MenuAction>? actions,
}) {
  // Ready pages get their real action; the rest say "not connected yet".
  MenuAction item(
    IconData icon,
    String title,
    String hint, [
    VoidCallback? onTap,
  ]) => MenuAction(
    title,
    icon,
    onTap ?? () => _notReady(context, title),
    hint: hint,
  );
  showActionMenu(
    context,
    title: 'Create New',
    subtitle: subtitle ?? 'What would you like to add?',
    chevron: true,
    actions:
        actions ??
        [
          item(
            LucideIcons.calendarPlus,
            'New Appointment',
            'Book a visit or service',
            () => openNewAppointment(context),
          ),
          item(
            LucideIcons.userPlus,
            'New Client',
            'Add a pet parent and their pets',
            () => createClient(context, ref),
          ),
          item(
            LucideIcons.messageSquarePlus,
            'New Enquiry',
            'Log a call or walk-in',
          ),
          item(LucideIcons.flaskConical, 'New Lab Test', 'Order a lab request'),
          item(LucideIcons.calendarOff, 'Block Time', 'Mark staff unavailable'),
          item(
            LucideIcons.shoppingBag,
            'New Product Sale',
            'Sell products at the desk',
            () => openCheckout(context),
          ),
        ],
  );
}
