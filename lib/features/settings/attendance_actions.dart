import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/location/location_fix.dart';
import '../../core/permissions/device_permission.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart' show toast;
import '../auth/auth_store.dart';
import 'attendance_api.dart';
import 'attendance_screen.dart';
import 'settings_store.dart';
import 'settings_widgets.dart';

/// Draft key shared by every check-in control, so a check-in started in
/// one place shows "Getting location…" everywhere.
const attendanceDraftKey = 'attendance-view';

/// Today's attendance state for the check-in controls.
enum TodayState { notIn, checkedIn, checkedOut }

TodayState todayState(AttendanceDay? d) => d?.checkIn == null
    ? TodayState.notIn
    : d?.checkOut == null
    ? TodayState.checkedIn
    : TodayState.checkedOut;

/// True while a check-in / check-out is waiting for a location fix.
final attendanceBusy = Provider<bool>(
  (ref) => ref.watch(
    draftStore(attendanceDraftKey).select((d) => d['locating'] == true),
  ),
);

/// "Check in again" (undo a check-out) only works offline for now: the
/// attendance API has no way to reopen a day.
final canResumeDay = Provider<bool>(
  (ref) => ref.watch(attendanceApiProvider) == null,
);

/// True once the app may already use the location, so check-in won't ask.
/// Read again after each check-in / check-out and whenever the app comes
/// back to the front (location may have been changed in Settings).
final locationAllowed = FutureProvider.autoDispose<bool>((ref) {
  final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return DevicePermission.isAllowed(DeviceAccess.location);
});

/// Ticks every second while something shows the running timer.
final secondTicker = StreamProvider.autoDispose<DateTime>(
  (_) => Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now()),
);

/// Checks in, or out if already in: location first (asked once app-wide),
/// then the record and a toast. Shared by Home, the side menu and the
/// Attendance screen.
Future<void> markAttendance(BuildContext context, WidgetRef ref) async {
  final store = ref.read(settingsStore.notifier);
  final state = todayState(ref.read(settingsStore).today());
  if (state == TodayState.checkedOut || ref.read(attendanceBusy)) return;
  final checkingIn = state == TodayState.notIn;
  final draft = ref.read(draftStore(attendanceDraftKey).notifier);
  draft.set('locating', true);
  try {
    final fix = await ref.read(locationFixProvider)(context);
    if (fix == null) return;
    final api = ref.read(attendanceApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    if (api != null && ws != null) {
      try {
        if (checkingIn) {
          await api.checkIn(ws);
        } else {
          final id =
              ref.read(settingsStore).today()?.recordId ??
              (await api.today(ws))?.id;
          if (id == null) throw const ApiException('No check-in found today.');
          await api.checkOut(ws, id);
        }
        store.syncToday(await api.today(ws), at: fix);
      } on ApiException catch (e) {
        if (context.mounted) toast(context, e.message);
        return;
      }
    } else {
      checkingIn ? store.checkIn(fix) : store.checkOut(fix);
    }
  } finally {
    draft.set('locating', false);
    ref.invalidate(locationAllowed);
  }
}

/// "01:12:05" since [from].
String elapsedSince(DateTime from, DateTime now) {
  final d = now.difference(from);
  final s = d.isNegative ? Duration.zero : d;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(s.inHours)}:${two(s.inMinutes % 60)}:${two(s.inSeconds % 60)}';
}

/// "8h 12m" between check-in and check-out.
String workedFor(DateTime from, DateTime to) {
  final d = to.difference(from);
  final m = d.isNegative ? 0 : d.inMinutes;
  return m < 60 ? '${m}m' : '${m ~/ 60}h ${m % 60}m';
}

/// Live HH:MM:SS since [from].
class ElapsedClock extends ConsumerWidget {
  const ElapsedClock({super.key, required this.from, required this.style});

  final DateTime from;
  final TextStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(secondTicker).value ?? DateTime.now();
    return Text(
      elapsedSince(from, now),
      style: style.copyWith(fontFeatures: tabular),
    );
  }
}

/// The web header's attendance popover, as a bottom sheet:
/// Check-In → "Since …" with a running timer and Check-Out →
/// "Already Checked Out".
Future<void> openAttendanceSheet(BuildContext context, [WidgetRef? ref]) {
  // Fresh status from the server each time, like the web popover.
  ref?.read(settingsStore.notifier).loadToday();
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    backgroundColor: Colors.white,
    barrierColor: Tone.navy.withValues(alpha: 0.45),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheet) => const _AttendanceSheet(),
  );
}

