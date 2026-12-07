import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_menu.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../clients/clients_screen.dart' show openClient;
import 'new_appointment_screen.dart' show openEditAppointment;
import '../session/session_store.dart';
import '../shell/nav_config.dart';
import '../shell/navigation.dart';
import 'appointment_detail_store.dart';
import 'appointments_api.dart';

/// Opens the appointment behind calendar event [eventId].
void openAppointment(BuildContext context, int eventId) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AppointmentDetailScreen(eventId: eventId),
      ),
    );

/// The web's `BookingDetailsDrawer` + `BookingDetails` as a phone page:
/// who and when, the services, consent forms, tests, products, notes and
/// the check-in → record visit → checkout actions. All from the API.
class AppointmentDetailScreen extends ConsumerWidget {
  const AppointmentDetailScreen({super.key, required this.eventId});

  final int eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = appointmentDetailStore(eventId);
    final s = ref.watch(provider);
    final d = s.detail;
    final store = ref.read(provider.notifier);

    return Scaffold(
      backgroundColor: AppColors.slate50,
      // The page scrolls behind the pinned action bar.
      extendBody: true,
      bottomNavigationBar: d == null
          ? null
          : _ActionBar(eventId: eventId, d: d),
      appBar: PageHeader(
        title: 'Appointment',
        showBack: true,
        actions: [
          if (d != null && _menu(context, ref, d).isNotEmpty)
            HeaderIconButton(
              icon: LucideIcons.ellipsisVertical,
              tooltip: 'More actions',
              onTap: () => showActionMenu(
                context,
                title: 'Appointment',
                subtitle: d.bookingCode.isEmpty ? null : '#${d.bookingCode}',
                actions: _menu(context, ref, d),
              ),
            ),
        ],
      ),
      body: d == null
          ? _Placeholder(
              loading: s.loading,
              error: s.error,
              onRetry: store.load,
            )
          : Builder(
              // Below the Scaffold, so the inset includes the pinned bar.
              builder: (context) => AppRefresh(
                onRefresh: store.load,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    pinnedBarInset(context, 24),
                  ),
                  children: [
                    if (s.loading || s.busy != null)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: AppColors.action,
                          backgroundColor: AppColors.gray200,
                        ),
                      ),
                    _Header(d),
                    const SizedBox(height: 14),
                    _PeopleCard(d),
                    if (d.customerNote.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _NoteBox('Client Note', d.customerNote),
                    ],
                    if (d.showAddress) ...[
                      const SizedBox(height: 12),
                      _AddressBox(d.address),
                    ],
                    const SizedBox(height: 12),
                    _Services(d),
                    if (d.consents.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _SectionCard(
                        icon: LucideIcons.fileSignature,
                        title: 'Consent Forms',
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final c in d.consents) _ConsentChip(c),
                          ],
                        ),
                      ),
                    ],
                    if (d.tests.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _SectionCard(
                        icon: LucideIcons.flaskConical,
                        title: 'Tests Requested',
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [for (final t in d.tests) _GreyChip(t)],
                        ),
                      ),
                    ],
                    if (d.products.isNotEmpty && !d.cancelled) ...[
                      const SizedBox(height: 12),
                      _SectionCard(
                        icon: LucideIcons.package,
                        title: 'Products',
                        padded: false,
                        child: _Products(d.products),
                      ),
                    ],
                    if (!d.cancelled) ...[
                      const SizedBox(height: 12),
                      _Notes(eventId: eventId, d: d),
                    ],
                  ],
                ),
              ),
            ),
    );
  }

  /// The web's ⋮ menu, driven by `flowStatus` and permissions.
  List<MenuAction> _menu(
    BuildContext context,
    WidgetRef ref,
    AppointmentDetail d,
  ) {
    final session = ref.read(sessionStore);
    final canManage =
        session.can('calendar.appointment.manage.all') ||
        session.can('calendar.appointment.manage.own');
    final store = ref.read(appointmentDetailStore(eventId).notifier);
    Future<void> run(Future<String?> Function() action) async {
      final err = await action();
      // Success shows in the page itself; only failures need a message.
      if (err != null && context.mounted) _snack(context, err);
    }

    Future<void> confirm(
      String title,
      String message,
      String yes,
      Future<String?> Function() action,
    ) async {
      final ok = await showConfirmSheet(
        context,
        title: title,
        message: message,
        yes: yes,
      );
      if (ok) await run(action);
    }

    final f = d.flow;
    return [
      if (f.canReopenVisit && canManage)
        MenuAction(
          'Reopen Visit',
          LucideIcons.heartPulse,
          () => confirm(
            'Reopen this visit?',
            'This will allow you to edit the recorded visit details.',
            'Yes, Reopen Visit',
            store.reopenVisit,
          ),
        ),
      if (f.undoCheckIn)
        MenuAction(
          'Undo Check-In',
          LucideIcons.rotateCcw,
          () => confirm(
            'Undo check-in?',
            'The appointment goes back to booked.',
            'Undo Check-In',
            store.undoCheckIn,
          ),
        ),
      if (f.canDoNoShow && !session.isAdmin)
        MenuAction(
          'No - Show',
          LucideIcons.userX,
          () => confirm(
            'Mark as no-show?',
            'The client did not come for this appointment.',
            'Mark No-Show',
            store.noShow,
          ),
        ),
      if (f.canReschedule)
        MenuAction(
          'Reschedule',
          LucideIcons.calendarClock,
          () => _reschedule(context, ref, d),
        ),
      if (f.canEditBooking && !session.isAdmin)
        MenuAction('Edit Appointment', LucideIcons.squarePen, () async {
          await openEditAppointment(context, ref, d.appointmentId);
          // Show what was saved.
          if (context.mounted) await store.load();
        }),
      if (f.canCancelBooking)
        MenuAction(
          'Cancel Appointment',
          LucideIcons.circleX,
          () => confirm(
            'Cancel this appointment?',
            'The client will no longer be expected.',
            'Cancel Appointment',
            store.cancel,
          ),
          danger: true,
        ),
    ];
  }

  Future<void> _reschedule(
    BuildContext context,
    WidgetRef ref,
    AppointmentDetail d,
  ) async {
    final from = d.start ?? DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: from.isBefore(DateTime.now()) ? DateTime.now() : from,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
      helpText: 'Reschedule to',
    );
    if (day == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(from),
      helpText: 'New start time',
    );
    if (time == null || !context.mounted) return;
    final to = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    final ok = await showConfirmSheet(
      context,
      title: 'Reschedule appointment?',
      message:
          'Move it to ${DateFormat('EEE, d MMM yyyy').format(to)} at '
          '${DateFormat('h:mm a').format(to)}.',
      icon: LucideIcons.calendarClock,
      yes: 'Reschedule',
    );
    if (!ok) return;
    final err = await ref
        .read(appointmentDetailStore(eventId).notifier)
        .reschedule(to);
    if (err != null && context.mounted) _snack(context, err);
  }
}

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

