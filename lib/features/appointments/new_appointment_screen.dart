import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_menu.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../clients/clients_screen.dart' show openClient;
import '../clients/clients_store.dart';
import '../clients/clients_widgets.dart' show showFormSheet;
import 'appointments_api.dart';
import 'new_appointment_store.dart';
import 'service_sheet.dart';
import '../../core/names.dart';

/// Opens New Appointment. [date] carries the day (and the slot's time,
/// when it isn't midnight); [customerId] preselects the client.
void openNewAppointment(
  BuildContext context, {
  DateTime? date,
  int? customerId,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) => NewAppointmentScreen(date: date, customerId: customerId),
  ),
);

/// Opens the same form on an existing appointment (by appointment id, not
/// calendar event id), like the web's `appointments/edit/[id]`.
/// Opens it in the same tall form drawer as Edit Client and Edit Pet,
/// with Cancel / Update Appointment pinned below.
Future<void> openEditAppointment(
  BuildContext context,
  WidgetRef ref,
  int appointmentId,
) {
  BuildContext? sheetContext;
  return showFormSheet<void>(
    context,
    title: 'Edit Appointment',
    subtitle: 'Update the time, services and details',
    icon: LucideIcons.squarePen,
    canvas: true,
    primary: 'Update Appointment',
    onSubmit: () {
      final sheet = sheetContext;
      if (sheet == null || !sheet.mounted) return;
      if (ref.read(newAppointmentStore).editLoading) return;
      _CreateBar.submit(sheet, ref);
    },
    body: (sheet) {
      sheetContext = sheet;
      return _EditSheetBody(appointmentId: appointmentId);
    },
  );
}

/// Edit form inside the drawer: loads the appointment, then the sections.
class _EditSheetBody extends ConsumerStatefulWidget {
  const _EditSheetBody({required this.appointmentId});
  final int appointmentId;

  @override
  ConsumerState<_EditSheetBody> createState() => _EditSheetBodyState();
}

class _EditSheetBodyState extends ConsumerState<_EditSheetBody> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(newAppointmentStore.notifier).openEdit(widget.appointmentId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final loading = ref.watch(
      newAppointmentStore.select((s) => s.editLoading || s.editingId == null),
    );
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.action),
        ),
      );
    }
    return const _FormSections();
  }
}

/// Every section of the form, top to bottom; shared by the New
/// Appointment page and the Edit Appointment drawer.
class _FormSections extends ConsumerWidget {
  const _FormSections();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(newAppointmentStore);
    final store = ref.read(newAppointmentStore.notifier);
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.lookupsError != null) ...[
            _Banner(
              s.lookupsError!,
              onRetry: s.editing
                  ? () => store.openEdit(s.editingId!)
                  : store.retryLookups,
            ),
            const SizedBox(height: 12),
          ],
          const _HeroCard(),
          const SizedBox(height: 16),
          const _WhenCard(),
          const SizedBox(height: 16),
          const _ClientCard(),
          const SizedBox(height: 16),
          const _ServicesCard(),
          const SizedBox(height: 16),
          const _ExtrasCard(),
          const SizedBox(height: 16),
          const _SummaryCard(),
        ],
      ),
    );
  }
}

/// The web's New Appointment page reshaped for a phone: when, client and
/// pets, services, extras and the summary, top to bottom.
class NewAppointmentScreen extends ConsumerStatefulWidget {
  const NewAppointmentScreen({
    super.key,
    this.date,
    this.customerId,
    this.editAppointmentId,
  });

  final DateTime? date;
  final int? customerId;
  final int? editAppointmentId;

  @override
  ConsumerState<NewAppointmentScreen> createState() =>
      _NewAppointmentScreenState();
}

