import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../calendar/calendar_store.dart';
import '../checkout/checkout_store.dart' show DiscountType;
import '../checkout/checkout_widgets.dart'
    show
        BoxButton,
        CheckoutCard,
        FieldLabel,
        GlossyHeader,
        NumberBox,
        formatAmount;
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart'
    show ClientAvatar, PetChip, showFormSheet;
import '../session/session_store.dart';
import 'invoice_view_store.dart';
import 'invoices_screen.dart' show InvoiceStatusBadge;
import '../documents/pdf_viewer_screen.dart' show openPdf;
import 'receipt_view_screen.dart' show ShareRow;
import 'receipt_view_store.dart'
    show ShareChannel, ShareOption, shareChannelsProvider;
import '../checkout/invoice_edit.dart' show openInvoiceEdit;
import 'invoice_edit_history_screen.dart' show openInvoiceEditHistory;

/// Opens invoice [id] read-only; with [share], its Share sheet opens as
/// soon as it loads (the list's Send / Share).
void openInvoiceView(
  BuildContext context,
  int id, {
  String number = '',
  bool share = false,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        InvoiceViewScreen(invoiceId: id, number: number, share: share),
  ),
);

const _red = Color(0xFFB42318);
const viewStrip = Color(0xFFF8F9FB);

/// The web's checkout in view mode (`/invoices/{id}/view`) as a phone page:
/// the visit, one card per billing entity with its lines, the recorded
/// payments (with Correct source), the totals and the invoice status.
class InvoiceViewScreen extends ConsumerWidget {
  const InvoiceViewScreen({
    super.key,
    required this.invoiceId,
    this.number = '',
    this.share = false,
  });

  final int invoiceId;

  /// Open the Share sheet once the invoice has loaded.
  final bool share;

  /// Shown in the header until the invoice loads.
  final String number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = invoiceViewStore(invoiceId);
    final s = ref.watch(provider);
    final store = ref.read(provider.notifier);
    final inv = s.invoice;
    final no = inv?.number.isNotEmpty == true ? inv!.number : number;
    if (share) {
      ref.listen(provider, (prev, next) {
        final loaded = next.invoice;
        if (prev?.invoice == null && loaded != null && loaded.shareable) {
          _openShare(context, loaded);
        }
      });
    }

    final canEdit = inv != null && _canEdit(inv, ref);
    return Scaffold(
      backgroundColor: AppColors.slate50,
      // The page scrolls behind the pinned edit bar.
      extendBody: true,
      bottomNavigationBar: inv != null && (canEdit || inv.hasEditHistory)
          ? _EditBar(inv, canEdit: canEdit)
          : null,
      appBar: PageHeader(
        title: no.isEmpty ? 'Invoice' : 'Invoice #$no',
        showBack: true,
        actions: [
          // One Preview: the PDF, with Save, Print and Share to Client.
          if (inv != null)
            AppButton.negative(
              label: 'Preview',
              icon: LucideIcons.eye,
              size: AppButtonSize.small,
              onPressed: () => openPdf(
                context,
                inv.pdf,
                title: 'Invoice #${inv.number}',
                onShare:
                    inv.shareable &&
                        ref.read(
                          sessionStore.select(
                            (x) =>
                                x.can('invoices.share') ||
                                x.can('invoices.receipt.share'),
                          ),
                        )
                    ? (ctx) => _openShare(ctx, inv)
                    : null,
              ),
            ),
        ],
      ),
      body: inv == null
          ? ViewPlaceholder(
              loading: s.loading,
              error: s.error,
              onRetry: store.load,
            )
          // Inside the scaffold the bottom inset includes the pinned bar.
          : Builder(
              builder: (inner) => AppRefresh(
                onRefresh: store.load,
                child: ListView(
                  // Clear of the pinned bar and the phone's navigation bar.
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    pinnedBarInset(inner, 32),
                  ),
                  children: [
                    if (s.loading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: AppColors.action,
                          backgroundColor: AppColors.gray200,
                        ),
                      ),
                    _VisitCard(inv),
                    if (inv.entities.length > 1) ...[
                      const SizedBox(height: 16),
                      _CombinedEstimate(
                        pdf: inv.pdf,
                        title: 'Invoice #${inv.number}',
                      ),
                    ],
                    for (final e in s.allEntities) ...[
                      const SizedBox(height: 16),
                      _EntityCard(invoice: inv, entity: e),
                    ],
                    if (inv.entities.isEmpty && inv.lines.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _LinesCard(lines: inv.lines),
                    ],
                    const SizedBox(height: 16),
                    _CommandCenter(invoiceId: invoiceId),
                  ],
                ),
              ),
            ),
    );
  }
}

