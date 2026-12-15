import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/documents/pdf_store.dart' show pdfToolsProvider;
import '../data/garage_models.dart';
import 'grn_detail_screen.dart';
import 'grn_form.dart';
import 'inventory_data.dart' show fmtIsoDay;
import 'procurement_data.dart';
import 'purchase_order_form.dart';
import 'purchase_orders_screen.dart' show downloadPo;
import 'supplier_detail_screen.dart';

/// Purchase order detail (the dashboard's `/inventory/purchase-orders/:id`):
/// number and status; supplier, PO date, created and terms; remarks; the
/// "editing restricted" note once GRNs are linked; four numbers; the lines
/// with ordered against received; and the GRNs raised against it. Edit
/// (drafts), Cancel PO, Download PO, Send to Supplier (drafts) and Create
/// GRN (open POs).

void openPurchaseOrder(BuildContext context, int id) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PurchaseOrderDetailScreen(id: id),
      ),
    );

/// The web's `PoShareDialog`: email or WhatsApp the supplier, or open the
/// PDF.
Future<void> showPoShare(
  BuildContext context,
  WidgetRef ref,
  PurchaseOrder po,
) {
  final proc = ref.read(procurementProvider);
  final s = proc.supplier(po.supplierId);
  final total = NumberFormat.decimalPattern('en_IN').format(poMath(po).total);
  final n = po.items.length;
  final text =
      'Hello ${s?.contact ?? s?.name ?? ''}, please find our purchase order '
      '${po.no} dated ${po.date} for $n item${n == 1 ? '' : 's'}, total '
      '₹$total. Kindly confirm the delivery date.';
  final tools = ref.read(pdfToolsProvider);
  return showActionMenu(
    context,
    title: 'Share PO ${po.no}',
    subtitle: 'Send this PO directly to ${s?.name ?? 'the supplier'}:',
    actions: [
      MenuAction('Email', LucideIcons.mail, () {
        if (s?.email == null) {
          toast(context, 'Add an email address to this supplier first');
          return;
        }
        tools.openLink(
          'mailto:${s!.email}?subject='
          '${Uri.encodeComponent('Purchase Order ${po.no}')}'
          '&body=${Uri.encodeComponent(text)}',
        );
      }),
      MenuAction('WhatsApp', LucideIcons.messageCircle, () {
        if (s?.phone == null) {
          toast(context, 'Add a mobile number to this supplier first');
          return;
        }
        tools.openLink(
          'https://wa.me/91${s!.phone}?text=${Uri.encodeComponent(text)}',
        );
      }),
      MenuAction(
        'Download PDF',
        LucideIcons.download,
        () => downloadPo(context, po),
      ),
    ],
  );
}

/// Opens the New GRN form for [poId]; then the GRN it saved.
Future<void> createGrnFor(BuildContext context, int poId) async {
  final g = await openGrnForm(context, poId: poId);
  if (g != null && context.mounted) openGrn(context, g.id);
}

class PurchaseOrderDetailScreen extends ConsumerWidget {
  const PurchaseOrderDetailScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proc = ref.watch(procurementProvider);
    final po = proc.po(id);
    if (po == null) {
      return const Scaffold(
        backgroundColor: Tone.canvas,
        body: Column(
          children: [
            PageHeader(title: 'Purchase Orders', showBack: true),
            Expanded(
              child: Center(
                child: EmptyNote(
                  icon: LucideIcons.shoppingCart,
                  text: 'Purchase order not found',
                ),
              ),
            ),
          ],
        ),
      );
    }
    final s = proc.supplier(po.supplierId);
    final st = proc.poStatus(po);
    final (pbg, pfg) = poColors(st);
    final m = poMath(po);
    final grns = proc.grnsOfPo(po.id);
    final drafts = [
      for (final g in proc.grns)
        if (g.poId == po.id && g.draft) g,
    ];
    final linked = [...grns, ...drafts];
    final canReceive = st == PoStatus.sent || st == PoStatus.partial;
    final received = grns.fold(0.0, (t, g) => t + proc.grnMath(g).total);
    var pending = 0.0;
    if (canReceive) {
      for (final i in po.items) {
        pending += poItemMath(
          qty: proc.remainingPacks(po, i),
          rate: i.rate,
          discPct: i.discPct,
          gst: i.gst,
        ).amount;
      }
    }
    final fullyIn = po.items
        .where((i) => proc.receivedPacks(po, i) >= i.qty)
        .length;
    final store = ref.read(procurementStore.notifier);

