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
import '../data/garage_data.dart';
import '../data/job_board_store.dart';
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
              onRefresh: mockRefresh,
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

/// The dashboard's `CheckInControl variant="pill"`: where the day stands,
/// and one tap to check in or out (with location).
class _CheckInPill extends ConsumerWidget {
  const _CheckInPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(settingsStore.select((s) => s.today()));
    final busy = ref.watch(attendanceBusy);
    final state = todayState(day);

    final Widget status = switch (state) {
      TodayState.notIn => Text(
        'Not checked in yet',
        style: AppText.sm.copyWith(color: Tone.body),
      ),
      TodayState.checkedIn => Row(
        children: [
          Flexible(
            child: Text(
              'Checked in · ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.sm.copyWith(color: Tone.body),
            ),
          ),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: ElapsedClock(
                from: day!.checkIn!,
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Tone.ink,
                  fontFeatures: tabular,
                ),
              ),
            ),
          ),
        ],
      ),
      TodayState.checkedOut => Text(
        'Checked out at ${fmtTime(day!.checkOut!)}',
        style: AppText.sm.copyWith(color: Tone.body),
      ),
    };

    return DecoratedBox(
      decoration: raisedSurface(radius: 16),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openAttendanceSheet(context, ref),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: state == TodayState.notIn
                        ? Tone.faint
                        : AppColors.emerald500,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: status),
                if (state == TodayState.checkedOut)
                  const Icon(
                    LucideIcons.circleCheck,
                    size: 18,
                    color: AppColors.emerald500,
                  )
                else
                  Material(
                    color:
                        (state == TodayState.notIn
                                ? const Color(0xFF007A33)
                                : const Color(0xFF7F0C1B))
                            .withValues(alpha: busy ? 0.55 : 1),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: busy ? null : () => markAttendance(context, ref),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              busy
                                  ? LucideIcons.locateFixed
                                  : state == TodayState.notIn
                                  ? LucideIcons.logIn
                                  : LucideIcons.logOut,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              busy
                                  ? 'Locating…'
                                  : state == TodayState.notIn
                                  ? 'Check In'
                                  : 'Check Out',
                              style: AppText.xs.copyWith(
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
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

    final tiles = [
      _KeyNumber(
        icon: LucideIcons.car,
        tint: AppColors.primary,
        title: 'In the Workshop',
        value: '$inWorkshop',
        hint: '$ready Ready For Pickup',
        hintTone: _HintTone.positive,
        to: AppDestination.jobCards,
      ),
      if (money) ...[
        const _KeyNumber(
          icon: LucideIcons.indianRupee,
          tint: Color(0xFF059669),
          title: 'Collected Today',
          value: '₹1,24,500',
          growth: 12.5,
          to: AppDestination.reports,
        ),
        const _KeyNumber(
          icon: LucideIcons.receiptIndianRupee,
          tint: Color(0xFFDC2626),
          title: 'Unpaid Invoices',
          value: '₹2,45,000',
          hint: '8 Invoices · 1 Overdue',
          hintTone: _HintTone.negative,
          to: AppDestination.invoices,
        ),
      ],
      const _KeyNumber(
        icon: LucideIcons.bellRing,
        tint: Color(0xFFD97706),
        title: 'Service Reminders',
        value: '23',
        hint: '7 Due This Week',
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
