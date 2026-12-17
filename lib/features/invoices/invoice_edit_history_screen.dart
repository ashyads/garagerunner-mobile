import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/page_header.dart';
import '../checkout/checkout_widgets.dart' show formatAmount;
import 'invoice_view_screen.dart' show ViewPlaceholder, ViewRow;
import 'invoice_view_store.dart';
import 'invoices_api.dart';
import 'invoices_screen.dart' show InvoiceStatusBadge;
import 'receipt_view_screen.dart';

/// Opens the edit history of invoice [id] (the web's "Invoice edit
/// history" dialog as a page).
void openInvoiceEditHistory(
  BuildContext context,
  int id, {
  String number = '',
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => InvoiceEditHistoryScreen(invoiceId: id, number: number),
  ),
);

const _strip = Color(0xFFF8F9FB);
const _red = Color(0xFFB42318);

/// Every edit saved through invoice review, newest first: how it was
/// saved, why, who recorded it, what each billing entity's totals became,
/// the receipts kept or replaced and the documents it issued.
class InvoiceEditHistoryScreen extends ConsumerWidget {
  const InvoiceEditHistoryScreen({
    super.key,
    required this.invoiceId,
    this.number = '',
  });

  final int invoiceId;
  final String number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = invoiceEditHistoryStore(invoiceId);
    final s = ref.watch(provider);
    final store = ref.read(provider.notifier);
    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: PageHeader(
        title: number.isEmpty ? 'Edit History' : 'Edit History · #$number',
        showBack: true,
      ),
      body: s.entries.isEmpty
          ? ViewPlaceholder(
              loading: s.loading,
              error: s.error,
              onRetry: store.load,
              icon: LucideIcons.history,
              empty: 'No edits recorded through invoice review.',
            )
          : AppRefresh(
              onRefresh: store.load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  MediaQuery.paddingOf(context).bottom + 24,
                ),
                children: [
                  Text(
                    'Saved changes, reasons, receipt replacements and '
                    'adjustment documents.',
                    style: AppText.sm.copyWith(color: Tone.muted),
                  ),
                  const SizedBox(height: 12),
                  for (final e in s.entries) ...[
                    _EditCard(e),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
    );
  }
}

class _EditCard extends StatelessWidget {
  const _EditCard(this.e);

  final InvoiceEditRecord e;

  @override
  Widget build(BuildContext context) {
    final at = e.postedAt?.toLocal();
    return Container(
      decoration: raisedSurface(radius: 16),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InvoiceStatusBadge(e.methodLabel),
              const SizedBox(width: 8),
              if (at != null)
                Expanded(
                  child: Text(
                    DateFormat('d MMM yyyy, hh:mm a').format(at),
                    textAlign: TextAlign.right,
                    style: AppText.cellCaption,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            e.reason.isEmpty ? 'No reason given' : e.reason,
            style: AppText.sm.copyWith(
              color: e.reason.isEmpty ? Tone.muted : Tone.ink,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (e.actorName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Recorded by ${e.actorName}', style: AppText.cellCaption),
          ] else if (e.actorId != null) ...[
            const SizedBox(height: 4),
            Text('Recorded by User #${e.actorId}', style: AppText.cellCaption),
          ],
          if (e.changes.isNotEmpty) ...[
            const SizedBox(height: 12),
            const _Label('Changes'),
            for (final c in e.changes) ...[
              const SizedBox(height: 6),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${c.label}  ',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Tone.ink,
                      ),
                    ),
                    TextSpan(
                      text: c.before.isEmpty ? '—' : c.before,
                      style: const TextStyle(
                        color: Tone.muted,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    const TextSpan(text: '  →  '),
                    TextSpan(text: c.after.isEmpty ? '—' : c.after),
                  ],
                ),
                style: AppText.xs.copyWith(color: Tone.body),
              ),
            ],
          ],
          for (final x in e.entities) ...[
            const SizedBox(height: 12),
            _EntityStrip(x),
          ],
          if (e.receipts.isNotEmpty || e.replacements.isNotEmpty) ...[
            const SizedBox(height: 12),
            const _Label('Receipts'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in e.receipts)
                  _ReceiptChip(
                    number: r.number,
                    text: '#${r.number} · ${r.replaced ? 'Voided' : 'Kept'}',
                    color: r.replaced ? _red : Tone.body,
                  ),
                for (final n in e.replacements)
                  _ReceiptChip(
                    number: n,
                    text: 'Replacement #$n',
                    color: Tone.positive,
                  ),
              ],
            ),
          ],
          if (e.adjustments.isNotEmpty) ...[
            const SizedBox(height: 12),
            ViewRow('Adjustments', e.adjustments.join(', ')),
          ],
          if (e.resultingInvoices.isNotEmpty) ...[
            const SizedBox(height: 8),
            ViewRow(
              e.resultingInvoices.length > 1
                  ? 'Resulting Invoices'
                  : 'Resulting Invoice',
              e.resultingInvoices.map((n) => '#$n').join(', '),
              strong: true,
            ),
          ],
        ],
      ),
    );
  }
}

/// One billing entity's totals before and after the edit.
class _EntityStrip extends StatelessWidget {
  const _EntityStrip(this.x);

  final InvoiceEditEntity x;

  @override
  Widget build(BuildContext context) {
    final refund = x.disposition == 'CASH_REFUND';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _strip,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Tone.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Label(x.name),
          const SizedBox(height: 6),
          Row(
            children: [
              Flexible(
                child: Text(
                  formatAmount(x.previousTotal),
                  style: AppText.sm.copyWith(
                    color: Tone.muted,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  LucideIcons.arrowRight,
                  size: 14,
                  color: Tone.muted,
                ),
              ),
              Flexible(
                child: Text(
                  formatAmount(x.total),
                  style: AppText.sm.copyWith(
                    color: Tone.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ViewRow('Advance Applied', formatAmount(x.advanceApplied)),
          ViewRow('Advance Restored', formatAmount(x.advanceRestored)),
          ViewRow(
            'Due',
            formatAmount(x.due),
            color: x.due > 0 ? _red : null,
            strong: true,
          ),
          if (x.excess > 0)
            ViewRow(
              refund ? 'Cash Refunded' : 'Added to Client Advance',
              formatAmount(x.excess),
              color: Tone.positive,
            ),
        ],
      ),
    );
  }
}

/// A receipt the edit touched; tapping it opens the receipt.
class _ReceiptChip extends StatelessWidget {
  const _ReceiptChip({
    required this.number,
    required this.text,
    required this.color,
  });

  final String number;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: Tone.hairline),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ReceiptViewScreen(
            receipt: (id: 0, recordType: '', number: number),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.receipt, size: 13, color: color),
            const SizedBox(width: 6),
            Text(
              text,
              style: AppText.xs.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The small uppercase label of the card language.
class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: AppText.xs.copyWith(
      fontSize: 10.5,
      letterSpacing: 0.6,
      color: Tone.muted,
      fontWeight: FontWeight.w600,
    ),
  );
}
