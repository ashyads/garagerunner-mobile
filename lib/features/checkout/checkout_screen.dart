import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import 'checkout_api.dart' show checkoutApiProvider;
import 'checkout_sheets.dart';
import 'checkout_store.dart';
import 'checkout_widgets.dart';
import 'invoice_edit.dart';
import 'ledger_card.dart';
import 'payment_panel.dart';
import '../clients/client_sheets.dart' show openClientForm, openPetForm;
import '../clients/clients_store.dart' show clientsStore;
import '../../core/widgets/app_refresh.dart';
import '../../core/names.dart';
import '../invoices/invoice_edit_history_screen.dart'
    show openInvoiceEditHistory;
import '../invoices/invoice_view_screen.dart' show openInvoiceView;
import '../invoices/invoice_view_store.dart' show invoiceViewStore;
import '../session/session_store.dart';

/// Checkout (`app/pr/checkout/page.tsx`, Checkout V2) at its mobile
/// breakpoint: billing context, combined estimate, one card per ledger,
/// then the payment (or clinic dispense) command center, stacked.
class CheckoutScreen extends ConsumerWidget {
  const CheckoutScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final itemCount = s.items.length;

    return ColoredBox(
      // bg-slate-50, as the web checkout page.
      color: AppColors.slate50,
      child: Column(
        children: [
          PageHeader(
            title: switch (s.editing) {
              null => 'Checkout',
              final e when e.locked => 'Invoice #${e.number}',
              final e when e.draft => 'Edit Draft',
              _ => 'Edit Invoice',
            },
            showBack: pushed,
            actions: [
              if (s.editing case final e? when e.locked)
                IconButton(
                  tooltip: 'View Invoice',
                  onPressed: () =>
                      openInvoiceView(context, e.invoiceId, number: e.number),
                  icon: const Icon(
                    LucideIcons.fileText,
                    size: 20,
                    color: AppColors.slate700,
                  ),
                ),
              if (itemCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.bgSelected,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$itemCount item${itemCount == 1 ? '' : 's'}',
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
            ],
          ),
          Expanded(
            // The page scrolls behind the pinned pay bar.
            child: PinnedBarLayout(
              background: AppColors.slate50,
              bar: s.editing?.locked ?? false
                  ? _LockedBar(s.editing!)
                  : const _PayBar(),
              body: Builder(
                builder: (inner) => AppRefresh(
                  onRefresh:
                      !s.seeded &&
                          s.appointment == null &&
                          s.editing == null &&
                          ref.read(checkoutApiProvider) != null
                      ? ref.read(checkoutStore.notifier).reloadSetup
                      : mockRefresh,
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      20,
                      16,
                      pinnedBarInset(inner, 32),
                    ),
                    children: [
                      if (s.editing case final e? when e.locked) ...[
                        _LockedNotice(e),
                        const SizedBox(height: 16),
                      ],
                      // Read-only until Edit Invoice: greyed out, and taps
                      // don't reach the fields.
                      for (final w in <Widget>[
                        StepHeader(
                          step: 1,
                          title: s.isClinic
                              ? 'Workshop Use'
                              : 'Visit & Customer',
                          subtitle: s.isClinic
                              ? 'Internal use, recorded against the workshop'
                              : 'Who is this bill for?',
                        ),
                        const _BillingContextCard(),
                        const SizedBox(height: 32),
                        StepHeader(
                          step: 2,
                          title: 'Items',
                          subtitle: 'Parts and labour, by billing entity',
                        ),
                        if (!s.isClinic) ...[
                          const CombinedEstimateBanner(),
                          const SizedBox(height: 20),
                        ],
                        if (s.ledgers.isEmpty &&
                            (s.setupLoading || s.setupError != null)) ...[
                          _SetupNotice(s),
                          const SizedBox(height: 24),
                        ],
                        for (final l in s.ledgers) ...[
                          LedgerCard(ledger: l),
                          const SizedBox(height: 24),
                        ],
                        const SizedBox(height: 8),
                        StepHeader(
                          step: 3,
                          title: s.isClinic ? 'Record' : 'Payment',
                          subtitle: s.isClinic
                              ? 'Take the items out of stock'
                              : 'Discount, dues, credit and how they pay',
                        ),
                        if (s.isClinic)
                          const ClinicDispenseCommandCenter()
                        else
                          const PaymentCommandCenter(),
                      ])
                        IgnorePointer(
                          ignoring: s.editing?.locked ?? false,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            opacity: s.editing?.locked ?? false ? 0.55 : 1,
                            child: w,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sticky bottom bar: what to collect and the main action, always in
/// reach on a long page.
class _PayBar extends ConsumerWidget {
  const _PayBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final visible = s.items.isNotEmpty || s.pastDueTotal > 0;
    final clinic = s.isClinic;

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      // Hidden, it still holds the phone's navigation-bar space, so the
      // page's last card ends above the buttons (opened as a page).
      child: !visible
          ? SizedBox(
              width: double.infinity,
              height: MediaQuery.paddingOf(context).bottom,
            )
          : Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F172B).withValues(alpha: 0.12),
                    blurRadius: 24,
                    offset: const Offset(0, -6),
                  ),
                ],
              ),
              // The white bar runs behind the phone's navigation buttons;
              // its contents stay above them.
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            clinic
                                ? 'WORKSHOP USE VALUE'
                                : s.editingFinalized
                                ? 'TO COLLECT NOW'
                                : 'TO COLLECT',
                            style: AppText.xs.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: AppColors.slate500,
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              formatAmount(
                                clinic ? s.itemsTotal : s.grandTotal,
                              ),
                              style: AppText.xl.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.slate900,
                              ),
                            ),
                          ),
                          if (!clinic && s.totalDue > 0)
                            Text(
                              '${formatAmount(s.totalDue)} left as due',
                              style: AppText.xs.copyWith(
                                color: AppColors.amber600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 190,
                      child: AppButton.positive(
                        label: clinic && s.editing == null
                            ? 'Record Usage'
                            : (s.generating
                                  ? 'Saving...'
                                  : s.editingFinalized || clinic
                                  ? 'Update Invoice'
                                  : 'Generate Invoice'),
                        icon: clinic
                            ? LucideIcons.fileInput
                            : LucideIcons.fileText,
                        size: AppButtonSize.cta,
                        expand: true,
                        onPressed: clinic && s.editing == null
                            ? (s.generating || s.items.isEmpty
                                  ? null
                                  : () => recordDispense(context, ref))
                            : (s.canGenerate
                                  ? () => generateInvoice(
                                      context,
                                      ref,
                                      draft: false,
                                    )
                                  : null),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// `BillingContextCard.tsx`.
class _BillingContextCard extends ConsumerWidget {
  const _BillingContextCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final clinic = s.isClinic;

    return CheckoutCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.appointment case final a?) ...[
            _AppointmentBanner(appointment: a),
            const SizedBox(height: 16),
          ],
          if (s.editing case final e? when !e.locked) ...[
            EditInvoiceBanner(editing: e),
            const SizedBox(height: 16),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FieldLabel(clinic ? 'Date of Use' : 'Visit Date'),
                    BoxButton(
                      text: DateFormat('dd MMM yyyy').format(s.visitDate),
                      icon: LucideIcons.calendar,
                      trailing: null,
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: s.visitDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now(),
                        );
                        if (d == null) return;
                        final v = s.visitDate;
                        store.setVisitDate(
                          DateTime(d.year, d.month, d.day, v.hour, v.minute),
                        );
                      },
                    ),
                  ],
                ),
              ),
              if (!clinic) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FieldLabel('Start Time'),
                      BoxButton(
                        text: DateFormat('hh:mm a').format(s.visitDate),
                        icon: LucideIcons.clock,
                        trailing: null,
                        onTap: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(s.visitDate),
                          );
                          if (t == null) return;
                          final v = s.visitDate;
                          store.setVisitDate(
                            DateTime(v.year, v.month, v.day, t.hour, t.minute),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (!clinic) ...[
            const SizedBox(height: 16),
            const FieldLabel('Communication Channel'),
            BoxButton(
              text: s.channel,
              white: true,
              onTap: () async {
                final v = await showAppPicker<String>(
                  context,
                  title: 'Communication Channel',
                  selected: s.channel,
                  options: [
                    for (final c
                        in ref.read(checkoutSeedProvider)?.channels ?? channels)
                      DropOption(c, c),
                  ],
                );
                if (v != null) store.setChannel(v.value);
              },
            ),
          ],
          // An appointment is billed to its client: no clinic mode.
          if (!s.fromAppointment) ...[
            const SizedBox(height: 16),
            _ModeToggle(
              mode: s.billingMode,
              onChanged: (m) => _requestMode(context, ref, m),
            ),
          ],
          if (clinic) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.blue50.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.blue200),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    LucideIcons.building2,
                    size: 16,
                    color: AppColors.blue700,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Workshop use: the items below are taken out of stock '
                      'for the workshop; no customer invoice or payment '
                      'is generated.',
                      style: AppText.xs.copyWith(color: AppColors.slate600),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 24),
            const _ClientSection(),
            const SizedBox(height: 24),
            const Divider(height: 1, color: AppColors.slate100),
          ],
          const SizedBox(height: 20),
          FieldLabel(clinic ? 'Internal Notes' : 'Comment / Notes'),
          TextFormField(
            key: ValueKey('notes-${s.formId}'),
            initialValue: s.notes,
            onChanged: store.setNotes,
            minLines: 4,
            maxLines: 8,
            style: AppText.sm.copyWith(color: AppColors.slate700),
            decoration: InputDecoration(
              hintText: clinic
                  ? 'Add internal notes about this usage...'
                  : 'Add any notes about this visit...',
              hintStyle: AppText.sm.copyWith(color: AppColors.slate400),
              filled: true,
              fillColor: AppColors.slate50,
              contentPadding: const EdgeInsets.all(16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.slate200),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.slate200),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.blue500),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Switching mode clears the cart, so confirm first when it has items.
  Future<void> _requestMode(
    BuildContext context,
    WidgetRef ref,
    BillingMode m,
  ) async {
    final store = ref.read(checkoutStore.notifier);
    if (ref.read(checkoutStore).items.isEmpty) {
      store.setBillingMode(m);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Switch bill type?'),
        content: const Text(
          'Switching between Customer Bill and Workshop Use will clear the items and '
          'checkout selections already added.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (ok == true) store.setBillingMode(m);
  }
}

/// Which appointment is being billed, whether its data is still loading,
/// and the way out to a plain checkout.
class _AppointmentBanner extends ConsumerWidget {
  const _AppointmentBanner({required this.appointment});

  final CheckoutAppointment appointment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = appointment;
    final store = ref.read(checkoutStore.notifier);
    final error = a.error;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: error != null ? AppColors.red50 : AppColors.blue50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: error != null
              ? AppColors.red500.withValues(alpha: 0.3)
              : AppColors.blue200,
        ),
      ),
      child: Row(
        children: [
          Icon(
            error != null ? LucideIcons.circleAlert : LucideIcons.calendarCheck,
            size: 18,
            color: error != null ? AppColors.red600 : AppColors.blue700,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.bookingCode.isEmpty
                      ? 'Appointment checkout'
                      : 'Appointment #${a.bookingCode}',
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  error ??
                      (a.loading
                          ? 'Loading billing details...'
                          : 'Customer, vehicle and services from the job'),
                  style: AppText.xs.copyWith(
                    color: error != null
                        ? AppColors.red600
                        : AppColors.slate600,
                  ),
                ),
                if (a.loading) ...[
                  const SizedBox(height: 8),
                  const LinearProgressIndicator(minHeight: 2),
                ],
              ],
            ),
          ),
          if (error != null)
            TextButton(
              onPressed: () => store.loadAppointment(a.eventId),
              child: const Text('Retry'),
            ),
          IconButton(
            tooltip: 'Start a new checkout',
            onPressed: store.exitAppointment,
            icon: const Icon(
              LucideIcons.x,
              size: 18,
              color: AppColors.slate500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Client / Clinic pill toggle (`rounded-full bg-slate-100 p-1`).
class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onChanged});

  final BillingMode mode;
  final ValueChanged<BillingMode> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(BillingMode m, IconData icon, String label) {
      final on = m == mode;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(m),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 32,
            decoration: BoxDecoration(
              color: on ? AppColors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: on
                    ? AppColors.slate200.withValues(alpha: 0.5)
                    : Colors.transparent,
              ),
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
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: on ? AppColors.slate900 : AppColors.slate600,
                ),
                const SizedBox(width: 6),
                // "Customer Bill" / "Workshop Use" shrink a touch on
                // narrow phones rather than spill out of the pill.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: AppText.xs.copyWith(
                        fontWeight: FontWeight.w700,
                        color: on ? AppColors.slate900 : AppColors.slate600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.slate100,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        children: [
          seg(BillingMode.client, LucideIcons.user, 'Customer Bill'),
          seg(BillingMode.clinic, LucideIcons.building2, 'Workshop Use'),
        ],
      ),
    );
  }
}