    void send() {
      store.setPoStatus(po.id, 'SENT');
      toast(context, '${po.no} marked as sent');
      showPoShare(context, ref, po.withStatus('SENT'));
    }

    Future<void> cancel() async {
      final n = grns.length;
      final ok = await showConfirmSheet(
        context,
        title: 'Cancel Purchase Order',
        message: n > 0
            ? 'Cancel ${po.no}? Goods already received on $n '
                  'GRN${n == 1 ? '' : 's'} stay in stock; nothing more will '
                  'be expected.'
            : 'Are you sure you want to cancel ${po.no}? This action cannot '
                  'be undone.',
        icon: LucideIcons.ban,
        yes: 'Yes, Cancel PO',
        no: 'No, Keep It',
      );
      if (!ok || !context.mounted) return;
      store.setPoStatus(po.id, 'CANCELLED');
      toast(
        context,
        '${po.no} cancelled'
        '${n > 0 ? ' — stock already received stays in inventory' : ''}',
      );
    }

    void more() => showActionMenu(
      context,
      title: po.no,
      subtitle: s?.name,
      actions: [
        if (st == PoStatus.draft)
          MenuAction(
            'Edit',
            LucideIcons.pencil,
            () => openPurchaseOrderForm(context, editing: po),
          ),
        if (st == PoStatus.draft)
          MenuAction('Send to Supplier', LucideIcons.send, send),
        if (canReceive)
          MenuAction(
            'Create GRN',
            LucideIcons.plus,
            () => createGrnFor(context, po.id),
          ),
        if (st != PoStatus.draft)
          MenuAction(
            'Share with Supplier',
            LucideIcons.share2,
            () => showPoShare(context, ref, po),
          ),
        MenuAction(
          'Download PO',
          LucideIcons.download,
          () => downloadPo(context, po),
        ),
        if (st == PoStatus.draft || canReceive)
          MenuAction('Cancel PO', LucideIcons.ban, cancel, danger: true),
      ],
    );