// ── The visit ─────────────────────────────────────────────

/// Three bands like the invoice list card: the invoice (number, status,
/// date and channel), who it's for, and a strip with the grand total.
class _VisitCard extends StatelessWidget {
  const _VisitCard(this.inv);

  final InvoiceView inv;

  @override
  Widget build(BuildContext context) {
    final meta = AppText.xs.copyWith(color: Tone.muted);
    final client = inv.clientName.isEmpty ? 'Anonymous' : inv.clientName;

    return Container(
      decoration: raisedSurface(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── The invoice ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        inv.number.isEmpty ? 'Invoice' : '#${inv.number}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.base.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InvoiceStatusBadge(inv.displayStatus),
                  ],
                ),
              ],
            ),
          ),

          // ── Who it's for ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Row(
              children: [
                ClientAvatar(name: client, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        client,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                      if (inv.clientPhone.isNotEmpty)
                        Text(
                          inv.clientPhone,
                          maxLines: 1,
                          style: meta.copyWith(fontFeatures: tabular),
                        ),
                    ],
                  ),
                ),
                if (inv.petName.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  PetChip(
                    name: inv.petName,
                    breed: inv.petBreed,
                    species: inv.petSpecies,
                    maxWidth: 140,
                  ),
                ],
              ],
            ),
          ),

          // ── When and how ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: ViewDetail(
                    label: 'VISIT DATE',
                    icon: LucideIcons.calendar,
                    value: inv.visitDate == null
                        ? '—'
                        : DateFormat('d MMM yyyy').format(inv.visitDate!),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: ViewDetail(
                    label: 'TIME',
                    icon: LucideIcons.clock3,
                    value: inv.visitTime == null
                        ? '—'
                        : DateFormat('hh:mm a').format(inv.visitTime!),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: ViewDetail(
                    label: 'CHANNEL',
                    icon: LucideIcons.radio,
                    value: inv.channel.isEmpty ? '—' : inv.channel,
                  ),
                ),
              ],
            ),
          ),

          // ── Comment / notes, shown even when empty ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('COMMENT / NOTES', style: viewLabel),
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(minHeight: 56),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Tone.wash,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Tone.hairline),
                  ),
                  child: Text(
                    inv.notes.isEmpty ? 'No notes for this visit.' : inv.notes,
                    style: AppText.xs.copyWith(
                      color: inv.notes.isEmpty ? Tone.faint : Tone.body,
                      fontStyle: inv.notes.isEmpty ? FontStyle.italic : null,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Grand total and due ──
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              color: viewStrip,
              border: Border(top: BorderSide(color: Tone.hairline)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: ViewFigure(
                    label: 'GRAND TOTAL',
                    value: formatAmount(inv.grandTotal),
                  ),
                ),
                if (inv.due > 0.004)
                  ViewFigure(
                    label: 'DUE',
                    value: formatAmount(inv.due),
                    color: _red,
                    end: true,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A labelled read-only value in a grey box, like the web's disabled
/// visit date, time and channel fields.
class ViewDetail extends StatelessWidget {
  const ViewDetail({
    super.key,
    required this.label,
    required this.value,
    this.icon,
  });

  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: viewLabel, maxLines: 1),
      const SizedBox(height: 6),
      Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Tone.wash,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Tone.hairline),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: Tone.muted),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Tone.body,
                  fontFeatures: tabular,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class ViewFigure extends StatelessWidget {
  const ViewFigure({
    super.key,
    required this.label,
    required this.value,
    this.color = Tone.ink,
    this.end = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool end;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Text(label, style: viewLabel),
      const SizedBox(height: 2),
      Text(
        value,
        style: AppText.lg.copyWith(
          fontWeight: FontWeight.w800,
          color: color,
          fontFeatures: tabular,
        ),
      ),
    ],
  );
}

final viewLabel = AppText.xs.copyWith(
  fontSize: 10.5,
  fontWeight: FontWeight.w700,
  letterSpacing: 0.8,
  color: Tone.faint,
);

/// Two or more ledgers: the web offers one combined estimate to print.
class _CombinedEstimate extends StatelessWidget {
  const _CombinedEstimate({required this.pdf, required this.title});

  final String pdf;
  final String title;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
    decoration: BoxDecoration(
      color: Tone.selectedWash,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFDCE1FB)),
    ),
    child: Row(
      children: [
        const Icon(LucideIcons.layers, size: 16, color: Tone.accent),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Combined estimate across all ledgers',
            style: AppText.xs.copyWith(
              fontWeight: FontWeight.w600,
              color: Tone.body,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Print combined estimate',
          onPressed: () => openPdf(context, pdf, title: title),
          icon: const Icon(LucideIcons.printer, size: 18, color: Tone.accent),
        ),
      ],
    ),
  );
}

