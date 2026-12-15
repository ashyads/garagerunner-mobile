import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/returns/returns_api.dart'
    show settlementLabels, statusWords;
import '../../features/returns/returns_screen.dart'
    show openSupplierReturn, statusTone;
import '../data/garage_models.dart';
import 'grn_detail_screen.dart' show openGrn;
import 'inventory_data.dart' show fmtIsoDay;
import 'procurement_data.dart';
import 'purchase_order_detail_screen.dart' show openPurchaseOrder;
import 'purchase_order_form.dart' show openPurchaseOrderForm;
import 'supplier_form.dart';
import 'suppliers_screen.dart';

/// Supplier detail (the dashboard's `/inventory/suppliers/:id`): name with
/// payment status, legal name · GSTIN · contact; four numbers; the
/// supplier profile; returns sent back; purchase order history; GRN and
/// payment history; and payment transactions.

void openSupplier(BuildContext context, int id) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => SupplierDetailScreen(id: id)));

/// Draft yellow, Pending / Partial orange, Completed green, Cancelled red.
(Color, Color) poColors(PoStatus s) => switch (s) {
  PoStatus.draft => (const Color(0xFFFEF9C3), const Color(0xFF854D0E)),
  PoStatus.sent ||
  PoStatus.partial => (const Color(0xFFFEF0C7), const Color(0xFFDC6803)),
  PoStatus.received => (const Color(0xFFE6F8F0), const Color(0xFF12B76A)),
  PoStatus.cancelled => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
};

/// Paid green, Partial amber, Unpaid red.
(Color, Color) grnPayColors(GrnPayStatus s) => switch (s) {
  GrnPayStatus.paid => (const Color(0xFFD1FAE5), const Color(0xFF047857)),
  GrnPayStatus.partial => (const Color(0xFFFEF3C7), const Color(0xFFB45309)),
  GrnPayStatus.unpaid => (const Color(0xFFFEE2E2), const Color(0xFFDC2626)),
};

/// "03 Dec 2026, 4:10 PM".
String fmtStamp(String stamp) {
  final d = DateTime.tryParse(stamp);
  return d == null ? stamp : DateFormat('dd MMM yyyy, h:mm a').format(d);
}

class SupplierDetailScreen extends ConsumerWidget {
  const SupplierDetailScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proc = ref.watch(procurementProvider);
    final s = proc.supplier(id);
    if (s == null) {
      return const Scaffold(
        backgroundColor: Tone.canvas,
        body: Column(
          children: [
            PageHeader(title: 'Suppliers', showBack: true),
            Expanded(
              child: Center(
                child: EmptyNote(
                  icon: LucideIcons.building2,
                  text: 'Supplier detail not found',
                ),
              ),
            ),
          ],
        ),
      );
    }
    final st = proc.supplierStats(s.id);
    final grns = [...st.grns]..sort((a, b) => b.date.compareTo(a.date));
    final pos = [...st.pos]..sort((a, b) => b.date.compareTo(a.date));
    final payments = [
      for (final g in grns)
        for (final p in g.payments) (p, g),
    ]..sort((a, b) => b.$1.paidAt.compareTo(a.$1.paidAt));
    final returns = [
      for (final r in proc.supplierReturns)
        if (grns.any((g) => g.id == r['grnId'])) r,
    ];
    final (pbg, pfg) = supplierPayColors(st.status);

