import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../calendar/calendar_store.dart' show calendarStore;
import '../invoices/invoices_screen.dart' show returnToInvoices;
import '../invoices/invoices_store.dart' show invoicesStore;
import 'checkout_sheets.dart';
import 'checkout_store.dart';
import 'checkout_widgets.dart';
import 'invoice_edit.dart';

IconData _modeIcon(String label) {
  final l = label.toLowerCase();
  if (l.contains('upi') || l.contains('qr')) return LucideIcons.qrCode;
  if (l.contains('card') || l.contains('pos')) return LucideIcons.creditCard;
  if (l.contains('cheque')) return LucideIcons.fileText;
  if (l.contains('bank') || l.contains('neft') || l.contains('transfer')) {
    return LucideIcons.landmark;
  }
  return LucideIcons.banknote;
}

String _bothLabel(int n) => n == 2 ? 'Both' : 'All';

/// `CombinedEstimateBanner.tsx`.
class CombinedEstimateBanner extends ConsumerWidget {
  const CombinedEstimateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final names = s.ledgers.map((l) => l.name).join(' & ');
    final disabled = s.items.isEmpty;
    const blue = Color(0xFF0057B7);

    return Container(
      padding: const EdgeInsets.all(16),
      // bg-slate-100 border-slate-300 rounded-xl shadow-sm.
      decoration: raisedDecoration(
        color: Tone.wash,
        radius: 12,
        border: Tone.line,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Tone.hairline,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(LucideIcons.printer, size: 24, color: blue),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Combined Estimate',
                      style: AppText.base.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Tone.ink,
                      ),
                    ),
                    Text(
                      'Print $names and grand total in one document.',
                      style: AppText.sm.copyWith(color: Tone.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Material(
            color: disabled ? Tone.hairline : blue,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: disabled ? null : () => openEstimateSheet(context, null),
              child: SizedBox(
                height: AppSize.buttonCta,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.printer,
                      size: 16,
                      color: disabled ? Tone.faint : AppColors.white,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Print Combined',
                      style: AppText.buttonPositive.copyWith(
                        color: disabled ? Tone.faint : AppColors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `PaymentCommandCenter.tsx`, every section of the create flow.
class PaymentCommandCenter extends ConsumerWidget {
  const PaymentCommandCenter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final payments = s.payments;

    return CheckoutCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlossyHeader(
            colors: const [AppColors.blue700, AppColors.indigo900],
            padding: const EdgeInsets.all(22),
            child: _TotalHeader(
              icon: LucideIcons.receiptText,
              title: 'Payment Command Center',
              caption: s.editingFinalized
                  ? 'TO COLLECT NOW'
                  : 'GRAND TOTAL (TO PAY)',
              amount: s.grandTotal,
              chips: [
                if (s.itemsTotal > 0) 'Items ${formatAmount(s.itemsTotal)}',
                if (s.overallDiscount > 0)
                  'Discount −${formatAmount(s.discountShares.values.fold(0.0, (a, b) => a + b))}',
                if (s.pastDueTotal > 0)
                  'Past dues +${formatAmount(s.pastDueTotal)}',
                if (s.totalDue > 0) 'Due ${formatAmount(s.totalDue)}',
                if (s.advanceTotal > 0)
                  'Advance −${formatAmount(s.advanceTotal)}',
                if (s.editingFinalized && s.editing!.paidTotal > 0)
                  'Paid earlier −${formatAmount(s.editing!.paidTotal)}',
              ],
            ),
          ),
          AbsorbPointer(
            absorbing: s.generating,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _OverallDiscount(),
                  const SizedBox(height: 22),
                  const _OverallDue(),
                  if (s.pastDueTotal > 0) ...[
                    const SizedBox(height: 22),
                    const _AppliedPastDues(),
                  ],
                  if (s.showFurrCrew && !s.editingFinalized) ...[
                    const SizedBox(height: 22),
                    const _FurrCrewCard(),
                  ],
                  if (s.fullyCoveredByCredit) ...[
                    const SizedBox(height: 16),
                    _Notice(
                      icon: LucideIcons.circleCheck,
                      text: s.totalDue > 0.005
                          ? 'Payment covered by Advance / Credit; '
                                '${formatAmount(s.totalDue)} remains due.'
                          : 'Fully settled with Advance / Credit',
                    ),
                  ],
                  if (s.canApplyAdvance &&
                      s.toPayNow + s.appliedAdvance > 0) ...[
                    const SizedBox(height: 22),
                    const _AdvanceCard(),
                  ],
                  const SizedBox(height: 22),
                  if (payments.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Tone.strip,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Tone.hairline),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.wallet,
                            size: 18,
                            color: Tone.faint,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Add items or past dues to collect payment.',
                              style: AppText.xs.copyWith(color: Tone.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (final p in payments) ...[
                    _LedgerPaymentCard(calc: p),
                    const SizedBox(height: 14),
                  ],
                  const SizedBox(height: 4),
                  const Divider(height: 1, color: Tone.wash),
                  InkWell(
                    onTap: store.toggleBreakdown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'BREAKDOWN',
                              style: AppText.xs.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: Tone.faint,
                              ),
                            ),
                          ),
                          Icon(
                            s.breakdownOpen
                                ? LucideIcons.chevronUp
                                : LucideIcons.chevronDown,
                            size: 14,
                            color: Tone.faint,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (s.breakdownOpen)
                    for (final p in payments)
                      _Breakdown(p, showName: payments.length > 1),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Generate (or save a draft). Prices above MRP ask first, like the web's
/// `PriceAboveMrpWarningDialog`.
Future<void> generateInvoice(
  BuildContext context,
  WidgetRef ref, {
  required bool draft,
}) async {
  final s = ref.read(checkoutStore);
  final above = s.aboveMrpItems;
  if (!draft && above.isNotEmpty) {
    final go = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Price above MRP'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('These items are priced above their MRP:'),
            const SizedBox(height: 10),
            for (final i in above)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• ${i.name}: ${formatAmount(i.rate)} '
                  '(MRP ${formatAmount(i.mrp)})',
                  style: AppText.sm.copyWith(color: AppColors.amber600),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Review'),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (go != true) return;
  }
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  if (ref.read(checkoutStore).editing != null) {
    await saveInvoiceEdit(context, ref, draft: draft);
    return;
  }
  final res = await ref.read(checkoutStore.notifier).generate(draft: draft);
  if (res.error case final err?) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(err)));
    return;
  }
  // On the app's own records: say so and start a fresh bill.
  if (ref.read(checkoutSeedProvider) != null) {
    final no = ref.read(checkoutStore.notifier).lastInvoiceNo;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            draft
                ? '${no ?? 'Bill'} saved as draft'
                : 'Invoice ${no ?? ''} generated'.replaceAll('  ', ' '),
          ),
        ),
      );
    // The new invoice tops the Invoices list, as on the web.
    ref.invalidate(invoicesStore);
    if (context.mounted) returnToInvoices(context);
    return;
  }
  // The visit is now checked out; the new invoice tops the list.
  unawaited(ref.read(calendarStore.notifier).refresh());
  ref.invalidate(invoicesStore);
  if (context.mounted) returnToInvoices(context);
}

class _TotalHeader extends StatelessWidget {
  const _TotalHeader({
    required this.icon,
    required this.title,
    required this.caption,
    required this.amount,
    this.note,
    this.chips = const [],
  });

  final IconData icon;
  final String title;
  final String caption;
  final double amount;
  final String? note;
  final List<String> chips;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: AppColors.blue200),
            const SizedBox(width: 8),
            Text(
              title.toUpperCase(),
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppColors.blue200,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          caption,
          style: AppText.xs.copyWith(
            fontWeight: FontWeight.w500,
            color: AppColors.blue200.withValues(alpha: 0.8),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatAmount(amount),
            style: AppText.xxl.copyWith(
              fontSize: 38,
              height: 1.15,
              fontWeight: FontWeight.w800,
              color: AppColors.white,
            ),
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: 6),
          Text(
            note!,
            style: AppText.xs.copyWith(color: const Color(0xFFDBEAFE)),
          ),
        ],
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in chips)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: AppColors.white.withValues(alpha: 0.18),
                    ),
                  ),
                  child: Text(
                    c,
                    style: AppText.xs.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.white,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

// ── Overall discount ──────────────────────────────────────

class _OverallDiscount extends ConsumerWidget {
  const _OverallDiscount();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final custom = s.discountTarget == targetCustom;
    final both = _bothLabel(s.ledgers.length);
    final shares = s.discountShares;
    final multi = s.ledgers.length > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Overall Discount'),
        NumberBox(
          fieldId: 'od-${s.formId}-${s.rev}-${custom ? s.overallDiscount : ''}',
          value: s.overallDiscount,
          enabled: !custom,
          toggleLabel: s.overallDiscountType == DiscountType.fixed ? '₹' : '%',
          onToggle: () =>
              showWarning(context, store.toggleOverallDiscountType()),
          onChanged: (v) => showWarning(context, store.setOverallDiscount(v)),
        ),
        if (multi) ...[
          const SizedBox(height: 8),
          BoxButton(
            text: switch (s.discountTarget) {
              targetSplit => 'Apply to $both',
              targetCustom => 'Set discount on $both',
              _ => s.targetLabel(s.discountTarget, both: both),
            },
            icon: LucideIcons.target,
            white: true,
            onTap: () async {
              final v = await pickOption(
                context,
                title: 'Apply discount to',
                selected: s.discountTarget,
                options: [
                  (
                    targetSplit,
                    'Apply to $both',
                    'Equally distributed for multiple entities',
                    true,
                  ),
                  (
                    targetCustom,
                    'Set discount on $both',
                    'Enter a separate amount for each entity',
                    true,
                  ),
                  for (final l in s.ledgers)
                    (
                      '${l.id}',
                      'Apply to ${l.name}',
                      s.subtotalOf(l) == 0
                          ? 'No items in this entity'
                          : 'Payable ${formatAmount(s.subtotalOf(l))}',
                      s.subtotalOf(l) > 0,
                    ),
                ],
              );
              if (v != null && context.mounted) {
                showWarning(context, store.setDiscountTarget(v));
              }
            },
          ),
        ],
        if (s.discountTarget == targetSplit && s.overallDiscount > 0 && multi)
          const _Hint('Equally distributed for multiple entities'),
        if (!custom && s.overallDiscount > 0 && multi)
          _SharePreview(
            shares: {
              for (final l in s.ledgers)
                if (shares[l.id]! > 0) l.name: shares[l.id]!,
            },
            sign: '−',
          ),
        if (custom && multi)
          _SplitPanel(
            title: 'Entities',
            total: s.overallDiscount,
            rows: [
              for (final l in s.ledgers)
                _SplitRow(
                  ledger: l,
                  tint: AppColors.green600,
                  tintBg: AppColors.green50,
                  max: s.subtotalOf(l),
                  value: s.customDiscount[l.id] ?? 0,
                  fieldId: 'cd-${l.id}-${s.formId}-${s.rev}',
                  onChanged: (v) =>
                      showWarning(context, store.setCustomDiscount(l.id, v)),
                ),
            ],
          ),
      ],
    );
  }
}