// ── Ledgers ───────────────────────────────────────────────

/// A billing entity as checkout's ledger card, read-only.
class _EntityCard extends StatelessWidget {
  const _EntityCard({required this.invoice, required this.entity});

  final InvoiceView invoice;
  final InvoiceEntity entity;

  @override
  Widget build(BuildContext context) {
    final e = entity;
    final white = AppColors.white;
    final lines = invoice.linesOf(e);
    return CheckoutCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlossyHeader(
            colors: [e.isGst ? AppColors.ledgerGst : AppColors.ledgerExempt],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.lg.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    e.isGst ? 'Taxable Ledger' : 'Exempt Ledger',
                    if (e.number.isNotEmpty) '#${e.number}',
                  ].join('  ·  '),
                  style: AppText.sm.copyWith(
                    fontSize: 13,
                    color: white.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        e.isGst ? 'GST' : 'EXEMPT',
                        style: AppText.xs.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Material(
                      color: white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => openPdf(
                          context,
                          invoice.pdfOf(e),
                          title: e.number.isNotEmpty
                              ? 'Invoice #${e.number}'
                              : '${e.name} Invoice',
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(
                            LucideIcons.printer,
                            size: 20,
                            color: white,
                            semanticLabel: 'Print ${e.name}',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'SUBTOTAL',
                              style: AppText.xs.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                                color: white.withValues(alpha: 0.8),
                              ),
                            ),
                            Text(
                              formatAmount(invoice.subtotalOf(e)),
                              style: AppText.xxl.copyWith(
                                fontWeight: FontWeight.w800,
                                color: white,
                                fontFeatures: tabular,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (e.nullified)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Tone.negativeWash,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Tone.negativeBorder),
              ),
              child: Text(
                e.number.isEmpty
                    ? 'This entity invoice was nullified.'
                    : 'Invoice #${e.number} was nullified.',
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w600,
                  color: _red,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: lines.isEmpty
                ? Text(
                    'No items on this ledger.',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  )
                : _Lines(lines: lines, isGst: e.isGst),
          ),
        ],
      ),
    );
  }
}

/// Lines with no billing entity to group them (older invoices).
class _LinesCard extends StatelessWidget {
  const _LinesCard({required this.lines});

  final List<InvoiceLine> lines;

  @override
  Widget build(BuildContext context) => CheckoutCard(
    padding: const EdgeInsets.all(14),
    child: _Lines(lines: lines, isGst: false),
  );
}

class _Lines extends StatelessWidget {
  const _Lines({required this.lines, required this.isGst});

  final List<InvoiceLine> lines;
  final bool isGst;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, l) in lines.indexed) ...[
        if (i > 0) const SizedBox(height: 10),
        _LineRow(line: l, isGst: isGst),
      ],
    ],
  );
}

/// One billed service or product, every field the web's line row shows,
/// read-only: name, staff and prepaid mark; then Qty, Unit, MRP, Rate,
/// Discount, GST % and SAC/HSN; then Gross, Net, GST and the line total.
class _LineRow extends ConsumerWidget {
  const _LineRow({required this.line, required this.isGst});