    return Scaffold(
      backgroundColor: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            title: po.no,
            subtitle: 'Purchase Order',
            showBack: true,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.ellipsisVertical,
                tooltip: 'More',
                onTap: more,
              ),
              if (st == PoStatus.draft) ...[
                const SizedBox(width: 8),
                AppButton.positive(
                  label: 'Send',
                  icon: LucideIcons.send,
                  size: AppButtonSize.small,
                  onPressed: send,
                ),
              ] else if (canReceive) ...[
                const SizedBox(width: 8),
                AppButton.positive(
                  label: 'Create GRN',
                  icon: LucideIcons.plus,
                  size: AppButtonSize.small,
                  onPressed: () => createGrnFor(context, po.id),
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
                            po.no,
                            style: AppText.lg.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Tone.ink,
                            ),
                          ),
                          Pill(st.label, fg: pfg, bg: pbg),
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
                                s.name,
                                style: AppText.sm.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: Tone.accent,
                                ),
                              ),
                            )
                          else
                            Text('—', style: AppText.sm),
                          for (final t in [
                            'PO Date ${fmtIsoDay(po.date)}',
                            'Created ${fmtStamp(po.createdAt)}',
                            if (s?.terms != null) s!.terms!,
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
                      if (po.remarks != null) ...[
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
                            po.remarks!,
                            style: AppText.sm.copyWith(color: Tone.body),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (linked.isNotEmpty && st != PoStatus.cancelled) ...[
                  const SizedBox(height: 12),
                  const WarnNote(
                    title: 'Editing restricted — linked GRNs.',
                    text:
                        "This PO already has goods received against it, so "
                        "its lines can't change. Raise a new PO for anything "
                        'extra.',
                  ),
                ],
                const SizedBox(height: 12),

                // ── Metrics ──
                MetricGrid(
                  cells: [
                    DetailMetric(
                      icon: LucideIcons.layers,
                      label: 'Line Items',
                      value: '${po.items.length}',
                      sub: '$fullyIn fully received',
                    ),
                    DetailMetric(
                      icon: LucideIcons.indianRupee,
                      label: 'PO Value',
                      value: formatInr(m.total),
                      sub: '${formatInr(m.net)} + ${formatInr(m.gst)} GST',
                    ),
                    DetailMetric(
                      icon: LucideIcons.packageCheck,
                      label: 'Received',
                      value: formatInr(received),
                      sub: '${grns.length} GRN${grns.length == 1 ? '' : 's'}',
                    ),
                    DetailMetric(
                      icon: LucideIcons.truck,
                      label: 'Pending',
                      value: formatInr(pending),
                      sub: switch (st) {
                        PoStatus.cancelled => 'Order cancelled',
                        PoStatus.received => 'Fully received',
                        _ => 'Still to be received',
                      },
                      warn: pending > 0,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Line Items ──
                DetailSection(
                  title: 'Line Items',
                  count: po.items.length,
                  children: [
                    for (final i in po.items)
                      _PoLine(
                        item: i,
                        proc: proc,
                        po: po,
                        showReceived: st != PoStatus.draft,
                      ),
                    Container(
                      color: const Color(0xFFF8F9FC),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Total (incl. ${formatInr(m.gst)} GST)',
                              style: AppText.sm.copyWith(
                                fontWeight: FontWeight.w600,
                                color: Tone.muted,
                              ),
                            ),
                          ),
                          Text(
                            formatInr(m.total),
                            style: AppText.base.copyWith(
                              fontWeight: FontWeight.w800,
                              color: Tone.accent,
                              fontFeatures: tabular,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Linked GRNs ──
                DetailSection(
                  title: 'Linked GRNs',
                  count: linked.length,
                  action: canReceive
                      ? ('+ Create GRN', () => createGrnFor(context, po.id))
                      : null,
                  empty: canReceive
                      ? 'Nothing received yet. Create a GRN when the goods '
                            'arrive.'
                      : 'No GRNs linked to this PO.',
                  children: [
                    for (final g in linked)
                      () {
                        final gm = proc.grnMath(g);
                        final (bg, fg) = grnPayColors(gm.payment);
                        return DetailRow(
                          onTap: () => openGrn(context, g.id),
                          title: g.no,
                          sub:
                              '${g.invoiceNo.isEmpty ? '—' : g.invoiceNo} · '
                              '${fmtIsoDay(g.date)} · ${g.batches.length} '
                              'item${g.batches.length == 1 ? '' : 's'}',
                          amount: formatInr(gm.total),
                          pill: g.draft
                              ? const Pill(
                                  'Draft',
                                  fg: Color(0xFF854D0E),
                                  bg: Color(0xFFFEF9C3),
                                )
                              : Pill(gm.payment.label, fg: fg, bg: bg),
                        );
                      }(),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A PO line on the phone: name, code, qty × rate − disc · GST, how much
/// has arrived (green all, amber some, grey none) and the amount.
class _PoLine extends StatelessWidget {
  const _PoLine({
    required this.item,
    required this.proc,
    required this.po,
    required this.showReceived,
  });

  final PoItem item;
  final ProcurementState proc;
  final PurchaseOrder po;
  final bool showReceived;

  @override
  Widget build(BuildContext context) {
    final i = item;
    final p = proc.inv.product(i.productId);
    final x = poItemMath(
      qty: i.qty,
      rate: i.rate,
      discPct: i.discPct,
      gst: i.gst,
    );
    final got = proc.receivedPacks(po, i);
    String q(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
    final gotColor = got >= i.qty
        ? Tone.positive
        : got > 0
        ? const Color(0xFFD97706)
        : Tone.faint;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p?.name ?? i.productId,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p?.code ?? '',
                  style: AppText.xs.copyWith(
                    color: Tone.muted,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${q(i.qty)} ${p?.packUom ?? ''} × ${formatInr(i.rate)}'
                  '${i.discPct > 0 ? ' − ${q(i.discPct)}%' : ''} · GST '
                  '${q(i.gst)}%',
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
                if (showReceived) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Received ${q(got)} of ${q(i.qty)}',
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w700,
                      color: gotColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            formatInr(x.amount),
            style: AppText.sm.copyWith(
              fontWeight: FontWeight.w700,
              color: Tone.ink,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}
