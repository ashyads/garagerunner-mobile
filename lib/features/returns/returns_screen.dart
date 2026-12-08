import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart' show AppSearchField;
import '../../core/widgets/page_header.dart';
import '../../core/widgets/app_button.dart';
import '../checkout/checkout_widgets.dart' show formatAmount;
import '../clients/clients_widgets.dart' show ClientAvatar, Pill, SectionCard;
import '../invoices/invoice_view_screen.dart'
    show ViewPlaceholder, openInvoiceView;
import '../invoices/invoices_screen.dart' show InvoicePill;
import '../invoices/receipt_view_screen.dart' show ReceiptViewScreen;
import '../clients/clients_screen.dart' show openClient;
import 'return_sheets.dart';
import 'returns_api.dart';
import 'returns_store.dart';

/// Returns (`ReturnsV2Page`, mobile view): Client → Clinic returns and,
/// with full inventory management, Clinic → Supplier returns (RTV).

void openReturns(BuildContext context) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(builder: (_) => const ReturnsScreen()));

final _date = DateFormat('dd MMM yyyy');
String _day(DateTime? d) => d == null ? '—' : _date.format(d.toLocal());

/// Badge colours by status (`statusClass`).
(Color, Color) statusTone(String status) => switch (status.toUpperCase()) {
  'PENDING_PICKUP' => (const Color(0xFFB45309), const Color(0xFFFFFBEB)),
  'COMPLETED' => (const Color(0xFF047857), const Color(0xFFECFDF5)),
  'CANCELLED' => (const Color(0xFFB91C1C), const Color(0xFFFEF2F2)),
  _ => (AppColors.slate600, AppColors.slate100),
};

(Color, Color) actionTone(String action) => switch (action) {
  'CREDIT_NOTE' => (const Color(0xFF6D28D9), const Color(0xFFF5F3FF)),
  'CASH_REFUND' => (const Color(0xFF047857), const Color(0xFFECFDF5)),
  _ => (AppColors.slate700, AppColors.slate50),
};

const _violet = (Color(0xFF6D28D9), Color(0xFFF5F3FF));

Pill _pill(String text, (Color, Color) tone) =>
    Pill(text, fg: tone.$1, bg: tone.$2);

class ReturnsScreen extends ConsumerWidget {
  const ReturnsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(returnsStore);
    final store = ref.read(returnsStore.notifier);
    final supplier = store.supplierEnabled;
    final onSupplier = supplier && s.onSupplier;
    return Scaffold(
      backgroundColor: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            title: 'Returns',
            showBack: true,
            subtitle: supplier
                ? 'Process Inward Returns From Clients And Outward Returns '
                      'To Suppliers'
                : 'Process Inward Returns From Clients',
          ),
          _Tabs(s, supplier: supplier),
          Expanded(
            child: onSupplier ? const _SupplierList() : const _ClientList(),
          ),
        ],
      ),
    );
  }
}

/// Client → Clinic, and Clinic → Supplier with full inventory; each with
/// its count (the invoices screen's tab strip).
class _Tabs extends ConsumerWidget {
  const _Tabs(this.s, {required this.supplier});
  final ReturnsState s;
  final bool supplier;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget one(ReturnsTab t, String label, IconData icon, int? count) {
      final on = s.tab == t || !supplier;
      return Expanded(
        child: InkWell(
          onTap: () => ref.read(returnsStore.notifier).setTab(t),
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: on ? Tone.accent : Colors.transparent,
                  width: 2.5,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: on ? Tone.accent : Tone.muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.base.copyWith(
                      fontWeight: FontWeight.w700,
                      color: on ? Tone.accent : Tone.muted,
                    ),
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: on ? Tone.accent : AppColors.slate100,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '$count',
                      style: AppText.xs.copyWith(
                        fontWeight: FontWeight.w600,
                        color: on ? Colors.white : AppColors.slate600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Tone.hairline)),
      ),
      child: Row(
        children: [
          one(
            ReturnsTab.client,
            'Client → Clinic',
            LucideIcons.cornerUpLeft,
            s.client.loaded ? s.client.total : null,
          ),
          if (supplier)
            one(
              ReturnsTab.supplier,
              'Clinic → Supplier',
              LucideIcons.cornerUpRight,
              s.supplier.loaded ? s.supplier.total : null,
            )
          else
            const Spacer(),
        ],
      ),
    );
  }
}

