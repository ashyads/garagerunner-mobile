import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/documents/pdf_viewer_screen.dart' show openPdf;
import '../../features/returns/returns_screen.dart' show openSupplierReturn;
import '../data/garage_models.dart';
import '../invoices/garage_pdf.dart'
    show garageGrnLabelsPdfUrl, garageGrnPdfUrl;
import 'batch_ledger_screen.dart' show openBatchLedger;
import 'grn_form.dart';
import 'grns_screen.dart' show grnDoneColors, grnDraftColors;
import 'inventory_data.dart' show fmtIsoDay;
import 'item_detail_screen.dart' show batchColors, openItem;
import 'procurement_data.dart';
import 'procurement_fields.dart';
import 'purchase_order_detail_screen.dart' show openPurchaseOrder;
import 'supplier_detail_screen.dart';

/// GRN detail (the dashboard's `/inventory/grn/:id`): number with its PO
/// (or Direct), status and payment; supplier, invoice, purchased and
/// received dates; remarks; four numbers; payment history; the lines
/// received; the batches they made with what is left; activity; totals.
/// Complete Draft on a draft; otherwise Print Labels, Export PDF and Record
/// Payment.

void openGrn(BuildContext context, int id) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => GrnDetailScreen(id: id)));

/// The GRN's stickers, one per unit received.
void printGrnLabels(BuildContext context, Grn g) =>
    openPdf(context, garageGrnLabelsPdfUrl(g.id), title: '${g.no} labels');