// ── Overall due ───────────────────────────────────────────

class _OverallDue extends ConsumerWidget {
  const _OverallDue();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final enabled = s.hasClient && !s.paymentLocked;
    final custom = s.dueTarget == targetCustom;
    final both = _bothLabel(s.ledgers.length);
    final multi = s.ledgers.length > 1;
    final totals = s.totals;
    final shares = s.dueShares;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Overall Due'),
        NumberBox(
          fieldId:
              'due-${s.formId}-${s.rev}-${custom ? s.overallDue : ''}-${s.customerId}',
          value: s.overallDue,
          enabled: enabled && !(custom && multi),
          toggleLabel: '₹',
          onToggle: null,
          onChanged: (v) => showWarning(context, store.setOverallDue(v)),
        ),
        if (!s.hasClient)
          const _Hint('Select a customer to leave part of the bill as due.'),
        if (multi) ...[
          const SizedBox(height: 8),
          BoxButton(
            text: s.dueTarget == targetSplit || custom
                ? 'Set Due on $both'
                : s.targetLabel(s.dueTarget, both: both),
            icon: LucideIcons.target,
            white: true,
            onTap: !enabled
                ? null
                : () async {
                    final v = await pickOption(
                      context,
                      title: 'Set due on',
                      selected: s.dueTarget == targetSplit
                          ? targetCustom
                          : s.dueTarget,
                      options: [
                        (
                          targetCustom,
                          'Set Due on $both',
                          'Enter the due for each entity',
                          true,
                        ),
                        for (final l in s.ledgers)
                          (
                            '${l.id}',
                            'Apply to ${l.name}',
                            s.subtotalOf(l) == 0
                                ? 'No items in this entity'
                                : 'Total ${formatAmount(totals[l.id]!)}',
                            s.subtotalOf(l) > 0,
                          ),
                      ],
                    );
                    if (v != null && context.mounted) {
                      showWarning(context, store.setDueTarget(v));
                    }
                  },
          ),
        ],
        if (s.dueTarget == targetSplit && s.overallDue > 0 && multi) ...[
          const _Hint('Equally distributed for multiple entities'),
          _SharePreview(
            shares: {
              for (final l in s.ledgers)
                if (shares[l.id]! > 0) l.name: shares[l.id]!,
            },
          ),
        ],
        if (custom && multi && s.hasClient)
          _SplitPanel(
            title: 'Entities',
            total: s.overallDue,
            rows: [
              for (final l in s.ledgers)
                _SplitRow(
                  ledger: l,
                  tint: AppColors.blue600,
                  tintBg: AppColors.blue50,
                  max: totals[l.id]!,
                  value: s.dueSplits[l.id] ?? 0,
                  fieldId: 'ds-${l.id}-${s.formId}-${s.rev}',
                  onChanged: (v) =>
                      showWarning(context, store.setDueSplit(l.id, v)),
                ),
            ],
          ),
      ],
    );
  }
}