/// Loading, error, empty and "load more" around a list of cards.
class _Paged<T> extends ConsumerWidget {
  const _Paged({
    required this.list,
    required this.card,
    required this.emptyIcon,
    required this.empty,
    required this.header,
  });

  final ReturnList<T> list;
  final Widget Function(T) card;
  final IconData emptyIcon;
  final String empty;
  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(returnsStore.notifier);
    final rows = list.rows;
    return AppRefresh(
      onRefresh: store.reload,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 400) {
            store.loadMore();
          }
          return false;
        },
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            16,
            14,
            16,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            header,
            const SizedBox(height: 14),
            if (list.error != null)
              _Notice(text: list.error!, onRetry: store.reload),
            if (list.loading && rows.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              )
            else if (rows.isEmpty && list.loaded && list.error == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  children: [
                    Icon(emptyIcon, size: 40, color: AppColors.slate300),
                    const SizedBox(height: 10),
                    Text(empty, style: AppText.sm.copyWith(color: Tone.muted)),
                  ],
                ),
              ),
            for (final r in rows) ...[card(r), const SizedBox(height: 12)],
            if (list.loadingMore)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (rows.isNotEmpty)
              Center(
                child: Text(
                  'Showing ${rows.length} of ${list.total}',
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The tab's intro box: what it is, the create button and the search
/// (the web table's header on mobile).
class _IntroBox extends ConsumerWidget {
  const _IntroBox({
    required this.title,
    required this.text,
    required this.action,
    required this.hint,
    this.violet = false,
    super.key,
  });

  final String title;
  final String text;
  final Widget action;
  final String hint;
  final bool violet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(returnsStore.notifier);
    final fg = violet ? const Color(0xFF4C1D95) : Tone.ink;
    final body = violet ? const Color(0xFF5B21B6) : Tone.muted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: violet
              ? BoxDecoration(
                  color: _violet.$2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border(left: BorderSide(color: _violet.$1, width: 3)),
                )
              : surface(radius: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (violet) ...[
                Icon(LucideIcons.circleAlert, size: 18, color: _violet.$1),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(text, style: AppText.xs.copyWith(color: body)),
                    const SizedBox(height: 12),
                    action,
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppSearchField(hint: hint, onChanged: store.setQuery),
      ],
    );
  }
}

class _ClientList extends ConsumerWidget {
  const _ClientList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(returnsStore);
    return _Paged<ClientReturn>(
      list: s.client,
      emptyIcon: LucideIcons.packageX,
      empty: 'No sales returns yet.',
      header: _IntroBox(
        key: const ValueKey('client'),
        title: 'Client Returning Items To Clinic',
        text:
            'Return products and services from a billing invoice. Product '
            'returns can be restocked or marked as damaged.',
        hint: 'Search original invoice, client name or phone...',
        action: Align(
          alignment: Alignment.centerLeft,
          child: AppButton.positive(
            label: 'New Sales Return',
            icon: LucideIcons.plus,
            onPressed: () => openClientReturnSheet(context, ref),
          ),
        ),
      ),
      card: (r) => _ClientReturnCard(r),
    );
  }
}

class _SupplierList extends ConsumerWidget {
  const _SupplierList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(returnsStore);
    return _Paged<SupplierReturn>(
      list: s.supplier,
      emptyIcon: LucideIcons.packageX,
      empty: 'No Returns found.',
      header: _IntroBox(
        key: const ValueKey('supplier'),
        violet: true,
        title: 'Clinic Returning To Supplier (RTV — Return To Vendor)',
        text:
            'Stock will be deducted from your inventory. Supplier will issue '
            'a debit note or replacement. Typical reasons: damaged on '
            'receipt, near-expiry, wrong item.',
        hint: 'Search RTV, supplier, invoice...',
        action: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF7C3AED),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => openSupplierReturnSheet(context, ref),
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text('New Return to Supplier'),
          ),
        ),
      ),
      card: (r) => _SupplierReturnCard(r),
    );
  }
}

