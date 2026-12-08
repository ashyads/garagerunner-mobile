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
import '../calendar/calendar_store.dart';
import '../checkout/checkout_store.dart' show DiscountType;
import '../checkout/checkout_widgets.dart'
    show CheckoutCard, GlossyHeader, formatAmount;
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart'
    show ClientAvatar, PetChip, showFormSheet;
import '../session/session_store.dart';
import 'invoice_view_store.dart';
import 'invoices_screen.dart' show InvoiceStatusBadge;

/// Opens invoice [id] read-only.
void openInvoiceView(BuildContext context, int id, {String number = ''}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InvoiceViewScreen(invoiceId: id, number: number),
      ),
    );

const _red = Color(0xFFB42318);
const _strip = Color(0xFFF8F9FB);

void _notYet(BuildContext context, String what) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$what is coming to the app next.')));
}

/// The web's checkout in view mode (`/invoices/{id}/view`) as a phone page:
/// the visit, one card per billing entity with its lines, the recorded
/// payments (with Correct source), the totals and the invoice status.
class InvoiceViewScreen extends ConsumerWidget {
  const InvoiceViewScreen({
    super.key,
    required this.invoiceId,
    this.number = '',
  });

  final int invoiceId;

  /// Shown in the header until the invoice loads.
  final String number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = invoiceViewStore(invoiceId);
    final s = ref.watch(provider);
    final store = ref.read(provider.notifier);
    final inv = s.invoice;
    final no = inv?.number.isNotEmpty == true ? inv!.number : number;

    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: PageHeader(
        title: no.isEmpty ? 'Invoice' : 'Invoice #$no',
        showBack: true,
      ),
      body: inv == null
          ? _Placeholder(
              loading: s.loading,
              error: s.error,
              onRetry: store.load,
            )
          : AppRefresh(
              onRefresh: store.load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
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
                    const _CombinedEstimate(),
                  ],
                  for (final e in inv.entities) ...[
                    const SizedBox(height: 16),
                    _EntityCard(invoice: inv, entity: e),
                  ],
                  if (inv.entities.isEmpty && inv.lines.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _LinesCard(lines: inv.lines),
                  ],
                  const SizedBox(height: 16),
                  _PaymentsCard(invoiceId: invoiceId),
                  const SizedBox(height: 16),
                  _TotalsCard(invoiceId: invoiceId),
                  const SizedBox(height: 16),
                  _StatusCard(inv),
                ],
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
    final date = inv.issueDate == null
        ? ''
        : DateFormat('d MMM yyyy, h:mm a').format(inv.issueDate!);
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
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      LucideIcons.calendar,
                      size: 12,
                      color: Tone.faint,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        [
                          date,
                          inv.channel,
                        ].where((x) => x.isNotEmpty).join('  ·  '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: meta.copyWith(fontFeatures: tabular),
                      ),
                    ),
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

          if (inv.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Tone.wash,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      LucideIcons.stickyNote,
                      size: 14,
                      color: Tone.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        inv.notes,
                        style: AppText.xs.copyWith(color: Tone.body),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ── Grand total and due ──
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              color: _strip,
              border: Border(top: BorderSide(color: Tone.hairline)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _Figure(
                    label: 'GRAND TOTAL',
                    value: formatAmount(inv.grandTotal),
                  ),
                ),
                if (inv.due > 0.004)
                  _Figure(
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

class _Figure extends StatelessWidget {
  const _Figure({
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
      Text(label, style: _label),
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

final _label = AppText.xs.copyWith(
  fontSize: 10.5,
  fontWeight: FontWeight.w700,
  letterSpacing: 0.8,
  color: Tone.faint,
);

/// Two or more ledgers: the web offers one combined estimate to print.
class _CombinedEstimate extends StatelessWidget {
  const _CombinedEstimate();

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
          onPressed: () => _notYet(context, 'Printing'),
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
                        onTap: () => _notYet(context, 'Printing'),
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
                              formatAmount(invoice.totalOf(e)),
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

/// One billed service or product: name and type, then quantity × rate,
/// discount, GST and HSN/SAC, staff, and the line total.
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
    final meta = AppText.xs.copyWith(color: Tone.muted);
    final qty = l.qty == l.qty.roundToDouble()
        ? l.qty.toInt().toString()
        : l.qty.toStringAsFixed(2);
    final discount = l.discountAmount > 0.004
        ? (l.discountType == DiscountType.fixed
              ? '−${formatAmount(l.discountAmount)}'
              : '−${_pct(l.discount)} (${formatAmount(l.discountAmount)})')
        : null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                l.isProduct ? LucideIcons.package : LucideIcons.stethoscope,
                size: 15,
                color: Tone.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.name,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatAmount(l.total),
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Tone.ink,
                  fontFeatures: tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 23),
            child: Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                Text(
                  '$qty × ${formatAmount(l.rate)}',
                  style: meta.copyWith(fontFeatures: tabular),
                ),
                if (discount != null)
                  Text(
                    discount,
                    style: meta.copyWith(
                      color: Tone.positive,
                      fontFeatures: tabular,
                    ),
                  ),
                if (isGst && l.gst > 0) Text('GST ${_pct(l.gst)}', style: meta),
                if (l.hsn.isNotEmpty)
                  Text('${l.isProduct ? 'HSN' : 'SAC'} ${l.hsn}', style: meta),
                if (l.prepaid) Text('Prepaid', style: meta),
                if (staff != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.userRound,
                        size: 11,
                        color: Tone.muted,
                      ),
                      const SizedBox(width: 3),
                      Text(staff.name, style: meta),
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

String _pct(double v) =>
    '${v == v.roundToDouble() ? v.toInt() : v.toStringAsFixed(2)}%';

// ── Payments ──────────────────────────────────────────────

class _Section extends StatelessWidget {
  const _Section({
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
    return _Section(
      icon: LucideIcons.wallet,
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
    primary: 'Void and replace',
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
    return _Section(
      icon: LucideIcons.receipt,
      title: 'Totals',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (advance > 0.004) ...[
            _Row('Total before credit', formatAmount(inv.total)),
            _Row(
              'Advance / Credit Applied',
              '−${formatAmount(advance)}',
              color: Tone.positive,
            ),
          ],
          _Row('Grand total', formatAmount(inv.grandTotal), strong: true),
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
                    Expanded(child: Text('BREAKDOWN', style: _label)),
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
                          child: Text(e.name.toUpperCase(), style: _label),
                        ),
                      _Row('Subtotal', formatAmount(inv.subtotalOf(e))),
                      _Row('Discount', formatAmount(inv.discountOf(e))),
                      _Row('Total', formatAmount(inv.totalOf(e))),
                      _Row('Due', formatAmount(e.balanceDue)),
                      if (e.advanceApplied > 0.004)
                        _Row(
                          'Advance / Credit Applied',
                          '−${formatAmount(e.advanceApplied)}',
                          color: Tone.positive,
                        ),
                      _Row(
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

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.color, this.strong = false});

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
    final canEdit =
        !inv.readOnly &&
        !inv.nullified &&
        inv.flowCanEdit &&
        ref.watch(
          sessionStore.select(
            (s) => s.can('invoices.edit') || s.can('clients.receipts.edit'),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _strip,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Tone.hairline),
          ),
          child: Row(
            children: [
              Expanded(child: Text('INVOICE STATUS', style: _label)),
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
                Text('REASON', style: _label.copyWith(color: _red)),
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
        if (canEdit) ...[
          const SizedBox(height: 16),
          AppButton.positive(
            label: 'Edit Invoice',
            icon: LucideIcons.pencil,
            expand: true,
            onPressed: () => _notYet(context, 'Editing invoices'),
          ),
        ],
        if (inv.hasEditHistory) ...[
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: () => _notYet(context, 'Edit history'),
              icon: const Icon(LucideIcons.history, size: 15),
              label: const Text('View edit history'),
            ),
          ),
        ],
      ],
    );
  }
}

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
            const Icon(LucideIcons.fileX, size: 44, color: AppColors.gray300),
            const SizedBox(height: 12),
            Text(
              error ?? 'Invoice not found.',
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