class GrnDetailScreen extends ConsumerWidget {
  const GrnDetailScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proc = ref.watch(procurementProvider);
    final g = proc.grn(id);
    if (g == null) {
      return const Scaffold(
        backgroundColor: Tone.canvas,
        body: Column(
          children: [
            PageHeader(title: 'Goods Receipts', showBack: true),
            Expanded(
              child: Center(
                child: EmptyNote(
                  icon: LucideIcons.packageCheck,
                  text: 'GRN not found',
                ),
              ),
            ),
          ],
        ),
      );
    }
    final m = proc.grnMath(g);
    final s = proc.supplier(proc.supplierIdOf(g));
    final returns = [
      for (final r in proc.supplierReturns)
        if (r['grnId'] == g.id) r,
    ];
    final units = g.batches.fold(0.0, (t, b) => t + b.received);
    final free = g.batches.fold(0.0, (t, b) => t + (b.free ?? 0));
    String q(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
    final n = g.payments.length;

    final audit = <({String at, String text, VoidCallback? onTap})>[
      if (g.createdAt != null)
        (
          at: g.createdAt!,
          text: g.draft
              ? 'GRN saved as draft'
              : 'GRN created · ${g.batches.length} '
                    'batch${g.batches.length == 1 ? '' : 'es'} added to stock',
          onTap: null,
        ),
      for (final p in g.payments)
        (
          at: p.paidAt,
          text: 'Payment of ${formatInr(p.amount)} recorded via ${p.mode}',
          onTap: null,
        ),
      for (final r in returns)
        (
          at: '${r['date']}T00:00',
          text: '${r['no']} raised — goods returned to supplier',
          onTap: () =>
              openSupplierReturn(context, r['id'] as int, '${r['no']}'),
        ),
      if (g.updatedAt != null &&
          !g.payments.any((p) => p.paidAt == g.updatedAt))
        (at: g.updatedAt!, text: 'GRN updated', onTap: null),
    ]..sort((a, b) => b.at.compareTo(a.at));

    void pay() => showGrnPayment(context, g);
    void complete() => openGrnForm(context, editing: g);

    void more() => showActionMenu(
      context,
      title: g.no,
      subtitle: g.supplier,
      actions: g.draft
          ? [MenuAction('Complete Draft', LucideIcons.pencil, complete)]
          : [
              if (m.balance > 0)
                MenuAction('Record Payment', LucideIcons.indianRupee, pay),
              MenuAction(
                'Print Labels',
                LucideIcons.printer,
                () => printGrnLabels(context, g),
              ),
              MenuAction(
                'Export PDF',
                LucideIcons.download,
                () => openPdf(context, garageGrnPdfUrl(g.id), title: g.no),
              ),
            ],
    );

    final (sbg, sfg) = g.draft ? grnDraftColors : grnDoneColors;
    final (pbg, pfg) = grnPayColors(m.payment);

    return Scaffold(
      backgroundColor: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            title: g.no,
            subtitle: 'Goods Receipt',
            showBack: true,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.ellipsisVertical,
                tooltip: 'More',
                onTap: more,
              ),
              if (g.draft) ...[
                const SizedBox(width: 8),
                AppButton.positive(
                  label: 'Complete Draft',
                  icon: LucideIcons.pencil,
                  size: AppButtonSize.small,
                  onPressed: complete,
                ),
              ] else if (m.balance > 0) ...[
                const SizedBox(width: 8),
                AppButton.positive(
                  label: 'Record Payment',
                  icon: LucideIcons.indianRupee,
                  size: AppButtonSize.small,
                  onPressed: pay,
                ),
              ],
            ],
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                // ── Header ──
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: surface(radius: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            g.no,
                            style: AppText.lg.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Tone.ink,
                            ),
                          ),
                          if (g.poId != null)
                            GestureDetector(
                              onTap: () => openPurchaseOrder(context, g.poId!),
                              child: Pill(
                                'Linked PO ${proc.poNo(g.poId!)}',
                                fg: const Color(0xFF3244F9),
                                bg: const Color(0xFFEEF2FF),
                              ),
                            )
                          else
                            const Pill('Direct', fg: Tone.body, bg: Tone.wash),
                          Pill(
                            g.draft ? 'Draft' : 'Completed',
                            fg: sfg,
                            bg: sbg,
                          ),
                          if (!g.draft) Pill(m.payment.label, fg: pfg, bg: pbg),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (s != null)
                            GestureDetector(
                              onTap: () => openSupplier(context, s.id),
                              child: Text(
                                g.supplier,
                                style: AppText.sm.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: Tone.accent,
                                ),
                              ),
                            )
                          else
                            Text(
                              g.supplier,
                              style: AppText.sm.copyWith(color: Tone.muted),
                            ),
                          for (final t in [
                            'Invoice ${g.invoiceNo.isEmpty ? '—' : g.invoiceNo}',
                            'Purchased ${fmtIsoDay(g.purchaseDate ?? g.date)}',
                            'Received ${fmtIsoDay(g.date)}',
                          ]) ...[
                            Text(
                              '·',
                              style: AppText.sm.copyWith(color: Tone.faint),
                            ),
                            Text(
                              t,
                              style: AppText.sm.copyWith(color: Tone.muted),
                            ),
                          ],
                        ],
                      ),
                      if (g.remarks != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: Tone.wash,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            g.remarks!,
                            style: AppText.sm.copyWith(color: Tone.body),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (g.draft) ...[
                  const SizedBox(height: 12),
                  const WarnNote(
                    title: 'Draft — stock not updated.',
                    text:
                        'Complete the draft to add these batches to '
                        'inventory and start tracking payment.',
                  ),
                ],
                const SizedBox(height: 12),

                // ── Metrics ──
                MetricGrid(
                  cells: [
                    DetailMetric(
                      icon: LucideIcons.fileText,
                      label: 'Grand Total',
                      value: formatInr(m.total),
                      sub: '${formatInr(m.taxable)} + ${formatInr(m.gst)} GST',
                    ),
                    DetailMetric(
                      icon: LucideIcons.wallet,
                      label: 'Paid',
                      value: formatInr(m.paid),
                      sub: m.debitNotes > 0
                          ? '+ ${formatInr(m.debitNotes)} debit notes'
                          : '$n payment${n == 1 ? '' : 's'}',
                    ),
                    DetailMetric(
                      icon: LucideIcons.indianRupee,
                      label: 'Balance Due',
                      value: formatInr(m.balance),
                      sub: g.draft
                          ? 'Not billed yet'
                          : s?.terms != null
                          ? 'Terms: ${s!.terms}'
                          : '',
                      warn: m.balance > 0,
                    ),
                    DetailMetric(
                      icon: LucideIcons.layers,
                      label: 'Items',
                      value: '${g.batches.length}',
                      sub:
                          '${q(units)} units${free > 0 ? ' · ${q(free)} free' : ''}',
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Payment History ──
                if (!g.draft) ...[
                  DetailSection(
                    title: 'Payment History',
                    count: n,
                    action: m.balance > 0 ? ('+ Record Payment', pay) : null,
                    empty: 'No payments recorded yet.',
                    children: [
                      for (final p in g.payments)
                        DetailRow(
                          title: formatInr(p.amount),
                          sub: fmtStamp(p.paidAt),
                          note: p.note,
                          pill: Pill(p.mode, fg: Tone.body, bg: Tone.wash),
                        ),
                      Container(
                        color: const Color(0xFFF8F9FC),
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        child: Column(
                          children: [
                            if (m.debitNotes > 0)
                              _TotalRow(
                                'Debit notes (returns)',
                                formatInr(m.debitNotes),
                              ),
                            _TotalRow(
                              'Balance Due',
                              formatInr(m.balance),
                              strong: true,
                              color: m.balance > 0
                                  ? Tone.negative
                                  : Tone.positive,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],

                // ── Line Items Received ──
                DetailSection(
                  title: 'Line Items Received',
                  count: g.batches.length,
                  children: [
                    for (final (k, b) in g.batches.indexed)
                      () {
                        final l = m.lines[k];
                        return InkWell(
                          onTap: () => openItem(context, b.itemId),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        b.name,
                                        style: AppText.sm.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: Tone.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${b.batchNo.isEmpty ? '—' : b.batchNo}'
                                        '${b.expiry != null ? ' · Exp ${fmtIsoDay(b.expiry)}' : ''}',
                                        style: AppText.xs.copyWith(
                                          color: Tone.muted,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${q(l.paidPacks)}'
                                        '${l.freePacks > 0 ? ' + ${q(l.freePacks)} free' : ''}'
                                        ' ${l.product?.packUom ?? ''} × '
                                        '${formatInr(l.ratePack)} · GST '
                                        '${q(l.gst)}%',
                                        style: AppText.xs.copyWith(
                                          color: Tone.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  formatInr(l.total),
                                  style: AppText.sm.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: Tone.ink,
                                    fontFeatures: tabular,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }(),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Batches Created ──
                if (!g.draft) ...[
                  DetailSection(
                    title: 'Batches Created',
                    count: g.batches.length,
                    children: [
                      for (final b in g.batches)
                        () {
                          final live = proc.batchOf(g, b);
                          final st = live == null
                              ? null
                              : proc.inv.batchStatus(live);
                          return DetailRow(
                            onTap: () =>
                                openBatchLedger(context, query: b.batchNo),
                            title: b.batchNo,
                            sub:
                                '${b.name} · '
                                '${b.expiry == null ? 'No expiry' : fmtIsoDay(b.expiry)}',
                            amount:
                                '${q(live?.current ?? b.onHand)} of '
                                '${q(b.received)}',
                            pill: st == null
                                ? null
                                : () {
                                    final (bg, fg) = batchColors(st);
                                    return Pill(st.label, fg: fg, bg: bg);
                                  }(),
                          );
                        }(),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],

                // ── Activity ──
                DetailSection(
                  title: 'Activity',
                  empty: 'No activity recorded.',
                  children: [
                    for (final a in audit)
                      DetailRow(
                        onTap: a.onTap,
                        title: a.text,
                        sub: fmtStamp(a.at),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Totals ──
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  decoration: surface(radius: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Totals',
                        style: AppText.base.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _TotalRow('Gross', formatInr(m.gross)),
                      _TotalRow(
                        'Line Discount',
                        '−${formatInr(m.lineDiscount)}',
                      ),
                      _TotalRow(
                        'Overall Discount',
                        '−${formatInr(m.overallDiscount)}',
                      ),
                      _TotalRow('Taxable', formatInr(m.taxable)),
                      _TotalRow('GST', formatInr(m.gst)),
                      if (m.rounding != 0)
                        _TotalRow('Rounding', formatInr(m.rounding)),
                      const Divider(height: 18, color: Tone.hairline),
                      _TotalRow(
                        'Grand Total',
                        formatInr(m.total),
                        strong: true,
                        color: Tone.accent,
                      ),
                      if (!g.draft) ...[
                        _TotalRow('Paid', formatInr(m.paid)),
                        if (m.debitNotes > 0)
                          _TotalRow('Debit Notes', formatInr(m.debitNotes)),
                        _TotalRow(
                          'Balance Due',
                          formatInr(m.balance),
                          strong: true,
                          color: m.balance > 0 ? Tone.negative : Tone.positive,
                        ),
                      ],
                    ],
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

class _TotalRow extends StatelessWidget {
  const _TotalRow(this.label, this.value, {this.strong = false, this.color});

  final String label;
  final String value;
  final bool strong;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: AppText.sm.copyWith(
              fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
              color: strong ? Tone.ink : Tone.muted,
            ),
          ),
        ),
        Text(
          value,
          style: (strong ? AppText.base : AppText.sm).copyWith(
            fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
            color: color ?? Tone.ink,
            fontFeatures: tabular,
          ),
        ),
      ],
    ),
  );
}

/// The web's `RecordPaymentDialog`: what is already applied, then Amount
/// (the balance to start), Payment Mode and a reference.
Future<void> showGrnPayment(BuildContext context, Grn g) {
  final f = _PayForm();
  return showFormSheet<void>(
    context,
    title: 'Record Payment',
    subtitle: '${g.no} · ${g.supplier}',
    icon: LucideIcons.indianRupee,
    canvas: true,
    tall: false,
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final grn = ref.watch(procurementProvider).grn(g.id) ?? g;
        final m = ref.watch(procurementProvider).grnMath(grn);
        f.amount ??= numText(m.balance);
        return ListenableBuilder(
          listenable: f,
          builder: (context, _) {
            final n = numOf(f.amount ?? '');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: surface(radius: 14),
                  child: Column(
                    children: [
                      _TotalRow('Grand Total', formatInr(m.total)),
                      _TotalRow('Paid', formatInr(m.paid)),
                      _TotalRow(
                        'Debit Notes Adjusted',
                        formatInr(m.debitNotes),
                      ),
                      _TotalRow(
                        'Total Applied',
                        formatInr(m.paid + m.debitNotes),
                      ),
                      const Divider(height: 16, color: Tone.hairline),
                      _TotalRow(
                        'Remaining',
                        formatInr(m.balance),
                        strong: true,
                        color: Tone.negative,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FormCard(
                  title: 'Payment',
                  icon: LucideIcons.wallet,
                  children: [
                    AppInput(
                      label: 'Amount',
                      required: true,
                      numeric: true,
                      prefixText: '₹ ',
                      initialValue: f.amount,
                      error: f.submitted ? f.error(m.balance) : null,
                      onChanged: (v) => f.set(() => f.amount = v),
                    ),
                    const SizedBox(height: 14),
                    AppDropdown<String>(
                      label: 'Payment Mode',
                      required: true,
                      icon: LucideIcons.creditCard,
                      value: f.mode,
                      options: [for (final p in paymentModes) DropOption(p, p)],
                      onChanged: (v) => f.set(() => f.mode = v),
                    ),
                    const SizedBox(height: 14),
                    AppInput(
                      label: 'Reference / Note (Optional)',
                      hint: 'UTR, cheque no.…',
                      initialValue: f.note,
                      onChanged: (v) => f.note = v,
                    ),
                    if (n > 0 && f.error(m.balance) == null && n < m.balance)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          '${formatInr(m.balance - n)} will remain due after '
                          'this payment.',
                          style: AppText.xs.copyWith(
                            color: const Color(0xFFB45309),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        );
      },
    ),
    footer: (sheet) => Consumer(
      builder: (context, ref, _) => Row(
        children: [
          Expanded(
            child: AppButton.negative(
              label: 'Cancel',
              expand: true,
              onPressed: () => Navigator.of(sheet).pop(),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AppButton.positive(
              label: 'Save Payment',
              icon: LucideIcons.check,
              expand: true,
              onPressed: () {
                final proc = ref.read(procurementProvider);
                final m = proc.grnMath(proc.grn(g.id) ?? g);
                f.set(() => f.submitted = true);
                final err = f.error(m.balance);
                if (err != null) return;
                final n = (numOf(f.amount ?? '') * 100).roundToDouble() / 100;
                ref
                    .read(procurementStore.notifier)
                    .recordGrnPayment(
                      g.id,
                      amount: n,
                      mode: f.mode,
                      note: f.note,
                    );
                toast(
                  sheet,
                  'Payment of ${formatInr(n)} recorded against ${g.no}',
                );
                Navigator.of(sheet).pop();
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _PayForm extends ChangeNotifier {
  String? amount;
  String mode = 'UPI';
  String note = '';
  bool submitted = false;

  String? error(double balance) {
    final n = numOf(amount ?? '');
    if (n <= 0) return 'Enter an amount';
    if (n > balance + 0.001) {
      return 'Cannot exceed the balance of ${formatInr(balance)}';
    }
    return null;
  }

  void set(VoidCallback fn) {
    fn();
    notifyListeners();
  }
}