  final InvoiceLine line;
  final bool isGst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = line;
    final staff = l.staffId == null
        ? null
        : ref.watch(calendarStore.select((s) => s.staffById(l.staffId!)));
    final qty = l.qty == l.qty.roundToDouble()
        ? l.qty.toInt().toString()
        : l.qty.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    final fixed = l.discountType == DiscountType.fixed;
    final code = l.isProduct ? 'HSN' : 'SAC';
    final cells = <(String, String)>[
      ('QTY', qty),
      if (l.isProduct) ('UNIT', l.unit.isEmpty ? '—' : l.unit),
      ('MRP', l.mrp == null ? '—' : formatAmount(l.mrp!)),
      ('RATE', formatAmount(l.rate)),
      (
        fixed ? 'DISCOUNT (₹)' : 'DISCOUNT (%)',
        l.prepaid
            ? '—'
            : fixed
            ? formatAmount(l.discount)
            : _pct(l.discount),
      ),
      ('GST %', _pct(l.gst)),
      (code, l.hsn.isEmpty ? '—' : l.hsn),
    ];
    final meta = AppText.xs.copyWith(color: Tone.muted);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      l.isProduct
                          ? LucideIcons.package
                          : LucideIcons.stethoscope,
                      size: 15,
                      color: Tone.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        [l.name, if (l.batch.isNotEmpty) l.batch].join(' - '),
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w600,
                          color: Tone.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                if (staff != null || l.prepaid) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (staff != null)
                        ViewTag(
                          icon: LucideIcons.userRound,
                          text: staff.name,
                          fg: const Color(0xFFB45309),
                          bg: const Color(0xFFFFFBEB),
                        ),
                      if (l.prepaid)
                        const ViewTag(
                          icon: LucideIcons.zap,
                          text: 'Pre-paid in FurrCrew App',
                          fg: Color(0xFF4338CA),
                          bg: Color(0xFFE0E7FF),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, c) {
                    // Three cells a row on a phone, like the web's inputs.
                    final w = (c.maxWidth - 16) / 3;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (label, value) in cells)
                          SizedBox(
                            width: w,
                            child: ViewCell(label: label, value: value),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: const BoxDecoration(
              color: viewStrip,
              border: Border(top: BorderSide(color: Tone.hairline)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 2,
                    children: [
                      Text(
                        'GROSS ${formatAmount(l.gross)}',
                        style: meta.copyWith(fontFeatures: tabular),
                      ),
                      Text(
                        'NET ${formatAmount(l.net(isGst))}',
                        style: meta.copyWith(fontFeatures: tabular),
                      ),
                      if (isGst)
                        Text(
                          'GST ${formatAmount(l.gstAmount(isGst))} (${_pct(l.gst)})',
                          style: meta.copyWith(fontFeatures: tabular),
                        ),
                      if (l.discountAmount > 0.004)
                        Text(
                          'DISC −${formatAmount(l.discountAmount)}',
                          style: meta.copyWith(
                            color: Tone.positive,
                            fontFeatures: tabular,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Total ${formatAmount(l.total)}',
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w800,
                    color: Tone.ink,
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

/// A greyed, read-only field: label over its value.
class ViewCell extends StatelessWidget {
  const ViewCell({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: viewLabel.copyWith(fontSize: 10, color: Tone.muted),
      ),
      const SizedBox(height: 4),
      Container(
        height: 34,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: Tone.wash,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Tone.hairline),
        ),
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.xs.copyWith(
            fontWeight: FontWeight.w600,
            color: Tone.body,
            fontFeatures: tabular,
          ),
        ),
      ),
    ],
  );
}

class ViewTag extends StatelessWidget {
  const ViewTag({
    super.key,
    required this.icon,
    required this.text,
    required this.fg,
    required this.bg,
  });

  final IconData icon;
  final String text;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11, color: fg),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.xs.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
      ],
    ),
  );
}

String _pct(double v) =>
    '${v == v.roundToDouble() ? v.toInt() : v.toStringAsFixed(2)}%';

// ── Payment command center ────────────────────────────────

/// The web's Payment Command Center in view mode: the grand total, the
/// overall discount and due as saved (greyed, not editable), then the
/// recorded payments, the summary and breakdown, and the invoice status.
class _CommandCenter extends ConsumerWidget {
  const _CommandCenter({required this.invoiceId});