class _NewAppointmentScreenState extends ConsumerState<NewAppointmentScreen> {
  @override
  void initState() {
    super.initState();
    // Providers can't change mid-build, so seed the form after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final store = ref.read(newAppointmentStore.notifier);
      final editId = widget.editAppointmentId;
      if (editId != null) {
        store.openEdit(editId);
      } else {
        store.open(date: widget.date, customerId: widget.customerId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(newAppointmentStore);
    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: PageHeader(
        title: s.editing ? 'Edit Appointment' : 'New Appointment',
        showBack: true,
      ),
      // The form scrolls behind the pinned Cancel / Create bar.
      extendBody: true,
      bottomNavigationBar: const _CreateBar(),
      body: Builder(
        // Below the Scaffold, so the inset includes the pinned bar.
        builder: (context) => s.editLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.action),
              )
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  pinnedBarInset(context),
                ),
                children: const [_FormSections()],
              ),
      ),
    );
  }
}

// ── Shared bits ───────────────────────────────────────────

String _money(double v) =>
    '₹ ${v == 0 ? '00.00' : NumberFormat('#,##0.00', 'en_IN').format(v)}';

String _time(DateTime t) => DateFormat('hh:mm a').format(t);

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// White section card with an icon-well header, matching the appointment
/// detail page.
class _Card extends StatelessWidget {
  const _Card({required this.child, this.title, this.icon, this.trailing});

  final String? title;
  final IconData? icon;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: surface(radius: 16),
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
                    decoration: BoxDecoration(
                      color: Tone.selectedWash,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, size: 15, color: Tone.navySoft),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    title!,
                    style: AppText.base.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                    ),
                  ),
                ),
                ?trailing,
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

/// Navy preview at the top: the booking as it stands (when, who, how
/// many services, total), updating as the form is filled.
class _HeroCard extends ConsumerWidget {
  const _HeroCard();

  static const _glass = Color(0x1FFFFFFF);
  static const _soft = Color(0xB3FFFFFF);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(newAppointmentStore);
    final start = s.start, end = s.end;
    final t = DateFormat('h:mm a');
    final mins = end == null ? 0 : end.difference(start).inMinutes;
    final duration = mins <= 0
        ? ''
        : mins < 60
        ? '$mins min'
        : '${mins ~/ 60}h${mins % 60 == 0 ? '' : ' ${mins % 60}m'}';
    final count = s.lines.length;
    final chips = <(IconData, String)>[
      (LucideIcons.user, s.client?.name ?? 'No client yet'),
      (LucideIcons.stethoscope, '$count service${count == 1 ? '' : 's'}'),
      (
        s.kind == AppointmentKind.emergency
            ? LucideIcons.siren
            : LucideIcons.tag,
        s.kind.label,
      ),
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
            children: [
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
                      DateFormat('MMM').format(start).toUpperCase(),
                      style: AppText.xs.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        color: _soft,
                      ),
                    ),
                    Text(
                      DateFormat('dd').format(start),
                      style: AppText.xl.copyWith(
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.1,
                        fontFeatures: tabular,
                      ),
                    ),
                    Text(
                      DateFormat('EEE').format(start),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.editing ? 'EDITING APPOINTMENT' : 'NEW APPOINTMENT',
                      style: AppText.xs.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: _soft,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${t.format(start)}${end == null ? '' : ' – ${t.format(end)}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.lg.copyWith(
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        fontFeatures: tabular,
                      ),
                    ),
                    Text(
                      duration.isEmpty
                          ? 'Add a service to set the end'
                          : duration,
                      style: AppText.xs.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _soft,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'TOTAL',
                    style: AppText.xs.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: _soft,
                    ),
                  ),
                  Text(
                    NumberFormat.currency(
                      locale: 'en_IN',
                      symbol: '₹',
                      decimalDigits: 0,
                    ).format(s.total),
                    style: AppText.lg.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      fontFeatures: tabular,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (icon, label) in chips)
                Container(
                  constraints: const BoxConstraints(maxWidth: 220),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _glass,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 12, color: Colors.white),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xs.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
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
}

class _Banner extends StatelessWidget {
  const _Banner(this.text, {required this.onRetry});
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
    decoration: BoxDecoration(
      color: Tone.negativeWash,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Tone.negativeBorder),
    ),
    child: Row(
      children: [
        const Icon(LucideIcons.triangleAlert, size: 16, color: Tone.negative),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: AppText.sm.copyWith(color: Tone.negative)),
        ),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String? text;

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            text!,
            textAlign: TextAlign.center,
            style: AppText.sm.copyWith(color: AppColors.red500),
          ),
        );
}