    return Scaffold(
      backgroundColor: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            title: 'Supplier Details',
            subtitle: s.name,
            showBack: true,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.pencil,
                tooltip: 'Edit Supplier',
                onTap: () => openSupplierForm(context, editing: s),
              ),
              const SizedBox(width: 8),
              AppButton.positive(
                label: 'New PO',
                icon: LucideIcons.plus,
                size: AppButtonSize.small,
                onPressed: () async {
                  final po = await openPurchaseOrderForm(
                    context,
                    supplierId: s.id,
                  );
                  if (po != null && context.mounted) {
                    openPurchaseOrder(context, po.id);
                  }
                },
              ),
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
                            s.name,
                            style: AppText.lg.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Tone.ink,
                            ),
                          ),
                          Pill(st.status.label, fg: pfg, bg: pbg),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        [
                          s.legalName ?? '—',
                          s.gstin ?? 'Unregistered',
                          s.contact ?? 'No contact person',
                          s.phone != null ? '+91 ${s.phone}' : 'No phone',
                          s.email ?? 'No email',
                        ].join('  ·  '),
                        style: AppText.sm.copyWith(
                          color: Tone.muted,
                          height: 1.5,
                        ),
                      ),
                      if (s.phone != null) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AppButton.negative(
                            label: 'Call',
                            icon: LucideIcons.phone,
                            size: AppButtonSize.small,
                            onPressed: () =>
                                callSupplier(context, ref, s.phone!),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ── Metrics ──
                MetricGrid(
                  cells: [
                    DetailMetric(
                      icon: LucideIcons.shoppingCart,
                      label: 'Purchase Orders',
                      value: '${st.pos.length}',
                      sub: formatInr(st.poValue),
                    ),
                    DetailMetric(
                      icon: LucideIcons.packageCheck,
                      label: 'GRNs',
                      value: '${st.grns.length}',
                      sub: '${formatInr(st.billed)} billed',
                    ),
                    DetailMetric(
                      icon: LucideIcons.truck,
                      label: 'Pending PO Value',
                      value: formatInr(st.pending),
                      sub: 'Still to be received',
                    ),
                    DetailMetric(
                      icon: LucideIcons.fileText,
                      label: 'Outstanding',
                      value: formatInr(st.outstanding),
                      sub:
                          '${formatInr(st.paid)} paid'
                          '${st.debitNotes > 0 ? ' · ${formatInr(st.debitNotes)} debit notes' : ''}',
                      warn: st.outstanding > 0,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Supplier Profile ──
                DetailSection(
                  title: 'Supplier Profile',
                  children: [
                    for (final (label, value) in [
                      ('Legal Name', s.legalName),
                      (
                        'GST Status',
                        s.gstRegistered ? 'Registered' : 'Unregistered',
                      ),
                      ('GSTIN', s.gstin),
                      ('Registered State', s.state),
                      (
                        'Address',
                        [
                          s.address,
                          s.city,
                          s.pin,
                        ].whereType<String>().join(', '),
                      ),
                      ('Payment Terms', s.terms),
                      (
                        'Credit Limit',
                        s.creditLimit == null || s.creditLimit == 0
                            ? null
                            : formatInr(s.creditLimit!),
                      ),
                      (
                        'Bank',
                        s.bank == null
                            ? null
                            : '${s.bank}${s.account != null ? ' · ${s.account}' : ''}',
                      ),
                      ('IFSC', s.ifsc),
                      ('Supplier Since', fmtIsoDay(s.createdOn)),
                    ])
                      DetailInfoRow(
                        label,
                        value == null || value.isEmpty ? '—' : value,
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Returns ──
                DetailSection(
                  title: 'Returns',
                  count: returns.length,
                  empty: 'No returns sent to this supplier.',
                  children: [
                    for (final r in returns)
                      DetailRow(
                        onTap: () => openSupplierReturn(
                          context,
                          r['id'] as int,
                          '${r['no']}',
                        ),
                        title: '${r['no']}',
                        sub:
                            '${fmtIsoDay('${r['date']}')} · '
                            '${settlementLabels['${r['settlement']}'] ?? r['settlement']}',
                        amount: formatInr(ProcurementState.returnValue(r)),
                        pill: () {
                          final (bg, fg) = statusTone('${r['status']}');
                          return Pill(
                            statusWords('${r['status']}'),
                            fg: fg,
                            bg: bg,
                          );
                        }(),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Purchase Order History ──
                DetailSection(
                  title: 'Purchase Order History',
                  count: pos.length,
                  empty: 'No purchase orders for this supplier yet.',
                  children: [
                    for (final po in pos)
                      () {
                        final ps = proc.poStatus(po);
                        final (bg, fg) = poColors(ps);
                        final done = po.items
                            .where((i) => proc.receivedPacks(po, i) >= i.qty)
                            .length;
                        return DetailRow(
                          onTap: () => openPurchaseOrder(context, po.id),
                          title: po.no,
                          sub:
                              '${fmtIsoDay(po.date)} · $done/'
                              '${po.items.length} lines received',
                          amount: formatInr(poMath(po).total),
                          pill: Pill(ps.label, fg: fg, bg: bg),
                        );
                      }(),
                  ],
                ),
                const SizedBox(height: 16),

                // ── GRN & Payment History ──
                DetailSection(
                  title: 'GRN & Payment History',
                  count: grns.length,
                  empty: 'No GRNs for this supplier yet.',
                  children: [
                    for (final g in grns)
                      _GrnRow(grn: g, math: proc.grnMath(g), proc: proc),
                  ],
                ),
                if (payments.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  DetailSection(
                    title: 'Payment Transactions',
                    count: payments.length,
                    children: [
                      for (final (p, g) in payments)
                        DetailRow(
                          title: formatInr(p.amount),
                          sub: '${fmtStamp(p.paidAt)} · ${g.no}',
                          note: p.note,
                          pill: Pill(p.mode, fg: Tone.body, bg: Tone.wash),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Two metrics a row.
class MetricGrid extends StatelessWidget {
  const MetricGrid({super.key, required this.cells});

  final List<Widget> cells;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final w = (box.maxWidth - 10) / 2;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [for (final c in cells) SizedBox(width: w, child: c)],
      );
    },
  );
}

/// An amber note: a bold lead-in, then the rest.
class WarnNote extends StatelessWidget {
  const WarnNote({super.key, required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFFBEB),
      border: Border.all(color: const Color(0xFFFDE68A)),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            LucideIcons.triangleAlert,
            size: 16,
            color: Color(0xFF92400E),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$title ',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: text),
              ],
            ),
            style: AppText.sm.copyWith(
              color: const Color(0xFF92400E),
              height: 1.45,
            ),
          ),
        ),
      ],
    ),
  );
}

class DetailMetric extends StatelessWidget {
  const DetailMetric({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    this.warn = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final bool warn;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: surface(radius: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: warn ? Tone.negativeWash : Tone.selectedWash,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                size: 16,
                color: warn ? Tone.negative : Tone.accent,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label.toUpperCase(),
                maxLines: 2,
                style: AppText.xs.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: Tone.faint,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.base.copyWith(
            fontWeight: FontWeight.w800,
            color: warn ? Tone.negative : Tone.navy,
            fontFeatures: tabular,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          sub,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppText.xs.copyWith(fontSize: 11, color: Tone.muted),
        ),
      ],
    ),
  );
}

/// A titled card with a count, its rows split by hairlines.
class DetailSection extends StatelessWidget {
  const DetailSection({
    super.key,
    required this.title,
    required this.children,
    this.count,
    this.empty,
    this.action,
  });

  final String title;
  final int? count;
  final String? empty;
  final List<Widget> children;

  /// A link on the right of the title ("+ Record Payment").
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) => Container(
    decoration: surface(radius: 16),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  title,
                  style: AppText.base.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.ink,
                  ),
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Tone.wash,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$count',
                    style: AppText.xs.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Tone.muted,
                    ),
                  ),
                ),
              ],
              if (action case (final label, final onTap)) ...[
                const Spacer(),
                GestureDetector(
                  onTap: onTap,
                  child: Text(
                    label,
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.accent,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1, color: Tone.hairline),
        if (children.isEmpty && empty != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
            child: Text(
              empty!,
              textAlign: TextAlign.center,
              style: AppText.sm.copyWith(color: Tone.faint),
            ),
          ),
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const Divider(height: 1, color: Tone.hairline),
          c,
        ],
      ],
    ),
  );
}

