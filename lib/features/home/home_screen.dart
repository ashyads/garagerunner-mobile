import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../calendar/calendar_screen.dart';
import '../calendar/calendar_store.dart';
import '../session/session_store.dart';
import '../shell/nav_config.dart';
import '../shell/navigation.dart';
import 'home_store.dart';
import '../clients/clients_screen.dart' show createClient;
import '../appointments/appointment_detail_screen.dart'
    show checkInFromCalendar, openAppointment;
import '../appointments/new_appointment_screen.dart' show openNewAppointment;
import '../../core/theme/app_tone.dart';
import '../../core/widgets/app_refresh.dart';
import '../settings/attendance_actions.dart';
import '../settings/settings_store.dart';

/// Home: the clinic at a glance. Today's numbers, who is next, quick
/// actions, the rest of today, what needs attention and this month.
///
/// Visual language: clinical and restrained. One colour family (ink,
/// navy, brand blue); colour elsewhere only carries meaning (status,
/// trend). Depth comes from layered soft shadows and hairline borders,
/// hierarchy from typography and tabular figures.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(
      homeStore.select((s) => s.notificationCount),
    );
    final attendance = todayState(
      ref.watch(settingsStore.select((s) => s.today())),
    );

    return ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            leading: const _WorkspaceChip(),
            actions: [
              HeaderIconButton(
                icon: switch (attendance) {
                  TodayState.notIn => LucideIcons.logIn,
                  TodayState.checkedIn => LucideIcons.timer,
                  TodayState.checkedOut => LucideIcons.circleCheck,
                },
                tooltip: switch (attendance) {
                  TodayState.notIn => 'Check in',
                  TodayState.checkedIn => 'Checked in',
                  TodayState.checkedOut => 'Checked out',
                },
                onTap: () => openAttendanceSheet(context, ref),
              ),
              HeaderIconButton(
                icon: LucideIcons.bell,
                tooltip: 'Notifications',
                badgeCount: notifications,
                onTap: () =>
                    openDestination(context, ref, AppDestination.notifications),
              ),
            ],
          ),
          Expanded(
            child: AppRefresh(
              onRefresh: ref.read(calendarStore.notifier).refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                children: const [
                  _TodayHero(),
                  SizedBox(height: 16),
                  _UpNext(),
                  SizedBox(height: 16),
                  _QuickActions(),
                  SizedBox(height: 32),
                  _TodaySchedule(),
                  SizedBox(height: 32),
                  _Attention(),
                  SizedBox(height: 32),
                  _ThisMonth(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Surface extends StatelessWidget {
  const _Surface({
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: surface(radius: 20),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Outline icon in a quiet bordered square.
class _IconWell extends StatelessWidget {
  const _IconWell(this.icon, {this.size = 40});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Tone.wash,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: Tone.hairline),
      ),
      child: Icon(icon, size: size * 0.45, color: Tone.body),
    );
  }
}

String _rupees(int v) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
).format(v);

String _time(DateTime t) => DateFormat('h:mm a').format(t);

/// "in 25 min", "in 1 h 10 min", "now".
String _until(DateTime t) {
  final m = t.difference(DateTime.now()).inMinutes;
  if (m <= 0) return 'Now';
  if (m < 60) return 'In $m min';
  final h = m ~/ 60, r = m % 60;
  return r == 0 ? 'In $h h' : 'In $h h $r min';
}

/// Small uppercase eyebrow title with an optional quiet link.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, {this.action, this.onAction, this.meta});

  final String title;
  final String? action;
  final VoidCallback? onAction;
  final String? meta;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 0, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            title.toUpperCase(),
            style: AppText.xs.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: Tone.muted,
            ),
          ),
          if (meta != null) ...[
            const SizedBox(width: 8),
            Text(
              meta!,
              style: AppText.xs.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Tone.faint,
                fontFeatures: tabular,
              ),
            ),
          ],
          const Spacer(),
          if (action != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      action!,
                      style: AppText.sm.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Tone.accent,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      LucideIcons.arrowRight,
                      size: 14,
                      color: Tone.accent,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────

/// Workspace avatar + name; opens the menu (the web switcher lives at the
/// top of the sidebar).
class _WorkspaceChip extends ConsumerWidget {
  const _WorkspaceChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionStore);
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: openMenu,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InitialsAvatar(
                name: s.workspaceName,
                size: 32,
                radius: AppRadius.lg,
                fontSize: 14,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  s.workspaceName,
                  style: AppText.headerChip,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                LucideIcons.chevronDown,
                size: 16,
                color: AppColors.gray500,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Hero: greeting + today's numbers ─────────────────────

class _TodayHero extends ConsumerWidget {
  const _TodayHero();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(sessionStore.select((s) => s.shortName));
    final t = ref.watch(todaySummary);
    final now = DateTime.now();
    final hello = now.hour < 12
        ? 'Good Morning'
        : now.hour < 17
        ? 'Good Afternoon'
        : 'Good Evening';
    final progress = t.total == 0 ? 0.0 : (t.done / t.total).clamp(0.0, 1.0);
    final white = Colors.white;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Tone.navySoft, Tone.navy, Tone.navyDeep],
          stops: [0, 0.5, 1],
        ),
        border: Border.all(color: const Color(0xFF1E2A66)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x330A1238),
            blurRadius: 32,
            spreadRadius: -10,
            offset: Offset(0, 18),
          ),
          BoxShadow(
            color: Color(0x1A0A1238),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            // A single faint brand-blue light from the top-right corner.
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(1.1, -1.2),
                    radius: 1.2,
                    colors: [
                      Tone.accent.withValues(alpha: 0.28),
                      Tone.accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('EEEE, d MMMM').format(now).toUpperCase(),
                    style: AppText.xs.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                      color: white.withValues(alpha: 0.5),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '$hello, $name',
                    style: AppText.xxl.copyWith(
                      fontSize: 25,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.5,
                      color: white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.left == 0
                        ? 'All caught up for today.'
                        : '${t.left} appointment${t.left == 1 ? '' : 's'} still to go today.',
                    style: AppText.sm.copyWith(
                      color: white.withValues(alpha: 0.65),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      _HeroStat(value: '${t.total}', label: 'Booked'),
                      const _HeroDivider(),
                      _HeroStat(value: '${t.inClinic}', label: 'In clinic'),
                      const _HeroDivider(),
                      _HeroStat(value: '${t.done}', label: 'Done'),
                      const _HeroDivider(),
                      _HeroStat(
                        value: _rupees(t.revenue),
                        label: 'Earned',
                        wide: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  // Day progress: a hairline track with a fine fill.
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: Stack(
                            children: [
                              Container(
                                height: 3,
                                color: white.withValues(alpha: 0.12),
                              ),
                              FractionallySizedBox(
                                widthFactor: progress,
                                child: Container(height: 3, color: white),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${t.done} of ${t.total} complete',
                        style: AppText.xs.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: white.withValues(alpha: 0.6),
                          fontFeatures: tabular,
                        ),
                      ),
                    ],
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

class _HeroDivider extends StatelessWidget {
  const _HeroDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 30,
    margin: const EdgeInsets.symmetric(horizontal: 12),
    color: Colors.white.withValues(alpha: 0.12),
  );
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.value,
    required this.label,
    this.wide = false,
  });

  final String value;
  final String label;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: wide ? 5 : 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppText.xl.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
                color: Colors.white,
                fontFeatures: tabular,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.xs.copyWith(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Up next ───────────────────────────────────────────────

/// Today's open bookings, one full-width card each. With more than one, the
/// cards swipe right-to-left and dots below show which one is in view.
class _UpNext extends ConsumerStatefulWidget {
  const _UpNext();

  @override
  ConsumerState<_UpNext> createState() => _UpNextState();
}

class _UpNextState extends ConsumerState<_UpNext> {
  final _pages = PageController();

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final upcoming = ref.watch(todaySummary).upcoming;
    if (upcoming.isEmpty) {
      return _Surface(
        child: Row(
          children: [
            const _IconWell(LucideIcons.calendarCheck),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'No more appointments today.',
                style: AppText.sm.copyWith(color: Tone.body),
              ),
            ),
            AppButton.negative(
              label: 'Book',
              size: AppButtonSize.small,
              icon: LucideIcons.plus,
              onPressed: () => openCreateSheet(context, ref),
            ),
          ],
        ),
      );
    }
    if (upcoming.length == 1) return _UpNextCard(upcoming.first);

    // Bookings can drop out (checked out, cancelled) while a later page is
    // in view; keep the dot on the last one.
    final page = ref.watch(upNextPage).clamp(0, upcoming.length - 1).toInt();
    return Column(
      children: [
        // Every card has the same layout: an invisible copy of the first
        // one gives the pager its height. The bottom padding leaves room
        // for the card's shadow, which the pager would otherwise clip.
        Stack(
          children: [
            IgnorePointer(
              child: Opacity(opacity: 0, child: _paged(upcoming.first)),
            ),
            Positioned.fill(
              child: PageView.builder(
                controller: _pages,
                itemCount: upcoming.length,
                onPageChanged: ref.read(upNextPage.notifier).set,
                itemBuilder: (_, i) => _paged(upcoming[i]),
              ),
            ),
          ],
        ),
        _PageDots(count: upcoming.length, index: page),
      ],
    );
  }

  static Widget _paged(Booking b) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: _UpNextCard(b),
  );
}