/// Client picker, past dues and the patient gallery.
class _ClientSection extends ConsumerWidget {
  const _ClientSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final c = s.customer;
    // An appointment's client is fixed.
    final locked = s.fromAppointment;
    final label = AppText.xs.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.1,
      color: AppColors.slate500,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('CUSTOMER', style: label)),
            if (!locked)
              GhostAddButton(
                label: 'New Customer',
                onTap: () async {
                  if (ref.read(checkoutSeedProvider)?.newCustomer
                      case final add?) {
                    final id = await add(context, ref);
                    if (id != null) {
                      ref.read(checkoutStore.notifier).adopt(id);
                    }
                    return;
                  }
                  final id = await openClientForm(context, ref);
                  if (id == null) return;
                  final made = ref.read(clientsStore).byId(id);
                  if (made == null) return;
                  ref
                      .read(checkoutStore.notifier)
                      .addCustomer(
                        Customer(
                          id: '$id',
                          name: made.name,
                          phone: '${made.countryCode} ${made.phone}',
                          email: made.email,
                        ),
                      );
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Material(
          color: AppColors.slate50,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.slate200),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: locked ? null : () => openClientSheet(context, ref),
            child: SizedBox(
              height: 58,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: c?.name ?? 'Walk-in Customer',
                          style: AppText.base.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.slate900,
                          ),
                          children: [
                            if (c != null)
                              TextSpan(
                                text: '   ${c.phoneDisplay}',
                                style: AppText.sm.copyWith(
                                  color: AppColors.slate500,
                                ),
                              ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (c != null && !locked)
                      InkWell(
                        onTap: () => store.selectCustomer(anonymousId),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            LucideIcons.x,
                            size: 16,
                            color: AppColors.slate400,
                          ),
                        ),
                      ),
                    if (!locked) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        LucideIcons.chevronsUpDown,
                        size: 16,
                        color: AppColors.slate400,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (c != null && c.due > 0) ...[
          const SizedBox(height: 12),
          Material(
            color: AppColors.slate50,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.slate200),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => openPastDuesSheet(context, ref),
              child: SizedBox(
                height: 58,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      LucideIcons.receiptText,
                      size: 20,
                      color: AppColors.slate700,
                    ),
                    const SizedBox(width: 10),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Clear past dues',
                          style: AppText.sm.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.slate900,
                          ),
                        ),
                        Text(
                          formatAmount(c.due),
                          style: AppText.xs.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.red500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF1F3F9),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${c.dueInvoices.length}',
                        style: AppText.xs.copyWith(
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF2F3349),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (c != null && c.labRequests.isNotEmpty) ...[
          const SizedBox(height: 12),
          // Same tile as "Clear past dues" (`bg-slate-50 border-slate-200
          // rounded-[16px]`, slate icon, #F1F3F9 count badge).
          Material(
            color: AppColors.slate50,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.slate200),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => openLabRequestsSheet(context, ref),
              child: SizedBox(
                height: 58,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      LucideIcons.fileText,
                      size: 20,
                      color: AppColors.slate700,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Lab Requests',
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.slate900,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      height: 24,
                      constraints: const BoxConstraints(minWidth: 24),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F3F9),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        s.appliedLabIds.isEmpty
                            ? '${c.labRequests.length}'
                            : '${s.appliedLabIds.length}/${c.labRequests.length}',
                        style: AppText.xs.copyWith(
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF2F3349),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (c != null) ...[
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  'VEHICLE — SELECT THE ONE BEING BILLED',
                  style: label.copyWith(fontSize: 10, letterSpacing: 0.5),
                ),
              ),
              GhostAddButton(
                label: 'New Vehicle',
                onTap: () => _addPet(context, ref, c),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (c.pets.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.slate50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Text(
                'No vehicles on file for this customer.',
                style: AppText.sm.copyWith(color: AppColors.slate500),
              ),
            )
          else ...[
            if (s.petId == null)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7E6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.car,
                      size: 14,
                      color: AppColors.amber600,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Select the vehicle this bill is for',
                        style: AppText.xs.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.amber600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (c.pets.length <= _petCardLimit)
              for (final p in c.pets) ...[
                _PetCard(
                  pet: p,
                  selected: s.petId == p.id,
                  onTap: () => store.togglePet(p.id),
                ),
                const SizedBox(height: 10),
              ]
            // Many pets (some clients have 20+): one row that opens a
            // searchable list instead of a long stack of cards.
            else if (c.pets.where((p) => p.id == s.petId).firstOrNull
                case final picked?)
              _PetCard(
                pet: picked,
                selected: true,
                onTap: () => openPetSheet(context, ref, c.pets),
              )
            else
              _PetSelectRow(
                count: c.pets.length,
                onTap: () => openPetSheet(context, ref, c.pets),
              ),
          ],
        ],
      ],
    );
  }
}