class DetailInfoRow extends StatelessWidget {
  const DetailInfoRow(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: Text(label, style: AppText.sm.copyWith(color: Tone.muted)),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 7,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: AppText.sm.copyWith(
              fontWeight: FontWeight.w600,
              color: Tone.navy,
            ),
          ),
        ),
      ],
    ),
  );
}

/// A history row: number (accent when it opens), a detail line and note;
/// amount and status on the right.
class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.title,
    required this.sub,
    this.amount,
    this.pill,
    this.note,
    this.onTap,
  });

  final String title;
  final String sub;
  final String? amount;
  final Widget? pill;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: onTap != null ? Tone.accent : Tone.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(sub, style: AppText.xs.copyWith(color: Tone.muted)),
                if (note != null && note!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(note!, style: AppText.xs.copyWith(color: Tone.faint)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (amount != null)
                Text(
                  amount!,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.ink,
                    fontFeatures: tabular,
                  ),
                ),
              if (pill != null) ...[const SizedBox(height: 4), pill!],
            ],
          ),
        ],
      ),
    ),
  );
}

/// A GRN with its invoice, date and PO; then Total, Paid and Balance.
class _GrnRow extends StatelessWidget {
  const _GrnRow({required this.grn, required this.math, required this.proc});

  final Grn grn;
  final GrnMath math;
  final ProcurementState proc;

  @override
  Widget build(BuildContext context) {
    final g = grn;
    final m = math;
    final (bg, fg) = grnPayColors(m.payment);
    final po = g.poId == null
        ? 'Direct GRN'
        : proc.pos.where((p) => p.id == g.poId).firstOrNull?.no ??
              'PO-${'${g.poId}'.padLeft(4, '0')}';
    Widget money(String label, String value, {Color? color}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: AppText.xs.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: Tone.faint,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppText.sm.copyWith(
              fontWeight: FontWeight.w700,
              color: color ?? Tone.ink,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
    return InkWell(
      onTap: () => openGrn(context, g.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.no,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.accent,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${g.invoiceNo} · ${fmtIsoDay(g.date)} · $po',
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Pill(m.payment.label, fg: fg, bg: bg),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                money('Total', formatInr(m.total)),
                money('Paid', formatInr(m.paid + m.debitNotes)),
                money(
                  'Balance',
                  formatInr(m.balance),
                  color: m.balance > 0 ? Tone.negative : Tone.positive,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