String _money(double v) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: v == v.roundToDouble() ? 0 : 2,
).format(v);

// ── Pieces ────────────────────────────────────────────────

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.action),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.calendarX,
              size: 44,
              color: AppColors.gray300,
            ),
            const SizedBox(height: 12),
            Text(
              error ?? 'Appointment not found.',
              textAlign: TextAlign.center,
              style: AppText.emptyBody,
            ),
            const SizedBox(height: 16),
            AppButton.negative(
              label: 'Retry',
              icon: LucideIcons.refreshCw,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.d);
  final AppointmentDetail d;

  static const _glass = Color(0x1FFFFFFF);
  static const _soft = Color(0xB3FFFFFF);

  @override
  Widget build(BuildContext context) {
    final s = d.start, e = d.end;
    final t = DateFormat('h:mm a');
    final mins = s != null && e != null ? e.difference(s).inMinutes : 0;
    final duration = mins <= 0
        ? ''
        : mins < 60
        ? '$mins min'
        : '${mins ~/ 60}h${mins % 60 == 0 ? '' : ' ${mins % 60}m'}';
    final tags = <(IconData, String, Color?)>[
      (_channelIcon(d.channelLabel), d.channelLabel, null),
      if (d.isFollowUp) (LucideIcons.repeat, 'Follow Up', _amber),
      if (d.status.name == 'rescheduled')
        (LucideIcons.calendarClock, 'Rescheduled', _amber),
      if (d.cancelled) (LucideIcons.circleX, 'Cancelled', _red),
      if (d.noShow) (LucideIcons.userX, 'No-Show', _red),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: Tone.navyGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Tone.navy.withValues(alpha: 0.22),
            blurRadius: 24,
            spreadRadius: -6,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (s != null) ...[
                Container(
                  width: 56,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: _glass,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x26FFFFFF)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        DateFormat('MMM').format(s).toUpperCase(),
                        style: AppText.xs.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          color: _soft,
                        ),
                      ),
                      Text(
                        DateFormat('dd').format(s),
                        style: AppText.xl.copyWith(
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.1,
                          fontFeatures: tabular,
                        ),
                      ),
                      Text(
                        DateFormat('EEE').format(s),
                        style: AppText.xs.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: _soft,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'APPOINTMENT',
                      style: AppText.xs.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: _soft,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      d.bookingCode.isEmpty ? 'Details' : '#${d.bookingCode}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.lg.copyWith(
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (s != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(LucideIcons.clock, size: 13, color: _soft),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              [
                                '${t.format(s)}${e == null ? '' : ' – ${t.format(e)}'}',
                                if (duration.isNotEmpty) duration,
                              ].join('  ·  '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.xs.copyWith(
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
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
              if (!d.cancelled && !d.noShow) ...[
                const SizedBox(width: 8),
                StatusBadge(label: d.status.label, colors: d.status.colors),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (icon, label, color) in tags)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: color ?? _glass,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 12, color: Colors.white),
                      const SizedBox(width: 5),
                      Text(
                        label,
                        style: AppText.xs.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static const _amber = Color(0xFFD88200);
  static const _red = Color(0xFFD90034);

  static IconData _channelIcon(String label) =>
      switch (label.replaceAll(' ', '').toLowerCase()) {
        'call' => LucideIcons.phone,
        'socialmedia' => LucideIcons.smartphone,
        'furrcrew' || 'furrcrewapp' => LucideIcons.pawPrint,
        _ => LucideIcons.footprints,
      };
}

/// White card with an icon-well header, shared by every detail section.
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
    this.padded = true,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;
  final Widget child;
  final bool padded;

  @override
  Widget build(BuildContext context) => Container(
    decoration: surface(radius: 16),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: Row(
            children: [
              _IconWell(icon),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.ink,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        Padding(
          padding: padded
              ? const EdgeInsets.fromLTRB(14, 12, 14, 14)
              : const EdgeInsets.only(top: 10),
          child: child,
        ),
      ],
    ),
  );
}

class _IconWell extends StatelessWidget {
  const _IconWell(this.icon, {this.tint = Tone.selectedWash, this.ink});
  final IconData icon;
  final Color tint;
  final Color? ink;

  @override
  Widget build(BuildContext context) => Container(
    width: 30,
    height: 30,
    decoration: BoxDecoration(
      color: tint,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Icon(icon, size: 15, color: ink ?? Tone.navySoft),
  );
}

/// Assigned staff and the customer, in one card.
class _PeopleCard extends StatelessWidget {
  const _PeopleCard(this.d);
  final AppointmentDetail d;

  @override
  Widget build(BuildContext context) {
    final contact = [
      d.customerPhone,
      d.customerEmail,
    ].where((v) => v.isNotEmpty).join('  ·  ');
    return Container(
      decoration: surface(radius: 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _PersonRow(
            label: 'Assigned to',
            name: d.staffName.isEmpty ? 'Unassigned' : d.staffName,
            icon: LucideIcons.stethoscope,
            tint: const Color(0xFFFFE2E2),
            ink: AppColors.red600,
          ),
          const Divider(height: 1, indent: 70, color: Tone.hairline),
          _PersonRow(
            label: 'Customer',
            name: d.customerName,
            detail: contact,
            due: d.customerDue > 0 ? d.customerDue : null,
            tint: const Color(0xFFDCFCE7),
            ink: const Color(0xFF008236),
            onTap: d.customerId == null
                ? null
                : () => openClient(context, d.customerId!),
          ),
        ],
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.label,
    required this.name,
    required this.tint,
    required this.ink,
    this.icon,
    this.detail = '',
    this.due,
    this.onTap,
  });

  final String label;
  final String name;
  final String detail;
  final double? due;
  final IconData? icon;
  final Color tint;
  final Color ink;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              child: Text(
                InitialsAvatar.initials(name),
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 11, color: Tone.muted),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        label.toUpperCase(),
                        style: AppText.xs.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: Tone.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.base.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                    ),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.xs.copyWith(color: Tone.body),
                    ),
                ],
              ),
            ),
            if (due != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Tone.negativeWash,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Tone.negativeBorder),
                ),
                child: Text(
                  'Due ${_money(due!)}',
                  style: AppText.xs.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Tone.negative,
                    fontFeatures: tabular,
                  ),
                ),
              ),
            ],
            if (onTap != null) ...[
              const SizedBox(width: 4),
              const Icon(LucideIcons.chevronRight, size: 18, color: Tone.faint),
            ],
          ],
        ),
      ),
    ),
  );
}