/// "New Pet": the clients' Add Pet form, then the new pet joins the
/// gallery, selected.
Future<void> _addPet(BuildContext context, WidgetRef ref, Customer c) async {
  if (ref.read(checkoutSeedProvider)?.newVehicle case final add?) {
    final id = await add(context, ref, c.id);
    if (id != null) ref.read(checkoutStore.notifier).adopt(c.id, vehicleId: id);
    return;
  }
  final clientId = int.tryParse(c.id);
  if (clientId == null) return;
  // Signed in, every checkout client comes from the server, whether or
  // not the Clients list has loaded them. Offline, the sample checkout
  // clients aren't real: a pet added "for" one would land on whoever has
  // that id.
  final real =
      ref.read(clientsStore).remote ||
      ref.read(checkoutStore).fromAppointment ||
      ref.read(clientsStore).byId(clientId) != null;
  if (!real) {
    checkoutNotReady(context, 'New pet for this sample client');
    return;
  }
  await openPetForm(context, ref, clientId, ownerName: c.name);
  final client = ref.read(clientsStore).byId(clientId);
  if (client == null) return;
  ref.read(checkoutStore.notifier).syncPets(c.id, [
    for (final p in client.pets)
      if (!p.deceased)
        Pet(p.id, p.name, titleName(p.breed), p.dobKnown ? p.age : ''),
  ]);
}