// ── Applied past dues ─────────────────────────────────────

class _AppliedPastDues extends ConsumerWidget {
  const _AppliedPastDues();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final shares = s.pastDueShares;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: FieldLabel('Applied Past Dues')),
            InkWell(
              onTap: () => openPastDuesSheet(context, ref),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'Edit',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.blue600,
                  ),
                ),
              ),
            ),
          ],
        ),
        _SplitPanel(
          title: 'Entities',
          total: s.pastDueTotal,
          rows: [
            for (final l in s.ledgers)
              _SplitRow(
                ledger: l,
                tint: const Color(0xFFEA580C),
                tintBg: const Color(0xFFFFF7ED),
                max: null,
                value: shares[l.id]!,
                fieldId: 'pd-${l.id}',
                readOnly: true,
                onChanged: (_) {},
              ),
          ],
        ),
      ],
    );
  }
}

// ── FurrCrew ──────────────────────────────────────────────

class _FurrCrewCard extends ConsumerWidget {
  const _FurrCrewCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final prepaid = s.prepaidAvailable;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: raisedDecoration(
        color: const Color(0xFFF0F5FF),
        border: const Color(0xFFD0E2FF),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.blue600,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.blue600.withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(
                  LucideIcons.smartphone,
                  size: 20,
                  color: AppColors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FURRCREW PAYMENT',
                      style: AppText.xs.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: Tone.ink,
                      ),
                    ),
                    Text(
                      'Common payment across both ledgers',
                      style: AppText.xs.copyWith(
                        fontSize: 10,
                        color: Tone.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (prepaid > 0 && s.prepaidApplied && s.prepaidToApply > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFDBEAFE)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pre-paid in FurrCrew app · '
                          '${formatAmount(s.prepaidToApply)}',
                          style: AppText.xs.copyWith(
                            fontWeight: FontWeight.w700,
                            color: Tone.ink,
                          ),
                        ),
                        Text(
                          'FC-PRE-48217',
                          style: AppText.xs.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Tone.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.emerald50,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: const Color(0xFFD0FAE5)),
                    ),
                    child: Text(
                      'APPLIED',
                      style: AppText.xs.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.emerald600,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Remove prepaid',
                    onPressed: s.paymentLocked
                        ? null
                        : () => store.setPrepaidApplied(false),
                    icon: const Icon(
                      LucideIcons.x,
                      size: 16,
                      color: Tone.faint,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (prepaid > 0 && !s.prepaidApplied)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => store.setPrepaidApplied(true),
                icon: const Icon(LucideIcons.refreshCcw, size: 14),
                label: const Text('Re-Apply Prepaid Amount'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.blue600,
                  textStyle: AppText.xs.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          const SizedBox(height: 12),
          switch (s.furrcrewStatus) {
            FurrCrewStatus.idle => AppButton.positive(
              label:
                  'Initiate FurrCrew Payment for ${formatAmount(s.toPayNow)}',
              expand: true,
              onPressed: s.toPayNow <= 0 || s.anyModeSelected || s.totalDue > 0
                  ? null
                  : () => _confirmInitiate(context, ref),
            ),
            FurrCrewStatus.sent => Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.blue600,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Transaction in progress...',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.blue600,
                  ),
                ),
              ],
            ),
            FurrCrewStatus.paid => Row(
              children: [
                const Icon(
                  LucideIcons.circleCheck,
                  size: 16,
                  color: AppColors.emerald600,
                ),
                const SizedBox(width: 8),
                Text(
                  'Grand total fully settled via FurrCrew',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.emerald600,
                  ),
                ),
              ],
            ),
          },
        ],
      ),
    );
  }

  Future<void> _confirmInitiate(BuildContext context, WidgetRef ref) async {
    final s = ref.read(checkoutStore);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Initiate FurrCrew payment?'),
        content: Text(
          'A payment request for ${formatAmount(s.toPayNow)} will be sent to '
          '${s.customer?.name ?? 'the client'} in the FurrCrew app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Send Request'),
          ),
        ],
      ),
    );
    if (ok == true) ref.read(checkoutStore.notifier).initiateFurrCrewPayment();
  }
}