/// Dots under a pager; the current one is a longer pill.
class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == index ? AppColors.action : AppColors.slate300,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

/// One booking in the Up next pager.
class _UpNextCard extends ConsumerWidget {
  const _UpNextCard(this.b);

  final Booking b;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inClinic = b.status.inClinic;
    final staff = ref.watch(
      calendarStore.select((s) => s.staffById(b.staffId)),
    );
    final tone = inClinic ? Tone.positive : Tone.accent;

    return _Surface(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      onTap: () => openAppointment(context, b.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                inClinic ? 'IN CLINIC' : 'UP NEXT',
                style: AppText.xs.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: tone,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  inClinic ? 'Since ${_time(b.start)}' : _until(b.start),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sm.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Tone.ink,
                    fontFeatures: tabular,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF0FB),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  InitialsAvatar.initials(b.petName),
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1,
                    fontWeight: FontWeight.w600,
                    color: Tone.navy,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${b.petName} · ${b.service}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.base.copyWith(
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                        color: Tone.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${b.petBreed} · ${b.clientName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sm.copyWith(
                        fontSize: 13,
                        color: Tone.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Tone.wash,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.clock, size: 14, color: Tone.muted),
                const SizedBox(width: 8),
                Text(
                  '${_time(b.start)} – ${_time(b.end)}',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.body,
                    fontFeatures: tabular,
                  ),
                ),
                if (staff != null) ...[
                  const SizedBox(width: 14),
                  const Icon(
                    LucideIcons.stethoscope,
                    size: 14,
                    color: Tone.muted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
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
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: inClinic
                    ? AppButton.positive(
                        label: 'Checkout',
                        icon: LucideIcons.shoppingCart,
                        expand: true,
                        onPressed: () => openDestination(
                          context,
                          ref,
                          AppDestination.checkout,
                        ),
                      )
                    : AppButton.positive(
                        label: 'Check In',
                        icon: LucideIcons.logIn,
                        expand: true,
                        onPressed: () =>
                            checkInFromCalendar(context, ref, b.id),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton.negative(
                  label: 'View Details',
                  expand: true,
                  onPressed: () => openAppointment(context, b.id),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Quick actions ────────────────────────────────────────

/// One quiet card split into four cells by hairlines.
class _QuickActions extends ConsumerWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = <(IconData, String, VoidCallback)>[
      (LucideIcons.calendarPlus, 'Book', () => openNewAppointment(context)),
      (
        LucideIcons.shoppingCart,
        'Checkout',
        () => openDestination(context, ref, AppDestination.checkout),
      ),
      (LucideIcons.userPlus, 'Add Client', () => createClient(context, ref)),
      (LucideIcons.layoutGrid, 'More', () => openCreateSheet(context, ref)),
    ];

    return DecoratedBox(
      decoration: surface(radius: 20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  const VerticalDivider(
                    width: 1,
                    thickness: 1,
                    indent: 16,
                    endIndent: 16,
                    color: Tone.hairline,
                  ),
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: items[i].$3,
                      splashColor: Tone.wash,
                      highlightColor: Tone.wash,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Column(
                          children: [
                            Icon(items[i].$1, size: 21, color: Tone.navy),
                            const SizedBox(height: 8),
                            Text(
                              items[i].$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.xs.copyWith(
                                fontWeight: FontWeight.w600,
                                color: Tone.body,
                              ),
                            ),
                          ],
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
    );
  }
}

// ── Rest of today ────────────────────────────────────────

class _TodaySchedule extends ConsumerWidget {
  const _TodaySchedule();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(todaySummary);
    // The first one is already shown in Up next.
    final rest = t.upcoming.skip(1).take(4).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          'Later today',
          meta: rest.isEmpty ? null : '${rest.length}',
          action: 'Calendar',
          onAction: () {
            ref.read(calendarStore.notifier).goToday();
            openDestination(context, ref, AppDestination.calendar);
          },
        ),
        _Surface(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: rest.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  child: Text(
                    'Nothing else booked today.',
                    style: AppText.sm.copyWith(color: Tone.muted),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < rest.length; i++) ...[
                      if (i > 0)
                        const Divider(
                          height: 1,
                          indent: 18,
                          endIndent: 18,
                          color: Tone.hairline,
                        ),
                      _ScheduleRow(booking: rest[i]),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    return InkWell(
      onTap: () => openAppointment(context, b.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        child: Row(
          children: [
            SizedBox(
              width: 58,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('h:mm').format(b.start),
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Tone.ink,
                      fontFeatures: tabular,
                    ),
                  ),
                  Text(
                    DateFormat('a').format(b.start),
                    style: AppText.xs.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: Tone.faint,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 2,
              height: 30,
              margin: const EdgeInsets.only(right: 14),
              decoration: BoxDecoration(
                color: b.status.colors.foreground.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(1),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${b.petName} · ${b.service}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Tone.ink,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    b.clientName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusBadge(label: b.status.label, colors: b.status.colors),
          ],
        ),
      ),
    );
  }
}

// ── Needs attention ──────────────────────────────────────

class _Attention extends ConsumerWidget {
  const _Attention();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(homeStore.select((s) => s.attention));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader('Needs attention'),
        _Surface(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    indent: 72,
                    endIndent: 18,
                    color: Tone.hairline,
                  ),
                InkWell(
                  onTap: () =>
                      openDestination(context, ref, items[i].destination),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        _IconWell(items[i].icon, size: 38),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                items[i].title,
                                style: AppText.sm.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: Tone.ink,
                                ),
                              ),
                              Text(
                                items[i].detail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.xs.copyWith(color: Tone.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${items[i].count}',
                          style: AppText.base.copyWith(
                            fontWeight: FontWeight.w600,
                            color: Tone.ink,
                            fontFeatures: tabular,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          LucideIcons.chevronRight,
                          size: 16,
                          color: Tone.faint,
                        ),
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

// ── This month ───────────────────────────────────────────

class _ThisMonth extends ConsumerWidget {
  const _ThisMonth();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = ref.watch(homeStore.select((s) => s.month));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          'This month',
          action: 'Dashboard',
          onAction: () =>
              openDestination(context, ref, AppDestination.workspaceDashboard),
        ),
        // Two per row; each row as tall as its tallest tile, so long
        // values or large system text never overflow.
        for (var i = 0; i < metrics.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _MetricTile(metric: metrics[i])),
                const SizedBox(width: 12),
                Expanded(
                  child: i + 1 < metrics.length
                      ? _MetricTile(metric: metrics[i + 1])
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

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.metric});

  final Metric metric;

  @override
  Widget build(BuildContext context) {
    final up = metric.changePercent >= 0;
    final trend = up ? Tone.positive : Tone.negative;
    return DecoratedBox(
      decoration: surface(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    metric.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w500,
                      color: Tone.muted,
                    ),
                  ),
                ),
                Icon(metric.icon, size: 15, color: Tone.faint),
              ],
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                metric.value,
                style: AppText.xxl.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.6,
                  color: Tone.ink,
                  fontFeatures: tabular,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  up ? LucideIcons.arrowUpRight : LucideIcons.arrowDownRight,
                  size: 13,
                  color: trend,
                ),
                const SizedBox(width: 3),
                Text(
                  '${metric.changePercent.abs()}%',
                  style: AppText.xs.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: trend,
                    fontFeatures: tabular,
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'vs last month',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(
                      fontSize: 11.5,
                      color: Tone.faint,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