/// Up to this many pets show as cards; more open a searchable sheet.
const _petCardLimit = 3;

/// "Select Pet" for a client with many pets (styled like the client
/// field above).
class _PetSelectRow extends StatelessWidget {
  const _PetSelectRow({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: AppColors.slate200),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 58,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              const Icon(LucideIcons.car, size: 18, color: AppColors.slate500),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Select Vehicle',
                  style: AppText.base.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.slate900,
                  ),
                ),
              ),
              Text(
                '$count vehicles',
                style: AppText.sm.copyWith(color: AppColors.slate500),
              ),
              const SizedBox(width: 6),
              const Icon(
                LucideIcons.chevronDown,
                size: 18,
                color: AppColors.slate400,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PetCard extends StatelessWidget {
  const _PetCard({
    required this.pet,
    required this.selected,
    required this.onTap,
  });

  final Pet pet;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      pet.breed,
      pet.age,
    ].where((x) => x.isNotEmpty).join(' · ');
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFF2F4FF) : AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? AppColors.primary : AppColors.slate200,
          width: selected ? 2 : 1,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(selected ? 11 : 12),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary : AppColors.slate100,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    LucideIcons.car,
                    size: 22,
                    color: selected ? AppColors.white : AppColors.slate500,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pet.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.base.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.slate900,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.sm.copyWith(color: AppColors.slate500),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary : AppColors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? AppColors.primary : AppColors.slate300,
                      width: 2,
                    ),
                  ),
                  child: selected
                      ? const Icon(
                          LucideIcons.check,
                          size: 15,
                          color: AppColors.white,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the billing entities go while they load, or why they didn't.
class _SetupNotice extends ConsumerWidget {
  const _SetupNotice(this.s);

  final CheckoutState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = s.setupError;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.slate200),
      ),
      child: error == null
          ? Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Text(
                  'Loading billing entities…',
                  style: AppText.sm.copyWith(color: AppColors.slate500),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  error,
                  style: AppText.sm.copyWith(color: AppColors.red600),
                ),
                const SizedBox(height: 12),
                AppButton.negative(
                  label: 'Retry',
                  icon: LucideIcons.refreshCw,
                  size: AppButtonSize.small,
                  onPressed: ref.read(checkoutStore.notifier).reloadSetup,
                ),
              ],
            ),
    );
  }
}