// ── Advance / credit ──────────────────────────────────────

class _AdvanceCard extends ConsumerWidget {
  const _AdvanceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final target = s.resolvedAdvanceTarget;
    final custom = target == targetCustom;
    final ents = s.advanceEntities;
    final many = ents.length > 1;
    const green = Color(0xFF1E7E34);
    const greenDark = Color(0xFF155724);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: raisedDecoration(
        color: const Color(0xFFE8F8F0),
        border: const Color(0xFFB7ECCF),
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
                      'CREDIT / ADVANCE AVAILABLE',
                      style: AppText.xs.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: green,
                      ),
                    ),
                    Text(
                      formatAmount(s.advanceBalance),
                      style: AppText.xl.copyWith(
                        fontWeight: FontWeight.w800,
                        color: greenDark,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                'Apply',
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Tone.body,
                ),
              ),
              Checkbox(
                value: s.useCredit,
                activeColor: AppColors.emerald600,
                onChanged: s.paymentLocked
                    ? null
                    : (v) => store.setUseCredit(v ?? false),
              ),
            ],
          ),
          if (s.useCredit) ...[
            const SizedBox(height: 10),
            NumberBox(
              fieldId:
                  'adv-${s.formId}-$target-${custom ? s.customAdvanceTotal : s.maximumAdvance}',
              value: custom
                  ? s.customAdvanceTotal
                  : (s.requestedAdvance ?? s.maximumAdvance),
              enabled: !custom && !s.paymentLocked,
              toggleLabel: '₹',
              onChanged: store.setRequestedAdvance,
            ),
            if (many || custom) ...[
              const SizedBox(height: 8),
              BoxButton(
                text: switch (target) {
                  targetCustom => 'Custom Split',
                  targetBoth =>
                    'Apply - ${ents.length == 2 ? 'Both Entities' : 'All Entities'}',
                  _ => 'Apply - ${s.ledgerById(int.parse(target)).name}',
                },
                icon: LucideIcons.target,
                white: true,
                onTap: s.paymentLocked
                    ? null
                    : () async {
                        final v = await pickOption(
                          context,
                          title: 'Apply advance to',
                          selected: target,
                          options: [
                            (
                              targetCustom,
                              'Custom Split',
                              'Enter an amount for each entity',
                              true,
                            ),
                            for (final c in ents)
                              (
                                '${c.ledger.id}',
                                'Apply - ${c.ledger.name}',
                                'To pay ${formatAmount(c.toPay)}',
                                c.toPay > 0,
                              ),
                            (
                              targetBoth,
                              'Apply - ${ents.length == 2 ? 'Both Entities' : 'All Entities'}',
                              'Split in proportion to what each owes',
                              true,
                            ),
                          ],
                        );
                        if (v != null) store.setAdvanceTarget(v);
                      },
              ),
            ],
            if (custom)
              _SplitPanel(
                title: 'Entities',
                total: s.customAdvanceTotal,
                rows: [
                  for (final c in ents)
                    _SplitRow(
                      ledger: c.ledger,
                      tint: AppColors.emerald600,
                      tintBg: AppColors.emerald50,
                      max: c.toPay < s.advanceBalance
                          ? c.toPay
                          : s.advanceBalance,
                      value: s.customAdvance[c.ledger.id] ?? 0,
                      fieldId: 'ca-${c.ledger.id}-${s.formId}',
                      onChanged: (v) => store.setCustomAdvance(c.ledger.id, v),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Text(
              s.advanceError ??
                  '${formatAmount(s.appliedAdvance)} will be used from advance balance.',
              style: AppText.xs.copyWith(
                color: s.advanceError != null
                    ? AppColors.red600
                    : AppColors.emerald700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Shared bits ───────────────────────────────────────────

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 4),
      child: Text(
        text,
        style: AppText.xs.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: Tone.faint,
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.emerald50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFA4F4CF)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.emerald700),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.emerald700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Where a split amount lands, e.g. "Pharmacy −₹100 · Clinic −₹100".
class _SharePreview extends StatelessWidget {
  const _SharePreview({required this.shares, this.sign = ''});

  final Map<String, double> shares;
  final String sign;

  @override
  Widget build(BuildContext context) {
    if (shares.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final e in shares.entries)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Tone.wash,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '${e.key} $sign${formatAmount(e.value)}',
                style: AppText.xs.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Tone.body,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The web's per-entity "Entities" box (custom splits, past dues).
class _SplitPanel extends StatelessWidget {
  const _SplitPanel({
    required this.title,
    required this.total,
    required this.rows,
  });

  final String title;
  final double total;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Tone.strip,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Tone.wash),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: AppText.xs.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: Tone.faint,
                  ),
                ),
              ),
              Text(
                'Total: ${formatAmount(total)}',
                style: AppText.xs.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: Tone.faint,
                ),
              ),
            ],
          ),
          for (final r in rows) ...[const SizedBox(height: 10), r],
        ],
      ),
    );
  }
}