/// Status badge, shaped like [InvoiceStatusBadge].
class _StatusBadge extends StatelessWidget {
  const _StatusBadge(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = statusTone(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        statusWords(status).ifEmptyDash,
        style: AppText.xs.copyWith(fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

/// A return in the list, built like [InvoiceCard]: number, status and
/// date on top; who it's with; the money band at the bottom.
class _ReturnCard extends StatelessWidget {
  const _ReturnCard({
    required this.number,
    required this.status,
    required this.date,
    required this.items,
    required this.party,
    required this.reference,
    required this.referenceLabel,
    required this.amountLabel,
    required this.amount,
    required this.kind,
    required this.onTap,
    this.onReference,
  });

  final String number;
  final String status;
  final DateTime? date;
  final int items;
  final String party;
  final String reference;
  final String referenceLabel;
  final String amountLabel;
  final double amount;
  final Widget kind;
  final VoidCallback onTap;
  final VoidCallback? onReference;

  @override
  Widget build(BuildContext context) {
    final meta = AppText.xs.copyWith(color: Tone.muted);
    return Container(
      decoration: raisedSurface(),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── The return ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            number,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.base.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Tone.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _StatusBadge(status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          const WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Padding(
                              padding: EdgeInsets.only(right: 5),
                              child: Icon(
                                LucideIcons.clock3,
                                size: 12,
                                color: Tone.faint,
                              ),
                            ),
                          ),
                          TextSpan(text: _day(date)),
                          TextSpan(
                            text:
                                '  ·  $items ${items == 1 ? 'Item' : 'Items'}',
                            style: const TextStyle(color: Tone.faint),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: meta,
                    ),
                  ],
                ),
              ),

              // ── Who it's with ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Row(
                  children: [
                    ClientAvatar(name: party.ifEmptyDash, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        party.ifEmptyDash,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(referenceLabel, style: meta),
                        const SizedBox(height: 1),
                        GestureDetector(
                          onTap: onReference,
                          child: Text(
                            reference.ifEmptyDash,
                            style: AppText.sm.copyWith(
                              fontWeight: FontWeight.w600,
                              color: onReference != null
                                  ? Tone.accent
                                  : Tone.body,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── The money ──
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FB),
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            amountLabel.toUpperCase(),
                            style: AppText.xs.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: Tone.faint,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formatAmount(amount),
                            style: AppText.lg.copyWith(
                              fontWeight: FontWeight.w800,
                              color: Tone.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    kind,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClientReturnCard extends StatelessWidget {
  const _ClientReturnCard(this.r);
  final ClientReturn r;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = actionTone(r.action);
    return _ReturnCard(
      number: r.number,
      status: r.status,
      date: r.date,
      items: r.itemCount,
      party: r.clientName,
      referenceLabel: 'Original Invoice',
      reference: r.invoiceNumber,
      onReference: r.invoiceNumber.isNotEmpty && r.invoiceId != null
          ? () =>
                openInvoiceView(context, r.invoiceId!, number: r.invoiceNumber)
          : null,
      amountLabel: 'Refund Amt',
      amount: r.amount,
      kind: InvoicePill(r.actionLabel, bg, fg),
      onTap: () => openClientReturn(context, r.id, r.number),
    );
  }
}

class _SupplierReturnCard extends StatelessWidget {
  const _SupplierReturnCard(this.r);
  final SupplierReturn r;

  @override
  Widget build(BuildContext context) => _ReturnCard(
    number: r.number,
    status: r.status,
    date: r.date,
    items: r.itemCount,
    party: r.vendorName,
    referenceLabel: 'Original GRN',
    reference: [
      'GRN-${r.grnId}',
      if (r.invoiceNo.isNotEmpty) r.invoiceNo,
    ].join(' · '),
    amountLabel: 'Return Value',
    amount: r.amount,
    kind: InvoicePill(r.settlementLabel, _violet.$2, _violet.$1),
    onTap: () => openSupplierReturn(context, r.id, r.number),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
    decoration: BoxDecoration(
      color: AppColors.red50,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFFECACA)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: AppText.sm.copyWith(color: const Color(0xFFB91C1C)),
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

// ── Details ─────────────────────────────────────────────────────────────

void openClientReturn(BuildContext context, int id, [String number = '']) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClientReturnScreen(id: id, number: number),
      ),
    );

void openSupplierReturn(BuildContext context, int id, [String number = '']) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SupplierReturnScreen(id: id, number: number),
      ),
    );

/// The coloured value box in a detail header (Refund / Return Value).
class _ValueBox extends StatelessWidget {
  const _ValueBox(this.label, this.value, this.tone);
  final String label;
  final String value;
  final (Color, Color) tone;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: tone.$2,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: tone.$1.withValues(alpha: 0.18)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: AppText.xs.copyWith(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: tone.$1,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppText.base.copyWith(
            fontWeight: FontWeight.w700,
            color: tone.$1,
          ),
        ),
      ],
    ),
  );
}

/// Four facts in a 2 × 2 grid (`Metric`).
class _Metrics extends StatelessWidget {
  const _Metrics(this.items);
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    Widget tile((String, String) m) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: raisedSurface(radius: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              m.$1.toUpperCase(),
              style: AppText.xs.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
                color: Tone.muted,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              m.$2,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.base.copyWith(
                fontWeight: FontWeight.w700,
                color: Tone.ink,
              ),
            ),
          ],
        ),
      ),
    );
    return Column(
      children: [
        for (var i = 0; i < items.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              tile(items[i]),
              const SizedBox(width: 10),
              if (i + 1 < items.length)
                tile(items[i + 1])
              else
                const Expanded(child: SizedBox()),
            ],
          ),
        ],
      ],
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: AppText.xs.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: Tone.muted,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: AppText.sm.copyWith(
            fontWeight: FontWeight.w500,
            color: Tone.ink,
          ),
        ),
      ],
    ),
  );
}