/// A read-only field that opens a picker (date, time).
class _TapField extends StatelessWidget {
  const _TapField({
    required this.label,
    required this.value,
    required this.icon,
    this.onTap,
    this.required = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppFieldLabel(label, required: required),
        Opacity(
          opacity: onTap == null ? 0.6 : 1,
          child: Material(
            color: AppColors.bgLight,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: AppColors.gray300),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 46,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          value.isEmpty ? 'hh:mm' : value,
                          style: AppText.sm.copyWith(
                            fontWeight: FontWeight.w600,
                            color: value.isEmpty ? AppColors.gray500 : Tone.ink,
                          ),
                        ),
                      ),
                      Icon(icon, size: 16, color: Tone.muted),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── When ──────────────────────────────────────────────────

class _WhenCard extends ConsumerWidget {
  const _WhenCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final start = ref.watch(newAppointmentStore.select((s) => s.start));
    final end = ref.watch(newAppointmentStore.select((s) => s.end));
    final kind = ref.watch(newAppointmentStore.select((s) => s.kind));
    final store = ref.read(newAppointmentStore.notifier);
    return _Card(
      title: 'Date & Time',
      icon: LucideIcons.calendarClock,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _TapField(
                  label: 'Check-In Date',
                  required: true,
                  icon: LucideIcons.calendar,
                  value: DateFormat('dd MMM yyyy').format(start),
                  onTap: () async {
                    final day = await showDatePicker(
                      context: context,
                      initialDate: start,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(
                        const Duration(days: 365 * 3),
                      ),
                    );
                    if (day != null) store.setDay(day);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppDropdown<AppointmentKind>(
                  label: 'Type',
                  value: kind,
                  searchable: false,
                  options: [
                    for (final k in AppointmentKind.values)
                      DropOption(k, k.label),
                  ],
                  onChanged: store.setKind,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _TapField(
                  label: 'Start Time',
                  required: true,
                  icon: LucideIcons.clock,
                  value: _time(start),
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay.fromDateTime(start),
                    );
                    if (t == null) return;
                    // The web's picker moves in 5-minute steps.
                    store.setStartTime(t.hour, t.minute - t.minute % 5);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TapField(
                  label: 'End Time',
                  required: true,
                  icon: LucideIcons.clock,
                  value: end == null ? '' : _time(end),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Client & pets ─────────────────────────────────────────

class _ClientCard extends ConsumerWidget {
  const _ClientCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(newAppointmentStore);
    final store = ref.read(newAppointmentStore.notifier);
    final c = s.client;
    return _Card(
      title: 'Client & Pet',
      icon: LucideIcons.users,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (c == null && !s.clientLoading)
            _PickClient(onTap: () => _pickClient(context, ref))
          else if (c == null)
            const _Loading('Loading client...')
          else
            _ChosenClient(
              client: c,
              onChange: () => _pickClient(context, ref),
              onClear: store.clearClient,
            ),
          _ErrorText(s.customerError ?? s.clientError),
          if (c != null) ...[
            const SizedBox(height: 14),
            _ClientFacts(c),
            const SizedBox(height: 18),
            Text(
              'Pet(s)',
              style: AppText.lg.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.gray900,
              ),
            ),
            const SizedBox(height: 10),
            if (s.clientLoading)
              const _Loading('Loading pets...')
            else if (s.pets.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'No Pet(s) Found',
                  textAlign: TextAlign.center,
                  style: AppText.sm.copyWith(color: AppColors.gray500),
                ),
              )
            else
              for (final p in s.pets) ...[
                _PetTile(pet: p, clientId: c.id),
                const SizedBox(height: 10),
              ],
          ],
        ],
      ),
    );
  }

  Future<void> _pickClient(BuildContext context, WidgetRef ref) async {
    final id = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.white,
      barrierColor: Tone.navy.withValues(alpha: 0.45),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _ClientPicker(),
    );
    if (id != null) ref.read(newAppointmentStore.notifier).selectClient(id);
  }
}

class _Loading extends StatelessWidget {
  const _Loading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.gray500,
          ),
        ),
        const SizedBox(width: 8),
        Text(text, style: AppText.sm.copyWith(color: AppColors.gray500)),
      ],
    ),
  );
}