/// Whether the invoice being viewed may be edited, its edit history, and
/// why not (from the invoice view's rules).
({bool canEdit, bool history, String note}) _editRules(
  WidgetRef ref,
  InvoiceEditing e,
) {
  final inv = ref.watch(invoiceViewStore(e.invoiceId)).invoice;
  final allowed = ref.watch(
    sessionStore.select(
      (s) => s.can('invoices.edit') || s.can('clients.receipts.edit'),
    ),
  );
  if (inv == null) return (canEdit: false, history: false, note: '');
  if (inv.nullified) {
    return (
      canEdit: false,
      history: inv.hasEditHistory,
      note: 'This invoice is nullified.',
    );
  }
  if (!allowed) {
    return (
      canEdit: false,
      history: inv.hasEditHistory,
      note: 'You don\'t have permission to edit invoices.',
    );
  }
  return (
    canEdit: !inv.readOnly && inv.flowCanEdit,
    history: inv.hasEditHistory,
    note: inv.editNote,
  );
}

/// Above the greyed-out form: whose invoice this is and how to change it.
class _LockedNotice extends ConsumerWidget {
  const _LockedNotice(this.e);

  final InvoiceEditing e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = _editRules(ref, e);
    final text = e.loading
        ? 'Loading invoice…'
        : rules.canEdit
        ? 'View only. Tap Edit Invoice to change items, discount or '
              'payment.'
        : (rules.note.isEmpty ? 'View only.' : rules.note);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.lock, size: 18, color: AppColors.slate500),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.draft ? 'Draft #${e.number}' : 'Invoice #${e.number}',
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: AppText.xs.copyWith(color: AppColors.slate500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The bottom bar while the invoice is greyed out: View Edit History on
/// the left, Edit Invoice on the right (either alone takes the width).
class _LockedBar extends ConsumerWidget {
  const _LockedBar(this.e);

  final InvoiceEditing e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = _editRules(ref, e);
    if (e.loading || (!rules.canEdit && !rules.history)) {
      return SizedBox(height: MediaQuery.paddingOf(context).bottom);
    }
    return PinnedActionBar(
      child: Row(
        children: [
          if (rules.history)
            Expanded(
              child: AppButton.negative(
                label: 'View Edit History',
                icon: LucideIcons.history,
                expand: true,
                onPressed: () => openInvoiceEditHistory(
                  context,
                  e.invoiceId,
                  number: e.number,
                ),
              ),
            ),
          if (rules.history && rules.canEdit) const SizedBox(width: 12),
          if (rules.canEdit)
            Expanded(
              child: AppButton.positive(
                label: e.draft ? 'Edit Draft' : 'Edit Invoice',
                icon: LucideIcons.pencil,
                expand: true,
                onPressed: ref.read(checkoutStore.notifier).unlockEdit,
              ),
            ),
        ],
      ),
    );
  }
}