/// The client's standing note: a soft amber callout.
class _NoteBox extends StatelessWidget {
  const _NoteBox(this.title, this.text);
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFFFFBEB),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFFDE68A)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _IconWell(
          LucideIcons.stickyNote,
          tint: Color(0xFFFEF3C7),
          ink: Color(0xFFB45309),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFB45309),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                text,
                style: AppText.sm.copyWith(color: const Color(0xFF78350F)),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _AddressBox extends StatelessWidget {
  const _AddressBox(this.address);
  final String address;

  @override
  Widget build(BuildContext context) => _SectionCard(
    icon: LucideIcons.mapPin,
    title: 'Visit Address',
    // Opening Maps needs a link-opening package the app doesn't have
    // yet; until then the address can be pasted into Maps.
    trailing: AppButton.negative(
      label: 'Copy',
      icon: LucideIcons.copy,
      size: AppButtonSize.small,
      onPressed: () {
        Clipboard.setData(ClipboardData(text: address));
        _snack(context, 'Address copied');
      },
    ),
    child: Text(address, style: AppText.sm.copyWith(color: Tone.body)),
  );
}

class _Services extends StatelessWidget {
  const _Services(this.d);
  final AppointmentDetail d;

  @override
  Widget build(BuildContext context) {
    final count = d.lines.length;
    return Container(
      decoration: surface(radius: 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: Tone.navyGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    LucideIcons.pawPrint,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.petName.isEmpty ? 'Pet' : d.petName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.base.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                      Text(
                        [
                          d.petSpecies,
                          d.petBreed,
                        ].where((v) => v.isNotEmpty).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Tone.selectedWash,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$count service${count == 1 ? '' : 's'}',
                    style: AppText.xs.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Tone.navySoft,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final l in d.lines)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Tone.hairline)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 62,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Tone.wash,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      l.start == null
                          ? '—'
                          : DateFormat('h:mm a').format(l.start!),
                      maxLines: 1,
                      style: AppText.xs.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Tone.body,
                        fontFeatures: tabular,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.quantity > 1
                              ? '${l.serviceName}  ×${l.quantity}'
                              : l.serviceName,
                          style: AppText.sm.copyWith(
                            fontWeight: FontWeight.w600,
                            color: Tone.ink,
                          ),
                        ),
                        if (l.staffName.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                const Icon(
                                  LucideIcons.user,
                                  size: 11,
                                  color: Tone.muted,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    l.staffName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.xs.copyWith(
                                      color: Tone.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _money(l.amount),
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Tone.ink,
                      fontFeatures: tabular,
                    ),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            color: Tone.selectedWash,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Total',
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.navySoft,
                    ),
                  ),
                ),
                Text(
                  _money(d.total),
                  style: AppText.lg.copyWith(
                    fontWeight: FontWeight.w800,
                    color: Tone.navy,
                    fontFeatures: tabular,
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

class _ConsentChip extends StatelessWidget {
  const _ConsentChip(this.c);
  final AppointmentConsent c;

  @override
  Widget build(BuildContext context) {
    final (bg, ink, border, icon) = switch (c.status) {
      'Pending' => (
        const Color(0xFFFFF9E9),
        const Color(0xFFD88200),
        const Color(0xFFFFD900),
        LucideIcons.info,
      ),
      'Approved' => (
        const Color(0xFFE9FFF1),
        const Color(0xFF008A2E),
        const Color(0xFF00D84E),
        LucideIcons.circleCheck,
      ),
      'Rejected' => (
        const Color(0xFFFFF1F1),
        const Color(0xFFD90034),
        const Color(0xFFFF0000),
        LucideIcons.circleX,
      ),
      _ => (
        AppColors.gray100,
        AppColors.gray600,
        AppColors.gray200,
        LucideIcons.info,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            c.name,
            style: AppText.sm.copyWith(fontWeight: FontWeight.w500, color: ink),
          ),
          const SizedBox(width: 6),
          Icon(icon, size: 16, color: ink),
        ],
      ),
    );
  }
}

class _GreyChip extends StatelessWidget {
  const _GreyChip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: Tone.wash,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: Tone.hairline),
    ),
    child: Text(
      text,
      style: AppText.xs.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF2F3349),
      ),
    ),
  );
}