class _PickClient extends StatelessWidget {
  const _PickClient({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.bgLight,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: AppColors.gray300),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 46,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              const Icon(LucideIcons.search, size: 16, color: Tone.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Search client by name or phone',
                  style: AppText.sm.copyWith(color: AppColors.gray500),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ChosenClient extends StatelessWidget {
  const _ChosenClient({
    required this.client,
    required this.onChange,
    required this.onClear,
  });

  final Client client;
  final VoidCallback onChange;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Material(
    color: Tone.selectedWash,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: AppColors.gray200),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onChange,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Row(
          children: [
            InitialsAvatar(name: client.name, size: 36, fontSize: 13),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    client.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Tone.ink,
                    ),
                  ),
                  Text(
                    client.phoneDisplay.trim(),
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Clear client',
              onPressed: onClear,
              icon: const Icon(LucideIcons.x, size: 18, color: Tone.muted),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ClientFacts extends StatelessWidget {
  const _ClientFacts(this.c);
  final Client c;

  @override
  Widget build(BuildContext context) {
    final facts = [
      ('Phone Number', c.phone),
      ('Email ID', c.email),
      (
        'Last Visit',
        c.lastVisit == null
            ? 'No visits yet'
            : DateFormat('hh:mm a, dd MMM yyyy').format(c.lastVisit!),
      ),
    ];
    return Column(
      children: [
        for (final f in facts)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.gray100)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    f.$1,
                    style: AppText.xs.copyWith(color: AppColors.gray500),
                  ),
                ),
                Flexible(
                  child: Text(
                    f.$2.isEmpty ? '-' : f.$2,
                    textAlign: TextAlign.right,
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w500,
                      color: AppColors.gray700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _Balance(
                'Due',
                c.due,
                const Color(0xFFFEF2F2),
                AppColors.red600,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Balance(
                'Advance',
                c.advanceBalance,
                const Color(0xFFECFDF5),
                const Color(0xFF047857),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Balance extends StatelessWidget {
  const _Balance(this.label, this.amount, this.bg, this.ink);
  final String label;
  final double amount;
  final Color bg;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.xs.copyWith(color: ink)),
        Text(
          NumberFormat.currency(
            locale: 'en_IN',
            symbol: '₹',
            decimalDigits: 0,
          ).format(amount),
          style: AppText.sm.copyWith(fontWeight: FontWeight.w700, color: ink),
        ),
      ],
    ),
  );
}

class _PetTile extends ConsumerWidget {
  const _PetTile({required this.pet, required this.clientId});
  final Pet pet;
  final int clientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(
      newAppointmentStore.select((s) => s.expandedPetId == pet.id),
    );
    final tab = ref.watch(newAppointmentStore.select((s) => s.petTab));
    final store = ref.read(newAppointmentStore.notifier);
    final summary = [
      titleName(pet.species),
      titleName(pet.breed),
      pet.sex,
      if (pet.dobKnown) DateFormat('dd MMM yyyy').format(pet.dob),
    ].where((v) => v.isNotEmpty).join(' | ');
    return Container(
      decoration: BoxDecoration(
        color: open ? AppColors.white : AppColors.gray50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.gray200),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => store.togglePet(pet.id),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: pet.avatar.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      InitialsAvatar.initials(pet.name),
                      style: AppText.base.copyWith(
                        fontWeight: FontWeight.w700,
                        color: pet.avatar,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pet.name,
                          style: AppText.base.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.gray900,
                          ),
                        ),
                        if (summary.isNotEmpty)
                          Text(
                            summary,
                            style: AppText.xs.copyWith(
                              color: AppColors.gray600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: const Icon(
                      LucideIcons.chevronDown,
                      size: 18,
                      color: AppColors.gray400,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (open) ...[
            const Divider(height: 1, color: AppColors.gray200),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _TabChip(
                        'Patient Details',
                        selected: tab == 'details',
                        onTap: () => store.setPetTab(pet.id, 'details'),
                      ),
                      const SizedBox(width: 8),
                      _TabChip(
                        'Medical Alerts',
                        selected: tab == 'alerts',
                        onTap: () => store.setPetTab(pet.id, 'alerts'),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () => openClient(context, clientId),
                        iconAlignment: IconAlignment.end,
                        icon: const Icon(LucideIcons.arrowRight, size: 14),
                        label: const Text('Profile'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (tab == 'details')
                    _PetFacts(pet)
                  else
                    _PetAlerts(petId: pet.id),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? AppColors.gray200 : AppColors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: AppColors.gray400),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          style: AppText.xs.copyWith(
            fontWeight: FontWeight.w500,
            color: selected ? AppColors.gray900 : AppColors.gray600,
          ),
        ),
      ),
    ),
  );
}

class _PetFacts extends StatelessWidget {
  const _PetFacts(this.p);
  final Pet p;

  @override
  Widget build(BuildContext context) {
    final facts = [
      ('Name', p.name),
      ('Breed', titleName(p.breed)),
      ('Color', p.color),
      ('Neutered/Spayed', p.neutered ? 'Yes' : 'No'),
      ('Sex', p.sex),
      ('D.O.B', p.dobKnown ? DateFormat('dd MMM yyyy').format(p.dob) : ''),
      ('Behaviour', p.behaviour),
      ('Blood Type', p.bloodType),
      ('Type', titleName(p.species)),
      ('Microchip ID', p.microchip),
      ('Distinctive Marks', p.marks),
    ];
    return Wrap(
      runSpacing: 10,
      children: [
        for (final f in facts)
          FractionallySizedBox(
            widthFactor: 0.5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${f.$1}:',
                  style: AppText.xs.copyWith(color: AppColors.gray500),
                ),
                Text(
                  f.$2.isEmpty ? '-' : f.$2,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray900,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PetAlerts extends ConsumerWidget {
  const _PetAlerts({required this.petId});
  final int petId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(newAppointmentStore.select((s) => s.alerts));
    if (!alerts.containsKey(petId) || alerts[petId] == null) {
      return const _Loading('Loading alerts...');
    }
    final list = alerts[petId]!;
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'No medical alerts',
          textAlign: TextAlign.center,
          style: AppText.sm.copyWith(color: AppColors.gray500),
        ),
      );
    }
    return Column(
      children: [
        for (final a in list)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.bellRing,
                  size: 14,
                  color: Color(0xFFD88200),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '"${a.label}"',
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w500,
                      color: AppColors.gray900,
                    ),
                  ),
                ),
                if (a.date != null)
                  Text(
                    DateFormat('HH:mm, dd MMM yyyy').format(a.date!),
                    style: AppText.xs.copyWith(color: AppColors.gray500),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The web's `ClientPicker`: search the clinic's clients by name or phone.
class _ClientPicker extends ConsumerWidget {
  const _ClientPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(clientSearchStore);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.gray300,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Select Client',
                      style: AppText.lg.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Tone.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 20),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppSearchField(
                hint: 'Search by name or phone',
                onChanged: ref.read(clientSearchStore.notifier).setQuery,
              ),
            ),
            const SizedBox(height: 8),
            if (s.loading)
              const LinearProgressIndicator(
                minHeight: 2,
                color: AppColors.action,
                backgroundColor: AppColors.gray100,
              ),
            Expanded(
              child: s.error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          s.error!,
                          textAlign: TextAlign.center,
                          style: AppText.sm.copyWith(color: Tone.negative),
                        ),
                      ),
                    )
                  : s.results.isEmpty && !s.loading
                  ? Center(
                      child: Text(
                        'No clients found',
                        style: AppText.sm.copyWith(color: AppColors.gray500),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                      itemCount: s.results.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: AppColors.gray100),
                      itemBuilder: (_, i) {
                        final c = s.results[i];
                        final pets = [
                          for (final p in c.pets)
                            if (!p.deceased) p.name,
                        ];
                        return ListTile(
                          onTap: () => Navigator.of(context).pop(c.id),
                          leading: InitialsAvatar(
                            name: c.name,
                            size: 36,
                            fontSize: 13,
                          ),
                          title: Text(
                            c.name,
                            style: AppText.sm.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Tone.ink,
                            ),
                          ),
                          subtitle: Text(
                            [
                              c.phoneDisplay.trim(),
                              pets.isEmpty ? 'No Pet' : pets.join(', '),
                            ].where((v) => v.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Services ──────────────────────────────────────────────

class _ServicesCard extends ConsumerWidget {
  const _ServicesCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(newAppointmentStore);
    final store = ref.read(newAppointmentStore.notifier);
    final ready = s.client != null && s.pets.isNotEmpty;
    Widget body;
    if (!ready) {
      body = _Note(
        'Please select a customer with pets before adding services.',
      );
    } else if (s.lookupsLoading) {
      body = const _Loading('Loading services...');
    } else if (s.lookupsError != null) {
      body = _Note(s.lookupsError!, error: true);
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final l in s.lines) ...[
            _LineCard(
              line: l,
              onEdit: () => openServiceSheet(context, ref, editing: l),
              onDelete: () async {
                final ok = await showConfirmSheet(
                  context,
                  title: 'Delete Service?',
                  message:
                      'Are you sure you want to delete this service? This '
                      'action cannot be undone.',
                  icon: LucideIcons.trash2,
                  yes: 'Delete',
                );
                if (ok) store.removeLine(l.key);
              },
              onQuantity: (q) => store.setQuantity(l.key, q),
            ),
            const SizedBox(height: 10),
          ],
          _AddService(onTap: () => openServiceSheet(context, ref)),
          _ErrorText(s.servicesError),
        ],
      );
    }
    return _Card(
      title: 'Services',
      icon: LucideIcons.stethoscope,
      trailing: s.lines.isEmpty
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Tone.selectedWash,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '${s.lines.length} added',
                style: AppText.xs.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Tone.navySoft,
                ),
              ),
            ),
      child: body,
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.error = false});
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 60),
    alignment: Alignment.center,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: error ? const Color(0xFFFEF2F2) : AppColors.gray50,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(
        color: error ? const Color(0xFFFECACA) : AppColors.gray200,
      ),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: AppText.sm.copyWith(
        fontWeight: FontWeight.w500,
        color: error ? AppColors.red600 : AppColors.gray500,
      ),
    ),
  );
}

class _AddService extends StatelessWidget {
  const _AddService({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: CustomPaint(
      painter: _DashedBorder(),
      child: SizedBox(
        height: 60,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(LucideIcons.plus, size: 16, color: AppColors.blue600),
            const SizedBox(width: 6),
            Text(
              'Add Service',
              style: AppText.buttonPositive.copyWith(color: AppColors.blue600),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DashedBorder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.gray300
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      );
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LineCard extends StatelessWidget {
  const _LineCard({
    required this.line,
    required this.onEdit,
    required this.onDelete,
    required this.onQuantity,
  });

  final ServiceLine line;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<int> onQuantity;

  @override
  Widget build(BuildContext context) {
    final l = line;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.gray50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.gray200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.service.name,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.gray900,
                      ),
                    ),
                    Text(
                      '${l.petName} · ${l.memberName}',
                      style: AppText.xs.copyWith(color: AppColors.gray600),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit service',
                onPressed: onEdit,
                icon: const Icon(
                  LucideIcons.pencil,
                  size: 16,
                  color: AppColors.gray600,
                ),
              ),
              IconButton(
                tooltip: 'Delete service',
                onPressed: onDelete,
                icon: const Icon(
                  LucideIcons.trash2,
                  size: 16,
                  color: AppColors.red500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (l.start != null)
                _Pill(
                  LucideIcons.clock,
                  '${_time(l.start!)} – ${_time(l.end!)}',
                ),
              _Pill(LucideIcons.timer, '${l.duration} Min'),
              if (l.pause > 0)
                _Pill(LucideIcons.pause, '${l.pause} Min buffer'),
              if (l.consentForms.isNotEmpty)
                _Pill(
                  LucideIcons.fileSignature,
                  '${l.consentForms.length} consent form'
                  '${l.consentForms.length == 1 ? '' : 's'}',
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _Stepper(
                value: l.quantity,
                enabled: !l.service.isBasic,
                onChanged: onQuantity,
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  _money(l.price),
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.gray900,
                    fontFeatures: tabular,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: AppColors.gray200),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: AppColors.gray500),
        const SizedBox(width: 4),
        Text(text, style: AppText.xs.copyWith(color: AppColors.gray700)),
      ],
    ),
  );
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, int next, bool can) => InkWell(
      onTap: enabled && can ? () => onChanged(next) : null,
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: 30,
        height: 30,
        child: Icon(
          icon,
          size: 14,
          color: enabled && can ? AppColors.gray700 : AppColors.gray300,
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.gray200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(LucideIcons.minus, value - 1, value > 1),
          SizedBox(
            width: 28,
            child: Text(
              'x$value',
              textAlign: TextAlign.center,
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.gray900,
              ),
            ),
          ),
          btn(LucideIcons.plus, value + 1, value < 20),
        ],
      ),
    );
  }
}