class _SplitRow extends StatelessWidget {
  const _SplitRow({
    required this.ledger,
    required this.tint,
    required this.tintBg,
    required this.max,
    required this.value,
    required this.fieldId,
    required this.onChanged,
    this.readOnly = false,
  });

  final Ledger ledger;
  final Color tint;
  final Color tintBg;
  final double? max;
  final double value;
  final String fieldId;
  final ValueChanged<double> onChanged;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: tintBg, shape: BoxShape.circle),
          child: Text(
            ledger.name.substring(0, 1).toUpperCase(),
            style: AppText.xs.copyWith(
              fontWeight: FontWeight.w700,
              color: tint,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ledger.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Tone.body,
                ),
              ),
              if (max != null)
                Text(
                  'Max: ${formatAmount(max!)}',
                  style: AppText.xs.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: Tone.faint,
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          width: 116,
          child: NumberBox(
            fieldId: fieldId,
            value: value,
            toggleLabel: '₹',
            readOnlyText: readOnly ? formatAmount(value) : null,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _LedgerPaymentCard extends ConsumerWidget {
  const _LedgerPaymentCard({required this.calc});

  final LedgerCalc calc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final c = calc;
    final l = c.ledger;
    final locked = s.paymentLocked;
    final settledByAdvance = c.advance > 0 && c.toPay - c.advance <= 0.005;
    final cardDisabled = c.toPay == 0 || locked || s.fullyCoveredByCredit;
    final enabled =
        settledByAdvance ||
        (!cardDisabled && !s.paymentOffLedgers.contains(l.id));
    final picked = s.paymentSplits[l.id] ?? const <int, double?>{};
    final split = s.canSplit(l);
    final shares = s.sharesOf(c);
    final remainder = c.remainder;
    final balance = money(remainder - s.collectedOf(c));
    final modeNames = {for (final m in s.modesFor(l)) m.id: m.label};

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: enabled || c.furrcrewCover > 0 ? 1 : 0.6,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: enabled
            ? raisedDecoration()
            : BoxDecoration(
                color: Tone.strip,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Tone.wash),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: l.isGst ? AppColors.emerald500 : AppColors.sky500,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${l.name} Payment'.toUpperCase(),
                    maxLines: 2,
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      color: Tone.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatAmount(c.toPay),
                  style: AppText.base.copyWith(
                    fontWeight: FontWeight.w800,
                    color: Tone.ink,
                  ),
                ),
                const SizedBox(width: 4),
                Transform.scale(
                  scale: 0.75,
                  child: Switch(
                    value: enabled,
                    activeTrackColor: AppColors.blue600,
                    onChanged: cardDisabled || settledByAdvance
                        ? null
                        : (_) => store.togglePayment(l.id),
                  ),
                ),
              ],
            ),
            if (c.advance > 0) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.emerald50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFA4F4CF)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.circleCheck,
                      size: 14,
                      color: AppColors.emerald700,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${formatAmount(c.advance)} paid via advance balance',
                        style: AppText.xs.copyWith(color: AppColors.emerald700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Balance to collect',
                      style: AppText.xs.copyWith(color: Tone.body),
                    ),
                  ),
                  Text(
                    formatAmount(c.toPay - c.advance),
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.body,
                    ),
                  ),
                ],
              ),
            ],
            if (c.prepaid > 0) ...[
              const SizedBox(height: 8),
              _CoverRow('FurrCrew prepaid', c.prepaid),
            ],
            if (c.paid > 0) ...[
              const SizedBox(height: 8),
              _CoverRow('Paid earlier', c.paid),
            ],
            if (c.excess > 0.005) ...[
              const SizedBox(height: 8),
              _CoverRow('Paid beyond the new total', c.excess),
            ],
            if (s.editingFinalized && remainder <= 0.005) ...[
              const SizedBox(height: 8),
              const _Settled('Nothing more to collect'),
            ] else if (c.furrcrewCover > 0) ...[
              const SizedBox(height: 8),
              const _Settled('Fully settled via FurrCrew'),
            ] else if (enabled && !settledByAdvance) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'REMAINDER VIA ${formatAmount(remainder)}',
                      style: AppText.xs.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: Tone.faint,
                      ),
                    ),
                  ),
                  if (split)
                    Text(
                      'Tap more than one to split',
                      style: AppText.xs.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Tone.muted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.05,
                children: [
                  for (final m in s.modesFor(l))
                    _ModeButton(
                      label: m.label,
                      icon: _modeIcon(m.kind ?? m.label),
                      selected: picked.containsKey(m.id),
                      onTap: () => store.selectPaymentMode(l.id, m.id),
                    ),
                ],
              ),
              // One amount box per picked mode, as the web's checkout
              if (split && picked.isNotEmpty)
                for (final id in picked.keys) ...[
                  const SizedBox(height: 8),
                  _ModeAmount(
                    key: ValueKey('pay-${l.id}-$id'),
                    label: modeNames[id] ?? '',
                    icon: _modeIcon(
                      s
                              .modesFor(l)
                              .where((m) => m.id == id)
                              .firstOrNull
                              ?.kind ??
                          modeNames[id] ??
                          '',
                    ),
                    amount: shares[id] ?? 0,
                    onChanged: (v) => store.setPaymentAmount(l.id, id, v),
                  ),
                ],
              if (picked.isNotEmpty) ...[
                const SizedBox(height: 10),
                if (!split || balance.abs() <= 0.005)
                  const _Settled('Remainder marked paid')
                else
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          balance > 0
                              ? (s.editingFinalized
                                    ? 'Left due on the invoice'
                                    : 'Balance to collect')
                              : 'More than is left to collect',
                          style: AppText.xs.copyWith(
                            color: balance > 0 ? Tone.body : AppColors.amber600,
                          ),
                        ),
                      ),
                      Text(
                        formatAmount(balance.abs()),
                        style: AppText.xs.copyWith(
                          fontWeight: FontWeight.w700,
                          color: balance > 0 ? Tone.ink : AppColors.amber600,
                        ),
                      ),
                    ],
                  ),
              ] else if (s.editingFinalized) ...[
                const SizedBox(height: 8),
                Text(
                  'Not collected now stays due on the invoice.',
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _CoverRow extends StatelessWidget {
  const _CoverRow(this.label, this.amount);

  final String label;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F5FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD0E2FF)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w600,
                color: Tone.body,
              ),
            ),
          ),
          Text(
            formatAmount(amount),
            style: AppText.xs.copyWith(
              fontWeight: FontWeight.w800,
              color: Tone.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _Settled extends StatelessWidget {
  const _Settled(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          LucideIcons.circleCheck,
          size: 14,
          color: AppColors.emerald600,
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: AppText.xs.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.emerald600,
          ),
        ),
      ],
    );
  }
}

