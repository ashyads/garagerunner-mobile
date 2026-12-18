import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/app_refresh.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/settings/attendance_actions.dart';
import '../../features/settings/settings_store.dart';
import '../../features/settings/settings_widgets.dart' show fmtTime;
import '../../features/shell/nav_config.dart';
import '../../features/shell/navigation.dart';
import '../data/garage_api.dart';
import '../data/garage_data.dart';
import '../data/garage_models.dart' show formatInr;
import '../data/job_board_store.dart';
import '../data/jobs_api.dart';
import 'job_board.dart';

/// Today (`pages/Index.tsx`): greeting, attendance, the four key numbers
/// (each opens the records behind it) and the Job Board.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          const PageHeader(leading: _GarageChip()),
          Expanded(
            child: AppRefresh(
              onRefresh: () => ref.read(garageApiProvider) == null
                  ? mockRefresh()
                  : () async {
                      ref.invalidate(todayNumbersProvider);
                      await ref.read(jobBoardStore.notifier).reload();
                    }(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                children: const [
                  _Greeting(),
                  SizedBox(height: 14),
                  _CheckInPill(),
                  SizedBox(height: 16),
                  _KeyNumbers(),
                  SizedBox(height: 28),
                  MobileJobBoard(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Garage initials tile, name and city in the header.
class _GarageChip extends ConsumerWidget {
  const _GarageChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final garage = ref.watch(garageDataProvider).garage;
    return InkWell(
      onTap: openMenu,
      borderRadius: BorderRadius.circular(10),
      child: Row(
        children: [
          InitialsAvatar(name: garage.name, size: 32, radius: 9, fontSize: 13),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  garage.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.ink,
                  ),
                ),
                Text(
                  garage.city,
                  maxLines: 1,
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Good Morning · Monday, 15 December" over "Workshop Today".
class _Greeting extends StatelessWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final hello = now.hour < 12
        ? 'Good Morning'
        : now.hour < 17
        ? 'Good Afternoon'
        : 'Good Evening';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$hello · ${DateFormat('EEEE, d MMMM').format(now)}',
            style: AppText.xs.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Tone.muted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Workshop Today',
            style: AppText.xxl.copyWith(
              fontWeight: FontWeight.w600,
              letterSpacing: -0.5,
              color: Tone.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// The dashboard's `CheckInControl variant="pill"`: a tinted icon (location
/// pin before check-in, clock while on duty), where the day stands with one
/// line of detail, and the button to check in or out (with location).
/// Tapping the card opens the attendance sheet.
class _CheckInPill extends ConsumerWidget {
  const _CheckInPill();

  // The dashboard's colours (Tailwind v3)
  static const _emerald50 = Color(0xFFECFDF5);
  static const _emerald600 = Color(0xFF059669);
  static const _amber50 = Color(0xFFFFFBEB);
  static const _amber600 = Color(0xFFD97706);
  static const _gray200 = Color(0xFFE5E7EB);
  static const _gray500 = Color(0xFF6B7280);
  static const _gray800 = Color(0xFF1F2937);
  static const _gray900 = Color(0xFF111827);

  /// "45m", "1h 05m", as the dashboard's `fmtDuration`.
  static String _duration(Duration d) {
    final m = d.isNegative ? 0 : d.inMinutes;
    return m < 60
        ? '${m}m'
        : '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(settingsStore.select((s) => s.today()));
    final busy = ref.watch(attendanceBusy);
    final canResume = ref.watch(canResumeDay);
    final state = todayState(day);
    final on = state == TodayState.checkedIn;
    // The on-duty minutes move while checked in
    final now = on
        ? (ref.watch(secondTicker).value ?? DateTime.now())
        : DateTime.now();

    final title = switch (state) {
      TodayState.notIn => "You Haven't Checked In",
      TodayState.checkedIn => "You're On Duty",
      TodayState.checkedOut => 'Checked Out',
    };
    final detail = switch (state) {
      // Only while the app may not use the location yet
      TodayState.notIn =>
        ref.watch(locationAllowed).value == true
            ? null
            : 'Location needed to check in',
      TodayState.checkedIn =>
        'Since ${fmtTime(day!.checkIn!)} · ${_duration(now.difference(day.checkIn!))}',
      TodayState.checkedOut =>
        '${_duration(day!.checkOut!.difference(day.checkIn!))} on duty today',
    };

    final showButton = state != TodayState.checkedOut || canResume;
    final label = busy
        ? (on ? 'Checking Out…' : 'Locating…')
        : switch (state) {
            TodayState.notIn => 'Check In',
            TodayState.checkedIn => 'Check Out',
            TodayState.checkedOut => 'Check In Again',
          };
    final filled = !on; // white with a border while on duty, green otherwise

    return DecoratedBox(
      decoration: raisedSurface(radius: 16),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openAttendanceSheet(context, ref),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: on ? _emerald50 : _amber50,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    on ? LucideIcons.clock : LucideIcons.mapPin,
                    size: 18,
                    color: on ? _emerald600 : _amber600,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sm.copyWith(
                          fontSize: 13.5,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: _gray900,
                        ),
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xs.copyWith(
                            height: 1.25,
                            color: _gray500,
                            fontFeatures: tabular,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (showButton) ...[
                  const SizedBox(width: 12),
                  Opacity(
                    opacity: busy ? 0.7 : 1,
                    child: Material(
                      color: filled ? _emerald600 : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: filled
                            ? BorderSide.none
                            : const BorderSide(color: _gray200),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: busy
                            ? null
                            : state == TodayState.checkedOut
                            ? () => ref.read(settingsStore.notifier).resumeDay()
                            : () => markAttendance(context, ref),
                        child: SizedBox(
                          height: 40,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (busy)
                                  SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: filled ? Colors.white : _gray800,
                                    ),
                                  )
                                else
                                  Icon(
                                    on ? LucideIcons.logOut : LucideIcons.logIn,
                                    size: 16,
                                    color: filled ? Colors.white : _gray800,
                                  ),
                                const SizedBox(width: 8),
                                Text(
                                  label,
                                  style: AppText.sm.copyWith(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: filled ? Colors.white : _gray800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _HintTone { positive, negative, attention }

class _KeyNumber {
  const _KeyNumber({
    required this.icon,
    required this.tint,
    required this.title,
    required this.value,
    required this.to,
    this.hint,
    this.hintTone,
    this.growth,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String value;
  final AppDestination to;
  final String? hint;
  final _HintTone? hintTone;

  /// "+12.5% vs Yesterday".
  final double? growth;
}

/// In the Workshop, Collected Today, Unpaid Invoices, Service Reminders.
/// The money tiles are hidden from mechanics, as on the web.
class _KeyNumbers extends ConsumerWidget {
  const _KeyNumbers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(jobBoardStore);
    final inWorkshop = [
      JobStage.received,
      JobStage.inProgress,
      JobStage.estimateReady,
      JobStage.waitingParts,
      JobStage.ready,
    ].fold<int>(0, (n, s) => n + board[s]!.length);
    final ready = board[JobStage.ready]!.length;
    final money = ref.watch(garageUserProvider).canSeeMoney;
    // From the server; null on sample data, which keeps the sample figures.
    final t = ref.watch(todayNumbersProvider).value;
    final unpaid = t?.unpaidInvoices ?? 0;

    final tiles = [
      _KeyNumber(
        icon: LucideIcons.car,
        tint: AppColors.primary,
        title: 'In the Workshop',
        value: '${t?.inWorkshop ?? inWorkshop}',
        hint: '${t?.ready ?? ready} Ready For Pickup',
        hintTone: _HintTone.positive,
        to: AppDestination.jobCards,
      ),
      if (money) ...[
        _KeyNumber(
          icon: LucideIcons.indianRupee,
          tint: const Color(0xFF059669),
          title: 'Collected Today',
          value: t == null ? '₹1,24,500' : formatInr(t.collected ?? 0),
          growth: t == null ? 12.5 : t.growth,
          hint: t != null && t.growth == null ? 'Nothing Yesterday' : null,
          to: AppDestination.reports,
        ),
        _KeyNumber(
          icon: LucideIcons.receiptIndianRupee,
          tint: const Color(0xFFDC2626),
          title: 'Unpaid Invoices',
          value: t == null ? '₹2,45,000' : formatInr(t.unpaidAmount ?? 0),
          hint: t == null
              ? '8 Invoices · 1 Overdue'
              : '$unpaid Invoice${unpaid == 1 ? '' : 's'}',
          hintTone: _HintTone.negative,
          to: AppDestination.invoices,
        ),
      ],
      _KeyNumber(
        icon: LucideIcons.bellRing,
        tint: const Color(0xFFD97706),
        title: 'Service Reminders',
        value: '${t?.reminders ?? 23}',
        hint: '${t?.remindersThisWeek ?? 7} Due This Week',
        hintTone: _HintTone.attention,
        to: AppDestination.customers,
      ),
    ];

    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _KeyTile(tiles[i])),
                const SizedBox(width: 12),
                Expanded(
                  child: i + 1 < tiles.length
                      ? _KeyTile(tiles[i + 1])
                      : const SizedBox(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _KeyTile extends ConsumerWidget {
  const _KeyTile(this.n);

  final _KeyNumber n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hintColor = switch (n.hintTone) {
      _HintTone.positive => Tone.positive,
      _HintTone.negative => Tone.negative,
      _HintTone.attention => const Color(0xFFB45309),
      null => Tone.muted,
    };
    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openDestination(context, ref, n.to),
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: n.tint.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(n.icon, size: 15, color: n.tint),
                    ),
                    const Spacer(),
                    const Icon(
                      LucideIcons.chevronRight,
                      size: 15,
                      color: Tone.faint,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  n.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w500,
                    color: Tone.muted,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    n.value,
                    style: AppText.xl.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.5,
                      color: Tone.ink,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                if (n.growth case final g?)
                  Row(
                    children: [
                      Icon(
                        g >= 0
                            ? LucideIcons.arrowUpRight
                            : LucideIcons.arrowDownRight,
                        size: 13,
                        color: g >= 0 ? Tone.positive : Tone.negative,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${g.abs()}%',
                        style: AppText.xs.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: g >= 0 ? Tone.positive : Tone.negative,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'vs Yesterday',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xs.copyWith(
                            fontSize: 11.5,
                            color: Tone.faint,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (n.hint case final h?)
                  Text(
                    h,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: hintColor,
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