// ── Extras ────────────────────────────────────────────────

class _ExtrasCard extends ConsumerWidget {
  const _ExtrasCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = ref.watch(newAppointmentStore.select((s) => s.color));
    final tags = ref.watch(newAppointmentStore.select((s) => s.tags));
    final channel = ref.watch(newAppointmentStore.select((s) => s.channel));
    final store = ref.read(newAppointmentStore.notifier);
    return _Card(
      title: 'Appointment Details',
      icon: LucideIcons.slidersHorizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppFieldLabel('Colour'),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.5,
            children: [
              _Swatch(
                selected: color == 'auto',
                onTap: () => store.setColor('auto'),
                child: Text(
                  'Auto',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              for (final c in appointmentColors.take(6))
                _Swatch(
                  color: c.$2,
                  selected: color == c.$1,
                  onTap: () => store.setColor(c.$1),
                ),
            ],
          ),
          const SizedBox(height: 18),
          const AppFieldLabel('Tags'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in appointmentTags)
                _TagChip(
                  t.$2,
                  selected: tags.contains(t.$1),
                  onTap: () => store.toggleTag(t.$1),
                ),
            ],
          ),
          const SizedBox(height: 18),
          AppDropdown<AppointmentChannel>(
            label: 'Channel',
            value: channel,
            searchable: false,
            icon: LucideIcons.radioTower,
            options: [
              for (final c in AppointmentChannel.values) DropOption(c, c.label),
            ],
            onChanged: store.setChannel,
          ),
          const SizedBox(height: 18),
          AppInput(
            label: 'Comments',
            hint: 'Enter comments',
            maxLines: 3,
            onChanged: store.setNotes,
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.selected,
    required this.onTap,
    this.color,
    this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Color? color;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Material(
    color: color ?? AppColors.bgLight,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(
        color: selected ? AppColors.gray900 : AppColors.gray300,
        width: selected ? 2 : 1,
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Center(
        child:
            child ??
            (selected
                ? const Icon(
                    LucideIcons.check,
                    size: 16,
                    color: AppColors.white,
                  )
                : null),
      ),
    ),
  );
}

class _TagChip extends StatelessWidget {
  const _TagChip(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? Tone.selectedWash : AppColors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(99),
      side: BorderSide(color: selected ? AppColors.blue600 : AppColors.gray300),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(LucideIcons.check, size: 12, color: AppColors.blue600),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w500,
                color: selected ? AppColors.blue600 : AppColors.gray700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ── Summary & create ──────────────────────────────────────

class _SummaryCard extends ConsumerWidget {
  const _SummaryCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(newAppointmentStore);
    final store = ref.read(newAppointmentStore.notifier);
    Widget row(String label, String value, {Color? ink, bool bold = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: (bold ? AppText.base : AppText.sm).copyWith(
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                    color: ink ?? AppColors.gray900,
                  ),
                ),
              ),
              Text(
                value,
                style: (bold ? AppText.base : AppText.sm).copyWith(
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                  color: ink ?? AppColors.gray900,
                  fontFeatures: tabular,
                ),
              ),
            ],
          ),
        );
    return _Card(
      title: 'Summary',
      icon: LucideIcons.receipt,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row('Subtotal', _money(s.subtotal)),
          row('Discount', _money(0), ink: const Color(0xFF05B650)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Tone.selectedWash,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Grand Total',
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.navySoft,
                    ),
                  ),
                ),
                Text(
                  _money(s.total),
                  style: AppText.lg.copyWith(
                    fontWeight: FontWeight.w800,
                    color: Tone.navy,
                    fontFeatures: tabular,
                  ),
                ),
              ],
            ),
          ),
          // The web's edit page has no WhatsApp confirmation.
          if (!s.editing) ...[
            const Divider(height: 24, color: AppColors.gray200),
            Row(
              children: [
                Switch(
                  value: s.whatsapp,
                  activeTrackColor: const Color(0xFF05B650),
                  onChanged: store.setWhatsapp,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Send confirmation on whatsapp',
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w500,
                      color: AppColors.gray600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Pinned footer: Cancel and Create Appointment.
class _CreateBar extends ConsumerWidget {
  const _CreateBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(newAppointmentStore);
    return PinnedActionBar(
      child: Row(
        children: [
          Expanded(
            child: AppButton.negative(
              label: 'Cancel',
              expand: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: AppButton.positive(
              label: s.editing
                  ? (s.submitting ? 'Updating...' : 'Update Appointment')
                  : (s.submitting ? 'Creating...' : 'Create Appointment'),
              icon: s.editing ? LucideIcons.check : LucideIcons.plus,
              expand: true,
              onPressed: s.submitting || s.lookupsError != null
                  ? null
                  : () => submit(context, ref),
            ),
          ),
        ],
      ),
    );
  }

  /// Validates and books (or updates), asking about a past start and busy
  /// team members on the way.
  static Future<void> submit(
    BuildContext context,
    WidgetRef ref, {
    bool pastConfirmed = false,
    bool skipAvailability = false,
  }) async {
    final store = ref.read(newAppointmentStore.notifier);
    final out = await store.submit(
      pastConfirmed: pastConfirmed,
      skipAvailability: skipAvailability,
    );
    if (!context.mounted) return;
    switch (out) {
      case SubmitInvalid():
        return;
      case SubmitPastDate():
        final ok = await showConfirmSheet(
          context,
          title: 'Past appointment',
          message: 'This appointment is being created for a past date/time.',
          icon: LucideIcons.history,
          yes: 'Yes, Continue',
        );
        // The web skips the availability check for past bookings.
        if (ok && context.mounted) {
          await submit(
            context,
            ref,
            pastConfirmed: true,
            skipAvailability: true,
          );
        }
      case SubmitConflicts(:final members):
        final lines = [
          for (final m in members)
            '${m.name}: ${[if (m.overlapping) 'Overlapping appointment', if (m.blocked) 'Time slot is blocked', if (m.outOfShift) 'Outside of working shift'].join(', ')}',
        ];
        final ok = await showConfirmSheet(
          context,
          title: 'Availability Conflicts Detected',
          message:
              'There are availability issues with the selected team members. '
              'Are you sure you want to proceed?\n\n${lines.join('\n')}',
          yes: 'Proceed Anyway',
        );
        if (ok && context.mounted) {
          await submit(
            context,
            ref,
            pastConfirmed: true,
            skipAvailability: true,
          );
        }
      case SubmitFailed(:final message):
        _snack(context, message);
      case SubmitDone():
        // The form closing (and the calendar / detail refreshing) is the
        // confirmation.
        Navigator.of(context).pop();
    }
  }
}