class _Products extends StatelessWidget {
  const _Products(this.products);
  final List<AppointmentProduct> products;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < products.length; i++)
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Tone.hairline)),
          ),
          child: Row(
            children: [
              Text(
                '${i + 1}.',
                style: AppText.xs.copyWith(color: AppColors.gray500),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      products[i].name,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.gray900,
                      ),
                    ),
                    if (products[i].sku.isNotEmpty)
                      Text(
                        'SKU: ${products[i].sku}',
                        style: AppText.xs.copyWith(color: AppColors.gray500),
                      ),
                  ],
                ),
              ),
              Text(
                '× ${_qty(products[i].quantity)}   ${_money(products[i].price)}',
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w500,
                  color: AppColors.gray900,
                  fontFeatures: tabular,
                ),
              ),
            ],
          ),
        ),
    ],
  );

  static String _qty(double q) =>
      q == q.roundToDouble() ? '${q.toInt()}' : q.toStringAsFixed(2);
}

class _Notes extends ConsumerWidget {
  const _Notes({required this.eventId, required this.d});
  final int eventId;
  final AppointmentDetail d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = appointmentDetailStore(eventId);
    final notes = ref.watch(provider.select((s) => s.notes));
    final saving = ref.watch(provider.select((s) => s.busy == 'notes'));
    final isAdmin = ref.watch(sessionStore.select((s) => s.isAdmin));
    return _SectionCard(
      icon: LucideIcons.notebookPen,
      title: 'Notes',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${notes.length}/200',
            style: AppText.xs.copyWith(
              color: Tone.faint,
              fontFeatures: tabular,
            ),
          ),
          const SizedBox(width: 10),
          AppButton.negative(
            label: saving ? 'Saving...' : 'Save',
            size: AppButtonSize.small,
            onPressed: saving || isAdmin
                ? null
                : () async {
                    FocusScope.of(context).unfocus();
                    final err = await ref.read(provider.notifier).saveNotes();
                    if (err != null && context.mounted) _snack(context, err);
                  },
          ),
        ],
      ),
      child: AppInput(
        // A fresh field when the server's notes change (after a save
        // or a refresh); typing goes to the store.
        key: ValueKey('notes-${d.appointmentId}-${d.notes}'),
        label: 'Add Notes',
        hideLabel: true,
        initialValue: notes,
        hint: 'Type a message...',
        maxLines: 4,
        maxLength: 200,
        enabled: !isAdmin,
        onChanged: ref.read(provider.notifier).setNotes,
      ),
    );
  }
}