/// A picked mode's amount: its name, then a ₹ box. The box follows the
/// amount from outside (the first mode takes what the others leave) until
/// it is typed into.
class _ModeAmount extends StatefulWidget {
  const _ModeAmount({
    super.key,
    required this.label,
    required this.icon,
    required this.amount,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final double amount;
  final ValueChanged<double> onChanged;

  @override
  State<_ModeAmount> createState() => _ModeAmountState();
}

class _ModeAmountState extends State<_ModeAmount> {
  late final _text = TextEditingController(text: _fmt(widget.amount));
  final _focus = FocusNode();

  static String _fmt(double v) => v == 0
      ? ''
      : v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toStringAsFixed(2);

  @override
  void didUpdateWidget(_ModeAmount old) {
    super.didUpdateWidget(old);
    final shown = double.tryParse(_text.text) ?? 0;
    if (!_focus.hasFocus && (shown - widget.amount).abs() > 0.004) {
      _text.text = _fmt(widget.amount);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: Tone.hairline),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD0E2FF)),
      ),
      child: Row(
        children: [
          Icon(widget.icon, size: 16, color: Tone.muted),
          const SizedBox(width: 8),
          SizedBox(
            width: 52,
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w700,
                color: Tone.body,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 40,
              child: TextField(
                controller: _text,
                focusNode: _focus,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                textAlign: TextAlign.right,
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Tone.ink,
                ),
                onChanged: (t) => widget.onChanged(double.tryParse(t) ?? 0),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '0',
                  hintStyle: AppText.sm.copyWith(color: Tone.faint),
                  prefixText: '₹ ',
                  prefixStyle: AppText.sm.copyWith(color: Tone.faint),
                  filled: true,
                  fillColor: Tone.strip,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: border,
                  enabledBorder: border,
                  focusedBorder: border.copyWith(
                    borderSide: const BorderSide(color: AppColors.blue500),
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

/// Raised tile; selected sinks in (no lip) and turns dark.
class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.white : Tone.body;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: selected
          ? raisedDecoration(color: Tone.ink, radius: 12, border: Tone.ink)
          : BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Tone.hairline),
            ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown(this.c, {required this.showName});

  final LedgerCalc c;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final style = AppText.xs.copyWith(color: Tone.muted);
    final bold = style.copyWith(fontWeight: FontWeight.w700, color: Tone.body);
    Widget line(String a, String v, {TextStyle? st}) => Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Expanded(child: Text(a, style: st ?? style)),
          Text(v, style: st ?? style),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.only(left: 8),
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Tone.wash, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showName)
            Text(
              c.ledger.name.toUpperCase(),
              style: AppText.xs.copyWith(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: Tone.faint,
              ),
            ),
          line('Subtotal', formatAmount(c.payable)),
          line('Discount', formatAmount(c.discountShare)),
          line('Total', formatAmount(c.total)),
          line('Due', formatAmount(c.due)),
          if (c.pastDue > 0)
            line(
              'Past Due Applied',
              formatAmount(c.pastDue),
              st: style.copyWith(color: const Color(0xFFEA580C)),
            ),
          if (c.prepaid > 0)
            line(
              'FurrCrew Prepaid',
              '-${formatAmount(c.prepaid)}',
              st: style.copyWith(color: AppColors.blue600),
            ),
          if (c.advance > 0)
            line(
              'Advance / Credit Applied',
              '-${formatAmount(c.advance)}',
              st: style.copyWith(color: AppColors.emerald600),
            ),
          const SizedBox(height: 4),
          const Divider(height: 1, color: Tone.wash),
          line(
            'Grand Total (to pay)',
            formatAmount(c.toPay - c.advance),
            st: bold,
          ),
        ],
      ),
    );
  }
}