/// One returned line: name and kind, batch, qty × rate = amount.
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.name,
    required this.kind,
    required this.batch,
    required this.qty,
    required this.unit,
    required this.amount,
    required this.unitLabel,
  });
  final String name;
  final String? kind;
  final String batch;
  final double qty;
  final double unit;
  final double amount;
  final String unitLabel;

  @override
  Widget build(BuildContext context) {
    String q(double v) =>
        v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(3);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: name,
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Tone.ink,
                    ),
                    children: [
                      if (kind != null)
                        TextSpan(
                          text: '  $kind',
                          style: AppText.xs.copyWith(
                            fontWeight: FontWeight.w400,
                            color: Tone.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Batch $batch · ${q(qty)} × ${formatAmount(unit)} $unitLabel',
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            formatAmount(amount),
            style: AppText.sm.copyWith(
              fontWeight: FontWeight.w700,
              color: Tone.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({
    required this.number,
    required this.status,
    required this.value,
    required this.line,
  });
  final String number;
  final Widget status;
  final Widget value;
  final Widget line;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: raisedSurface(radius: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          number,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.xl.copyWith(
            fontWeight: FontWeight.w700,
            color: Tone.ink,
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [status, const SizedBox(width: 10), value]),
        const SizedBox(height: 10),
        line,
      ],
    ),
  );
}

class ClientReturnScreen extends ConsumerWidget {
  const ClientReturnScreen({super.key, required this.id, this.number = ''});
  final int id;
  final String number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(clientReturnDetail(id));
    final r = s.value;
    final invoiceId = r?.invoiceId;
    final clientId = invoiceId == null
        ? null
        : ref.watch(returnClientId(invoiceId)).value;
    return Scaffold(
      backgroundColor: Tone.canvas,
      appBar: PageHeader(
        title: r?.number ?? (number.isEmpty ? 'Return' : number),
        showBack: true,
      ),
      body: r == null
          ? ViewPlaceholder(
              loading: s.loading,
              error: s.error,
              onRetry: ref.read(clientReturnDetail(id).notifier).load,
              icon: LucideIcons.packageX,
              empty: 'Return not found',
            )
          : AppRefresh(
              onRefresh: ref.read(clientReturnDetail(id).notifier).load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  32 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  _Head(
                    number: r.number,
                    status: _pill(statusWords(r.status), statusTone(r.status)),
                    value: _ValueBox('Refund Value', formatAmount(r.amount), (
                      const Color(0xFF4338CA),
                      const Color(0xFFEEF2FF),
                    )),
                    line: Text.rich(
                      TextSpan(
                        style: AppText.sm.copyWith(color: Tone.muted),
                        children: [
                          if (clientId != null && r.clientName.isNotEmpty)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.baseline,
                              baseline: TextBaseline.alphabetic,
                              child: GestureDetector(
                                onTap: () => openClient(context, clientId),
                                child: Text(
                                  r.clientName,
                                  style: AppText.sm.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: Tone.accent,
                                  ),
                                ),
                              ),
                            )
                          else
                            TextSpan(
                              text: r.clientName.isEmpty
                                  ? 'Walk-in client'
                                  : r.clientName,
                            ),
                          TextSpan(text: ' · ${_day(r.date)} · Invoice '),
                          if (r.invoiceId != null && r.invoiceNumber.isNotEmpty)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.baseline,
                              baseline: TextBaseline.alphabetic,
                              child: GestureDetector(
                                onTap: () => openInvoiceView(
                                  context,
                                  r.invoiceId!,
                                  number: r.invoiceNumber,
                                ),
                                child: Text(
                                  r.invoiceNumber,
                                  style: AppText.sm.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: Tone.accent,
                                  ),
                                ),
                              ),
                            )
                          else
                            TextSpan(text: r.invoiceNumber.ifEmptyDash),
                        ],
                      ),
                    ),
                  ),
                  if (r.advanceRefund > 0) ...[
                    const SizedBox(height: 10),
                    Text.rich(
                      TextSpan(
                        style: AppText.sm.copyWith(color: AppColors.slate600),
                        children: [
                          const TextSpan(text: 'Applied advance refunded: '),
                          TextSpan(
                            text: formatAmount(r.advanceRefund),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const TextSpan(text: ' · Regular payment refunded: '),
                          TextSpan(
                            text: formatAmount(r.regularRefund),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _Metrics([
                    ('Client', r.clientName.ifEmptyDash),
                    ('Action', statusWords(r.action)),
                    ('Items', '${r.itemCount}'),
                    ('Stock Handling', r.stockLabel),
                  ]),
                  const SizedBox(height: 16),
                  SectionCard(
                    title: 'Returned Items',
                    icon: LucideIcons.packageOpen,
                    child: Column(
                      children: [
                        for (final (i, it) in r.items.indexed) ...[
                          if (i > 0) const Divider(height: 1),
                          _ItemRow(
                            name: it.name,
                            kind: it.service ? 'Service' : 'Product',
                            batch: it.service
                                ? '—'
                                : it.batchNumber.ifEmptyDash,
                            qty: it.quantity,
                            unit: it.unitRefund,
                            amount: it.total,
                            unitLabel: 'refund',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SectionCard(
                    title: 'Notes',
                    icon: LucideIcons.stickyNote,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Info('Reason', r.reason.ifEmptyDash),
                        _Info('Notes', r.notes.ifEmptyDash),
                        _Info('Action', statusWords(r.action)),
                        if (r.refundMode.isNotEmpty)
                          _Info('Refund Mode', r.refundMode),
                        if (r.reference.isNotEmpty)
                          _Info('Reference ID', r.reference),
                        _Info('Stock Handling', r.stockLabel),
                      ],
                    ),
                  ),
                  if (r.action == 'CASH_REFUND') ...[
                    const SizedBox(height: 16),
                    _Receipts(r.receipts),
                  ],
                ],
              ),
            ),
    );
  }
}

class _Receipts extends StatelessWidget {
  const _Receipts(this.receipts);
  final List<RefundReceipt> receipts;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Return Receipts',
    icon: LucideIcons.receipt,
    child: receipts.isEmpty
        ? Text(
            'No refund receipt details are available for this return.',
            style: AppText.sm.copyWith(color: Tone.muted),
          )
        : Column(
            children: [
              for (final (i, p) in receipts.indexed) ...[
                if (i > 0) const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.receiptNumber.ifEmptyDash,
                              style: AppText.sm.copyWith(
                                fontWeight: FontWeight.w600,
                                color: Tone.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                p.method.ifEmptyDash,
                                if (p.entity.isNotEmpty) 'From ${p.entity}',
                                if (p.reference.isNotEmpty)
                                  'Ref ${p.reference}',
                              ].join(' · '),
                              style: AppText.xs.copyWith(color: Tone.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatAmount(p.amount),
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                      const SizedBox(width: 4),
                      if (p.receiptNumber.isNotEmpty)
                        IconButton(
                          tooltip: 'View Receipt ${p.receiptNumber}',
                          icon: const Icon(
                            LucideIcons.eye,
                            size: 18,
                            color: Tone.accent,
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ReceiptViewScreen(
                                receipt: (
                                  id: p.receiptId ?? 0,
                                  recordType: p.receiptType,
                                  number: p.receiptNumber,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
  );
}

class SupplierReturnScreen extends ConsumerWidget {
  const SupplierReturnScreen({super.key, required this.id, this.number = ''});
  final int id;
  final String number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(supplierReturnDetail(id));
    final r = s.value;
    return Scaffold(
      backgroundColor: Tone.canvas,
      appBar: PageHeader(
        title: r?.number ?? (number.isEmpty ? 'Return' : number),
        showBack: true,
      ),
      body: r == null
          ? ViewPlaceholder(
              loading: s.loading,
              error: s.error,
              onRetry: ref.read(supplierReturnDetail(id).notifier).load,
              icon: LucideIcons.packageX,
              empty: 'Return not found',
            )
          : AppRefresh(
              onRefresh: ref.read(supplierReturnDetail(id).notifier).load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  32 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  _Head(
                    number: r.number,
                    status: _pill(statusWords(r.status), statusTone(r.status)),
                    value: _ValueBox(
                      'Return Value',
                      formatAmount(r.amount),
                      _violet,
                    ),
                    line: Text(
                      [
                        r.vendorName.ifEmptyDash,
                        _day(r.date),
                        'GRN-${r.grnId}',
                        'Invoice ${r.invoiceNo.ifEmptyDash}',
                      ].join(' · '),
                      style: AppText.sm.copyWith(color: Tone.muted),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _Metrics([
                    ('Supplier', r.vendorName.ifEmptyDash),
                    ('Settlement', statusWords(r.settlement)),
                    ('Items', '${r.itemCount}'),
                    ('Pickup Date', _day(r.pickupDate)),
                  ]),
                  const SizedBox(height: 16),
                  SectionCard(
                    title: 'Returned Items',
                    icon: LucideIcons.packageOpen,
                    child: Column(
                      children: [
                        for (final (i, it) in r.items.indexed) ...[
                          if (i > 0) const Divider(height: 1),
                          _ItemRow(
                            name: it.product,
                            kind: null,
                            batch: it.batchNumber.ifEmptyDash,
                            qty: it.quantity,
                            unit: it.unitCost,
                            amount: it.total,
                            unitLabel: 'cost',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SectionCard(
                    title: 'Notes',
                    icon: LucideIcons.stickyNote,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Info('Reason', r.reason.ifEmptyDash),
                        _Info('Notes', r.notes.ifEmptyDash),
                        _Info('Settlement', statusWords(r.settlement)),
                        _Info('Status', statusWords(r.status)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

extension on String {
  String get ifEmptyDash => isEmpty ? '—' : this;
}