  final int invoiceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inv = ref.watch(invoiceViewStore(invoiceId)).invoice!;
    return CheckoutCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlossyHeader(
            colors: const [AppColors.blue700, AppColors.indigo900],
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      LucideIcons.receiptText,
                      size: 16,
                      color: AppColors.blue200,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'PAYMENT COMMAND CENTER',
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
                  'GRAND TOTAL',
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
                    formatAmount(inv.grandTotal),
                    style: AppText.xxl.copyWith(
                      fontSize: 38,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.white,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Locked(
                  label: 'Overall Discount',
                  value: inv.overallDiscount,
                  target: inv.discountTarget,
                  splits: {
                    for (final e in inv.entities)
                      if (inv.discountOf(e) > 0) e: inv.discountOf(e),
                  },
                  tint: AppColors.green600,
                  tintBg: AppColors.green50,
                  multi: inv.entities.length > 1,
                ),
                const SizedBox(height: 22),
                _Locked(
                  label: 'Overall Due',
                  value: inv.due,
                  target: inv.dueTarget,
                  splits: {
                    for (final e in inv.entities)
                      if (e.balanceDue > 0.004) e: e.balanceDue,
                  },
                  tint: AppColors.blue600,
                  tintBg: AppColors.blue50,
                  multi: inv.entities.length > 1,
                ),
                const SizedBox(height: 22),
                _PaymentsCard(invoiceId: invoiceId),
                const Divider(height: 36, color: Tone.hairline),
                _TotalsCard(invoiceId: invoiceId),
                const SizedBox(height: 16),
                _StatusCard(inv),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A command-center field as saved: the amount in a greyed box, where it
/// was applied, and each ledger's part when more than one ledger has one.
class _Locked extends StatelessWidget {
  const _Locked({
    required this.label,
    required this.value,
    required this.target,
    required this.splits,
    required this.tint,
    required this.tintBg,
    required this.multi,
  });

  final String label;
  final double value;
  final String target;
  final Map<InvoiceEntity, double> splits;
  final Color tint;
  final Color tintBg;
  final bool multi;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FieldLabel(label),
      NumberBox(
        fieldId: 'view-$label',
        value: value,
        enabled: false,
        toggleLabel: '₹',
        onChanged: (_) {},
      ),
      if (multi) ...[
        const SizedBox(height: 8),
        BoxButton(
          text: target.isEmpty ? 'Not Applied' : target,
          icon: LucideIcons.target,
          white: true,
          onTap: null,
        ),
      ],
      if (multi && splits.length > 1)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.slate50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.slate100),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: FieldLabel('Entities', color: Tone.faint)),
                  Text(
                    'Total: ${formatAmount(value)}',
                    style: AppText.xs.copyWith(fontSize: 10, color: Tone.faint),
                  ),
                ],
              ),
              for (final MapEntry(key: e, value: v) in splits.entries)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tintBg,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          e.name.isEmpty ? 'E' : e.name[0].toUpperCase(),
                          style: AppText.xs.copyWith(
                            fontWeight: FontWeight.w700,
                            color: tint,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          e.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xs.copyWith(
                            fontWeight: FontWeight.w600,
                            color: Tone.body,
                          ),
                        ),
                      ),
                      Text(
                        formatAmount(v),
                        style: AppText.xs.copyWith(
                          fontWeight: FontWeight.w600,
                          color: Tone.muted,
                          fontFeatures: tabular,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

/// A part of the command center under its small uppercase label.
class _Titled extends StatelessWidget {
  const _Titled({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [FieldLabel(title), const SizedBox(height: 4), child],
  );
}

// ── Payments ──────────────────────────────────────────────

class ViewSection extends StatelessWidget {
  const ViewSection({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: raisedSurface(radius: 16),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: Tone.body),
            const SizedBox(width: 8),
            Text(
              title,
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w700,
                color: Tone.ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _PaymentsCard extends ConsumerWidget {
  const _PaymentsCard({required this.invoiceId});

  final int invoiceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(invoiceViewStore(invoiceId));
    final inv = s.invoice!;
    final canCorrect = ref.watch(
      sessionStore.select((x) => x.can('invoices.manage.all')),
    );
    return _Titled(
      title: 'Payments',
      child: inv.payments.isEmpty
          ? Text(
              'No recorded payments.',
              style: AppText.xs.copyWith(color: Tone.muted),
            )
          : Column(
              children: [
                for (final (i, p) in inv.payments.indexed) ...[
                  if (i > 0) const Divider(height: 20, color: Tone.hairline),
                  _PaymentRow(
                    payment: p,
                    onCorrect:
                        !inv.readOnly &&
                            canCorrect &&
                            p.completed &&
                            p.sourceId != null &&
                            !p.multiSource &&
                            s.sourcesFor(p).isNotEmpty
                        ? () => _openCorrectSource(context, ref, invoiceId, p)
                        : null,
                  ),
                ],
              ],
            ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment, this.onCorrect});

  final InvoicePayment payment;
  final VoidCallback? onCorrect;

  @override
  Widget build(BuildContext context) {
    final p = payment;
    final dot = p.voided
        ? Tone.faint
        : p.refunded
        ? _red
        : Tone.positive;
    final meta = [
      if (p.date != null) DateFormat('d MMM yyyy').format(p.date!),
      if (p.reference.isNotEmpty) 'Ref ${p.reference}',
    ].join('  ·  ');
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${p.label.toUpperCase()}${p.voided ? ' · VOIDED' : ''}',
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: p.voided ? Tone.muted : Tone.ink,
                  decoration: p.voided ? TextDecoration.lineThrough : null,
                ),
              ),
              if (meta.isNotEmpty)
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(
                    color: Tone.muted,
                    fontFeatures: tabular,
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
              formatAmount(p.amount),
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w800,
                color: p.refunded ? _red : Tone.ink,
                fontFeatures: tabular,
              ),
            ),
            if (onCorrect != null)
              InkWell(
                onTap: onCorrect,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  child: Text(
                    'Correct source',
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Tone.accent,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// "Void and replace receipt": the receipt is voided (kept in the audit
/// trail) and a replacement is recorded against the chosen source.
Future<void> _openCorrectSource(
  BuildContext context,
  WidgetRef ref,
  int invoiceId,
  InvoicePayment p,
) async {
  final id = 'correct-source-${p.id}';
  final draft = ref.read(draftStore(id).notifier)
    ..reset({'source': p.sourceId, 'reference': p.reference});
  final store = ref.read(invoiceViewStore(invoiceId).notifier);
  final sources = ref.read(invoiceViewStore(invoiceId)).sourcesFor(p);

  await showFormSheet<void>(
    context,
    title: 'Void and replace receipt',
    subtitle: '${p.label} · ${formatAmount(p.amount)}',
    icon: LucideIcons.repeat,
    primary: 'Void and Replace',
    canSubmit: () {
      final d = ref.read(draftStore(id));
      return d['saving'] != true &&
          d['source'] != null &&
          '${d['reason'] ?? ''}'.trim().isNotEmpty;
    },
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      final source = d['source'] as int?;
      final reason = '${d['reason'] ?? ''}'.trim();
      if (d['saving'] == true) return;
      if (source == null || reason.isEmpty) {
        draft.set(
          'error',
          'Select a replacement source and enter the correction reason.',
        );
        return;
      }
      draft.setAll({'saving': true, 'error': null});
      final err = await store.correctSource(
        p,
        sourceId: source,
        reason: reason,
        reference: '${d['reference'] ?? ''}',
      );
      if (!context.mounted) return;
      if (err != null) {
        draft.setAll({'saving': false, 'error': err});
        return;
      }
      Navigator.of(context).pop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        final saving = d['saving'] == true;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'The original receipt remains in the audit trail as Voided '
              'and a corrected replacement receipt is created.',
              style: AppText.xs.copyWith(color: Tone.muted),
            ),
            const SizedBox(height: 14),
            if (d['error'] case final String e)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(e, style: AppText.sm.copyWith(color: _red)),
              ),
            AppDropdown<int>(
              label: 'Payment source',
              required: true,
              enabled: !saving,
              value: d['source'] as int?,
              hint: 'Select payment source',
              options: [
                for (final x in sources)
                  DropOption(
                    x.id,
                    x.label,
                    subtitle: x.modeName.isEmpty || x.modeName == x.label
                        ? null
                        : x.modeName,
                  ),
              ],
              onChanged: (v) => draft.setAll({'source': v, 'error': null}),
            ),
            const SizedBox(height: 12),
            AppInput(
              label: 'Transaction reference',
              initialValue: p.reference,
              hint: 'Optional',
              enabled: !saving,
              onChanged: (v) => draft.set('reference', v),
            ),
            const SizedBox(height: 12),
            AppInput(
              label: 'Reason',
              required: true,
              hint: 'Why is the source being corrected?',
              maxLines: 3,
              maxLength: 255,
              enabled: !saving,
              onChanged: (v) => draft.setAll({'reason': v, 'error': null}),
            ),
          ],
        );
      },
    ),
  );
}

// ── Totals ────────────────────────────────────────────────

class _TotalsCard extends ConsumerWidget {
  const _TotalsCard({required this.invoiceId});

  final int invoiceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inv = ref.watch(invoiceViewStore(invoiceId)).invoice!;
    final open = ref.watch(
      draftStore('invoice-view-$invoiceId').select((d) => d['breakdown']),
    );
    final advance = inv.advanceApplied;
    return _Titled(
      title: 'Summary',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (advance > 0.004) ...[
            ViewRow('Total before credit', formatAmount(inv.total)),
            ViewRow(
              'Advance / Credit Applied',
              '−${formatAmount(advance)}',
              color: Tone.positive,
            ),
          ],
          ViewRow('Grand total', formatAmount(inv.grandTotal), strong: true),
          if (inv.entities.isNotEmpty) ...[
            const Divider(height: 20, color: Tone.hairline),
            InkWell(
              onTap: () => ref
                  .read(draftStore('invoice-view-$invoiceId').notifier)
                  .set('breakdown', open != true),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text('BREAKDOWN', style: viewLabel)),
                    Icon(
                      open == true
                          ? LucideIcons.chevronUp
                          : LucideIcons.chevronDown,
                      size: 15,
                      color: Tone.faint,
                    ),
                  ],
                ),
              ),
            ),
            if (open == true)
              for (final e in inv.entities)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.only(left: 10),
                  decoration: const BoxDecoration(
                    border: Border(
                      left: BorderSide(color: Tone.hairline, width: 2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (inv.entities.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(e.name.toUpperCase(), style: viewLabel),
                        ),
                      ViewRow('Subtotal', formatAmount(inv.subtotalOf(e))),
                      ViewRow('Discount', formatAmount(inv.discountOf(e))),
                      ViewRow('Total', formatAmount(inv.totalOf(e))),
                      ViewRow('Due', formatAmount(e.balanceDue)),
                      if (e.advanceApplied > 0.004)
                        ViewRow(
                          'Advance / Credit Applied',
                          '−${formatAmount(e.advanceApplied)}',
                          color: Tone.positive,
                        ),
                      ViewRow(
                        'Grand Total',
                        formatAmount(
                          (inv.totalOf(e) - e.advanceApplied).clamp(
                            0,
                            double.infinity,
                          ),
                        ),
                        strong: true,
                      ),
                    ],
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class ViewRow extends StatelessWidget {
  const ViewRow(
    this.label,
    this.value, {
    super.key,
    this.color,
    this.strong = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final style = (strong ? AppText.sm : AppText.xs).copyWith(
      fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
      color: color ?? (strong ? Tone.ink : Tone.body),
      fontFeatures: tabular,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

// ── Status and actions ────────────────────────────────────

class _StatusCard extends ConsumerWidget {
  const _StatusCard(this.inv);

  final InvoiceView inv;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: viewStrip,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Tone.hairline),
          ),
          child: Row(
            children: [
              Expanded(child: Text('INVOICE STATUS', style: viewLabel)),
              Text(
                inv.displayStatus,
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: inv.nullified ? _red : Tone.ink,
                ),
              ),
            ],
          ),
        ),
        if (inv.nullified && inv.nullifyReason.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Tone.negativeWash,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Tone.negativeBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('REASON', style: viewLabel.copyWith(color: _red)),
                const SizedBox(height: 4),
                Text(
                  inv.nullifyReason,
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF7A271A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Edit Invoice is offered on an invoice that's still open, to staff who
/// may edit invoices.
bool _canEdit(InvoiceView inv, WidgetRef ref) =>
    !inv.readOnly &&
    !inv.nullified &&
    inv.flowCanEdit &&
    ref.watch(
      sessionStore.select(
        (s) => s.can('invoices.edit') || s.can('clients.receipts.edit'),
      ),
    );

/// Pinned to the bottom: View Edit History on the left, Edit Invoice on
/// the right. Either one alone takes the whole width.
class _EditBar extends ConsumerWidget {
  const _EditBar(this.inv, {required this.canEdit});

  final InvoiceView inv;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PinnedActionBar(
    child: Row(
      children: [
        if (inv.hasEditHistory)
          Expanded(
            child: AppButton.negative(
              label: 'View Edit History',
              icon: LucideIcons.history,
              expand: true,
              onPressed: () =>
                  openInvoiceEditHistory(context, inv.id, number: inv.number),
            ),
          ),
        if (inv.hasEditHistory && canEdit) const SizedBox(width: 12),
        if (canEdit)
          Expanded(
            child: AppButton.positive(
              label: 'Edit Invoice',
              icon: LucideIcons.pencil,
              expand: true,
              onPressed: () =>
                  openInvoiceEdit(context, ref, inv.id, number: inv.number),
            ),
          ),
      ],
    ),
  );
}

class ViewPlaceholder extends StatelessWidget {
  const ViewPlaceholder({
    super.key,
    required this.loading,
    required this.error,
    required this.onRetry,
    this.icon = LucideIcons.fileX,
    this.empty = 'Invoice not found.',
  });

  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final IconData icon;
  final String empty;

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
            Icon(icon, size: 44, color: AppColors.gray300),
            const SizedBox(height: 12),
            Text(
              error ?? empty,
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

// ── Share ─────────────────────────────────────────────────

/// "Share to Client" (the web's share drawer): what to send when there's
/// a prescription, then one row per channel, each sent on its own.
Future<void> _openShare(BuildContext context, InvoiceView inv) {
  final id = 'invoice-share-${inv.id}';
  final container = ProviderScope.containerOf(context);
  container.read(draftStore(id).notifier).reset({
    'type': inv.hasRx ? 'Both' : 'Invoice',
    'shared': <ShareChannel>{},
  });
  ShareOption option(ShareChannel c) => switch (c) {
    ShareChannel.sms || ShareChannel.whatsApp =>
      inv.clientPhone.isEmpty
          ? const ShareOption(available: false, reason: 'No phone number')
          : ShareOption(available: true, recipient: inv.clientPhone),
    ShareChannel.email =>
      inv.clientEmail.isEmpty
          ? const ShareOption(available: false, reason: 'No email address')
          : ShareOption(available: true, recipient: inv.clientEmail),
    ShareChannel.push => const ShareOption(
      available: true,
      recipient: "On the client's FurrCrew app",
    ),
  };
  return showFormSheet<void>(
    context,
    title: 'Share to Client',
    icon: LucideIcons.send,
    tall: false,
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        final draft = ref.read(draftStore(id).notifier);
        final type = d['type'] as String? ?? 'Invoice';
        final sharing = d['sharing'] as ShareChannel?;
        final shared = d['shared'] as Set<ShareChannel>? ?? const {};
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (inv.hasRx) ...[
              AppDropdown<String>(
                label: 'Share',
                value: type,
                enabled: sharing == null,
                options: const [
                  DropOption('Both', 'Invoice & Prescription'),
                  DropOption('Invoice', 'Invoice'),
                  DropOption('Rx', 'Prescription'),
                ],
                onChanged: (v) =>
                    draft.setAll({'type': v, 'shared': <ShareChannel>{}}),
              ),
              const SizedBox(height: 14),
            ],
            Container(
              decoration: raisedSurface(radius: 16),
              child: Column(
                children: [
                  for (final (i, c)
                      in ref.watch(shareChannelsProvider).indexed) ...[
                    if (i > 0) const Divider(height: 1, color: Tone.hairline),
                    ShareRow(
                      channel: c,
                      option: option(c),
                      busy: sharing == c,
                      done: shared.contains(c),
                      locked: sharing != null,
                      onSend: () async {
                        draft.set('sharing', c);
                        final err = await ref
                            .read(invoiceViewStore(inv.id).notifier)
                            .share(
                              c,
                              invoice: type != 'Rx',
                              rx: type != 'Invoice',
                            );
                        draft.setAll({
                          'sharing': null,
                          if (err == null) 'shared': {...shared, c},
                        });
                        if (err != null && context.mounted) {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(SnackBar(content: Text(err)));
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}