/// `ClinicDispenseCommandCenter.tsx`.
class ClinicDispenseCommandCenter extends ConsumerWidget {
  const ClinicDispenseCommandCenter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final gst = s.ledgers.where((l) => l.isGst);
    final exempt = s.ledgers.where((l) => !l.isGst);
    double sum(Iterable<Ledger> ls) =>
        ls.fold(0, (a, l) => a + s.subtotalOf(l));
    int count(Iterable<Ledger> ls) =>
        ls.fold(0, (a, l) => a + s.itemsOf(l.id).length);
    final total = s.itemsTotal;
    final net = s.ledgers.fold<double>(0, (a, l) => a + s.netOf(l));

    Widget tile(String label, double v, int n) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: raisedDecoration(radius: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FieldLabel(label),
            Text(
              formatAmount(v),
              style: AppText.base.copyWith(
                fontWeight: FontWeight.w700,
                color: Tone.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$n entries',
              style: AppText.xs.copyWith(fontSize: 10, color: Tone.muted),
            ),
          ],
        ),
      ),
    );

    Widget row(String a, double v, {bool bold = false}) {
      final st = bold
          ? AppText.base.copyWith(fontWeight: FontWeight.w700, color: Tone.ink)
          : AppText.sm.copyWith(color: Tone.muted);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(a, style: st)),
            Text(
              formatAmount(v),
              style: bold ? st : st.copyWith(color: Tone.ink),
            ),
          ],
        ),
      );
    }

    return CheckoutCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlossyHeader(
            // from-blue-700 to-indigo-800.
            colors: const [AppColors.blue700, Color(0xFF372AAC)],
            padding: const EdgeInsets.all(22),
            child: _TotalHeader(
              icon: LucideIcons.building2,
              title: 'Workshop Use',
              caption: 'INVENTORY VALUE',
              amount: total,
              note: 'Internal use — no customer invoice',
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    tile('GST Items', sum(gst), count(gst)),
                    const SizedBox(width: 12),
                    tile('Exempt Items', sum(exempt), count(exempt)),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(height: 1, color: Tone.hairline),
                const SizedBox(height: 8),
                row('Sub total', net),
                row('GST (informational)', total - net),
                const Divider(height: 16, color: Tone.hairline),
                row('Total usage value', total, bold: true),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Tone.strip,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Tone.hairline),
                  ),
                  child: Text(
                    'This record is for internal stock and accounting only. '
                    'No customer invoice or payment will be created.',
                    style: AppText.xs.copyWith(height: 1.6, color: Tone.muted),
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

Future<void> recordDispense(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  await ref.read(checkoutStore.notifier).recordDispense();
  messenger.showSnackBar(
    const SnackBar(content: Text('Workshop use recorded')),
  );
}