class _AttendanceSheet extends ConsumerWidget {
  const _AttendanceSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(settingsStore.select((s) => s.today()));
    final busy = ref.watch(attendanceBusy);
    final canResume = ref.watch(canResumeDay);
    final state = todayState(day);

    final (icon, tint) = switch (state) {
      TodayState.notIn => (LucideIcons.logIn, AppColors.emerald500),
      TodayState.checkedIn => (LucideIcons.timer, Tone.navy),
      TodayState.checkedOut => (LucideIcons.circleCheck, Tone.positive),
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        16 + MediaQuery.paddingOf(context).bottom,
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
              color: tint.withValues(alpha: 0.08),
              border: Border.all(color: tint.withValues(alpha: 0.2)),
            ),
            child: Icon(icon, size: 24, color: tint),
          ),
          const SizedBox(height: 14),
          ...switch (state) {
            TodayState.notIn => [
              Text(
                "You haven't checked in today",
                style: AppText.lg.copyWith(
                  color: Tone.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Your location is recorded when you check in and out',
                textAlign: TextAlign.center,
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
            ],
            TodayState.checkedIn => [
              Text(
                'Since ${fmtTime(day!.checkIn!)}',
                style: AppText.sm.copyWith(
                  color: Tone.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              ElapsedClock(
                from: day.checkIn!,
                style: AppText.xxl.copyWith(
                  color: Tone.ink,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
            TodayState.checkedOut => [
              Text(
                'Already Checked Out',
                textAlign: TextAlign.center,
                style: AppText.lg.copyWith(
                  color: Tone.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'You worked ${workedFor(day!.checkIn!, day.checkOut!)} today',
                textAlign: TextAlign.center,
                style: AppText.sm.copyWith(color: Tone.muted),
              ),
              const SizedBox(height: 16),
              _DaySummary(day: day),
            ],
          },
          const SizedBox(height: 22),
          if (state == TodayState.checkedOut && canResume) ...[
            AppButton.negative(
              label: 'Check In Again',
              icon: LucideIcons.rotateCcw,
              expand: true,
              onPressed: () {
                ref.read(settingsStore.notifier).resumeDay();
              },
            ),
            const SizedBox(height: 8),
            Text(
              'Checked out by mistake? This undoes the check-out.',
              textAlign: TextAlign.center,
              style: AppText.xs.copyWith(color: Tone.faint),
            ),
          ] else if (state != TodayState.checkedOut)
            _ActionButton(
              checkingIn: state == TodayState.notIn,
              busy: busy,
              onTap: () => markAttendance(context, ref),
            ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AttendanceScreen(),
                ),
              );
            },
            child: Text(
              'View my attendance',
              style: AppText.sm.copyWith(
                color: Tone.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Green Check-In / deep-red Check-Out, as on the web.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.checkingIn,
    required this.busy,
    required this.onTap,
  });

  final bool checkingIn;
  final bool busy;
  final VoidCallback onTap;

  static const _checkInGreen = Color(0xFF007A33);
  static const _checkOutRed = Color(0xFF7F0C1B);

  @override
  Widget build(BuildContext context) {
    final color = checkingIn ? _checkInGreen : _checkOutRed;
    return SizedBox(
      width: double.infinity,
      height: AppSize.button,
      child: Material(
        color: busy ? color.withValues(alpha: 0.55) : color,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: busy ? null : onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                busy
                    ? LucideIcons.locateFixed
                    : checkingIn
                    ? LucideIcons.logIn
                    : LucideIcons.logOut,
                size: 18,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Text(
                busy
                    ? 'Getting location…'
                    : checkingIn
                    ? 'Check-In'
                    : 'Check-Out',
                style: AppText.buttonPositive,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Check-in and check-out side by side, with where each happened.
class _DaySummary extends StatelessWidget {
  const _DaySummary({required this.day});

  final AttendanceDay day;

  @override
  Widget build(BuildContext context) {
    Widget half(String label, DateTime? t, GeoFix? at) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
            if (at != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(LucideIcons.mapPin, size: 11, color: Tone.muted),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      at.coords,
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
              ),
            ],
          ],
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: Tone.wash,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Tone.hairline),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            half('Check-in', day.checkIn, day.checkInAt),
            const VerticalDivider(width: 1, color: Tone.hairline),
            half('Check-out', day.checkOut, day.checkOutAt),
          ],
        ),
      ),
    );
  }
}