/// Check-in → record visit → checkout, as the web lays them out for
/// clinics, or the no-show notice.
/// Pinned bottom bar: Check-In and Record Visit side by side, Checkout
/// full width below.
class _ActionBar extends ConsumerWidget {
  const _ActionBar({required this.eventId, required this.d});
  final int eventId;
  final AppointmentDetail d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionStore);
    final busy = ref.watch(
      appointmentDetailStore(eventId).select((s) => s.busy),
    );
    if (d.noShow) {
      return _BarShell(
        children: [
          SizedBox(
            width: double.infinity,
            height: AppSize.buttonCta,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.gray500,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    LucideIcons.userX,
                    size: 16,
                    color: AppColors.white,
                  ),
                  const SizedBox(width: 8),
                  Text('No-Show', style: AppText.buttonPositive),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          _InfoLine('This appointment was marked as a "No-Show".'),
        ],
      );
    }
    if (d.cancelled || session.isAdmin) return const SizedBox.shrink();

    final canManage =
        session.can('calendar.appointment.manage.all') ||
        session.can('calendar.appointment.manage.own');
    final checkedOut = d.completed;
    final checkedIn = d.checkedIn;
    final canCheckout =
        checkedIn && session.can('checkout.invoice.generate') && busy == null;

    return _BarShell(
      children: [
        Row(
          children: [
            Expanded(
              child: _CheckInButton(
                label: busy == 'checkIn'
                    ? 'Processing...'
                    : checkedOut
                    ? 'Already Checked Out'
                    : checkedIn
                    ? 'Checked-In'
                    : 'Check-In Patient',
                done: checkedIn,
                onTap: busy != null || checkedIn || checkedOut || !canManage
                    ? null
                    : () async {
                        final err = await ref
                            .read(appointmentDetailStore(eventId).notifier)
                            .checkIn();
                        if (err != null && context.mounted) {
                          _snack(context, err);
                        }
                      },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _RecordVisitButton(
                recorded: d.flow.isRecordMarked,
                onTap: session.can('appointment.soap.perform')
                    ? () =>
                          _snack(context, 'Record Visit is not in the app yet')
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AppButton.positive(
          label: 'Checkout',
          icon: LucideIcons.shoppingCart,
          size: AppButtonSize.cta,
          expand: true,
          onPressed: canCheckout
              ? () {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  openDestination(context, ref, AppDestination.checkout);
                }
              : null,
        ),
        if (!checkedIn && !checkedOut) ...[
          const SizedBox(height: 10),
          _InfoLine('Please check-in patient to proceed to checkout'),
        ],
      ],
    );
  }
}

/// White, slightly see-through panel pinned to the bottom edge.
class _BarShell extends StatelessWidget {
  const _BarShell({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PinnedActionBar(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class _CheckInButton extends StatelessWidget {
  const _CheckInButton({
    required this.label,
    required this.done,
    required this.onTap,
  });

  final String label;
  final bool done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = done ? const Color(0xFF006F2C) : const Color(0xFFEAEBED);
    final ink = done ? AppColors.white : const Color(0xFF404563);
    return SizedBox(
      height: AppSize.buttonCta,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                done ? LucideIcons.check : LucideIcons.logIn,
                size: 16,
                color: ink,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  // Filled, like Checkout: the positive button weight.
                  style: AppText.buttonPositive.copyWith(color: ink),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordVisitButton extends StatelessWidget {
  const _RecordVisitButton({required this.recorded, required this.onTap});

  final bool recorded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ink = recorded ? const Color(0xFF006F2C) : const Color(0xFF404563);
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: SizedBox(
        height: AppSize.buttonCta,
        child: Material(
          color: recorded ? const Color(0xFFCFFAD1) : AppColors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(
              color: recorded ? const Color(0xFF006F2C) : AppColors.gray300,
              width: recorded ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(LucideIcons.heartPulse, size: 16, color: ink),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Record Visit',
                    // Outlined: the negative button weight.
                    style: AppText.buttonNegative.copyWith(color: ink),
                    overflow: TextOverflow.ellipsis,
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

class _InfoLine extends StatelessWidget {
  const _InfoLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Icon(LucideIcons.info, size: 16, color: Color(0xFF7C82AA)),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: AppText.sm.copyWith(
            fontWeight: FontWeight.w500,
            color: const Color(0xFF7C82AA),
          ),
        ),
      ),
    ],
  );
}

/// Check In from the calendar sheet or Home: calls the API and shows any
/// error as a snackbar.
Future<void> checkInFromCalendar(
  BuildContext context,
  WidgetRef ref,
  int eventId,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final error = await checkInBooking(ref, eventId);
  if (error != null) {
    messenger.showSnackBar(SnackBar(content: Text(error)));
  }
}
