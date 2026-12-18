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
import '../../core/widgets/action_menu.dart' show showConfirmSheet;
import '../../core/widgets/app_button.dart';
import '../../core/widgets/pinned_bar.dart';
import '../checkout/checkout_widgets.dart' show formatAmount;
import '../clients/clients_widgets.dart' show ClientAvatar, toast;
import '../invoices/invoice_view_screen.dart'
    show
        ViewCell,
        ViewDetail,
        ViewFigure,
        ViewPlaceholder,
        ViewRow,
        ViewSection,
        ViewTag,
        openInvoiceView,
        viewLabel,
        viewStrip;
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

class ReturnsScreen extends ConsumerStatefulWidget {
  const ReturnsScreen({super.key});

  @override
  ConsumerState<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends ConsumerState<ReturnsScreen> {
  // Swipe left / right between the two tabs, as on Invoices and Receipts.
  // The store's tab is the source of truth; the pager follows it when a
  // tab is tapped.
  late final PageController _pages;

  @override
  void initState() {
    super.initState();
    _pages = PageController(
      initialPage: ref.read(returnsStore.notifier).supplierEnabled
          ? ref.read(returnsStore).tab.index
          : 0,
    );
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(returnsStore.select((s) => s.tab), (_, t) {
      if (_pages.hasClients && (_pages.page ?? 0).round() != t.index) {
        _pages.animateToPage(
          t.index,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    });
    final s = ref.watch(returnsStore);
    final store = ref.read(returnsStore.notifier);
    final supplier = store.supplierEnabled;
    return Scaffold(
      backgroundColor: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            title: 'Returns',
            showBack: true,
            subtitle: supplier
                ? 'Customer And Supplier Returns'
                : 'Returns From Customers',
          ),
          _Tabs(s, supplier: supplier),
          Expanded(
            child: supplier
                ? PageView(
                    controller: _pages,
                    onPageChanged: (i) => store.setTab(ReturnsTab.values[i]),
                    children: const [_ClientList(), _SupplierList()],
                  )
                : const _ClientList(),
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
            'From Customers',
            LucideIcons.cornerUpLeft,
            s.client.loaded ? s.client.total : null,
          ),
          if (supplier)
            one(
              ReturnsTab.supplier,
              'To Suppliers',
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
        title: 'Customer Returning Items To Garage',
        text:
            'Return parts and labour from a billing invoice. Returned parts '
            'can be restocked or marked as damaged.',
        hint: 'Search return no., original invoice or customer...',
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
        title: 'Garage Returning To Supplier (RTV — Return To Vendor)',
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
            label: const Text('New Return To Supplier'),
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

/// A return in the list: the detail screen's first card without the
/// reason and notes, tappable to open it.
class _ClientReturnCard extends StatelessWidget {
  const _ClientReturnCard(this.r);
  final ClientReturn r;

  @override
  Widget build(BuildContext context) => _HeroCard(
    number: r.number,
    status: _StatusBadge(r.status),
    name: r.clientName.isEmpty ? 'Walk-in Customer' : r.clientName,
    who: _invoiceLine(context, r),
    facts: [
      ('RETURN DATE', LucideIcons.calendar, _day(r.date)),
      ('ACTION', LucideIcons.wallet, r.actionLabel),
    ],
    valueLabel: 'REFUND AMT',
    value: formatAmount(r.amount),
    itemCount: r.itemCount,
    onTap: () => openClientReturn(context, r.id, r.number),
  );
}

class _SupplierReturnCard extends StatelessWidget {
  const _SupplierReturnCard(this.r);
  final SupplierReturn r;

  @override
  Widget build(BuildContext context) => _HeroCard(
    number: r.number,
    status: _StatusBadge(r.status),
    name: r.vendorName.ifEmptyDash,
    who: Text(
      [
        'Supplier',
        'GRN-${r.grnId}',
        if (r.invoiceNo.isNotEmpty) r.invoiceNo,
      ].join(' · '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppText.xs.copyWith(color: Tone.muted),
    ),
    facts: [
      ('RETURN DATE', LucideIcons.calendar, _day(r.date)),
      ('SETTLEMENT', LucideIcons.wallet, r.settlementLabel),
    ],
    valueLabel: 'RETURN VALUE',
    value: formatAmount(r.amount),
    itemCount: r.itemCount,
    onTap: () => openSupplierReturn(context, r.id, r.number),
  );
}

/// "Invoice #INV-79", the number opening the invoice.
Widget _invoiceLine(BuildContext context, ClientReturn r) => Text.rich(
  TextSpan(
    style: AppText.xs.copyWith(color: Tone.muted),
    children: [
      const TextSpan(text: 'Invoice '),
      if (r.invoiceId != null && r.invoiceNumber.isNotEmpty)
        _link(
          '#${r.invoiceNumber}',
          () => openInvoiceView(context, r.invoiceId!, number: r.invoiceNumber),
        )
      else
        TextSpan(text: r.invoiceNumber.ifEmptyDash),
    ],
  ),
);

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

/// The first card, laid out like the invoice view: number and status, who
/// it's with, the facts in grey boxes, the reason and notes, then a strip
/// with the value.
class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.number,
    required this.status,
    required this.name,
    required this.who,
    required this.facts,
    this.reason,
    this.notes,
    required this.valueLabel,
    required this.value,
    required this.itemCount,
    this.onName,
    this.onTap,
    this.split = const [],
  });

  final String number;
  final Widget status;
  final String name;

  /// The line under the name (role, linked invoice).
  final Widget who;
  final VoidCallback? onName;
  final List<(String, IconData, String)> facts;

  /// Null in the list, where the card leaves them out.
  final String? reason;
  final String? notes;
  final String valueLabel;

  /// Opens the return (list cards).
  final VoidCallback? onTap;
  final String value;
  final int itemCount;

  /// Extra figures above the strip (how a refund was split).
  final List<(String, String)> split;

  @override
  Widget build(BuildContext context) {
    final nameText = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppText.sm.copyWith(
        fontWeight: FontWeight.w700,
        color: onName == null ? Tone.ink : Tone.accent,
      ),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── The return ──
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(
            children: [
              Expanded(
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
              status,
            ],
          ),
        ),

        // ── Who it's with ──
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Row(
            children: [
              ClientAvatar(name: name, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (onName == null)
                      nameText
                    else
                      GestureDetector(onTap: onName, child: nameText),
                    const SizedBox(height: 2),
                    who,
                  ],
                ),
              ),
            ],
          ),
        ),

        // ── The facts, two to a row ──
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: LayoutBuilder(
            builder: (context, c) {
              final w = (c.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 12,
                children: [
                  for (final (label, icon, v) in facts)
                    SizedBox(
                      width: w,
                      child: ViewDetail(label: label, icon: icon, value: v),
                    ),
                ],
              );
            },
          ),
        ),

        // ── Reason and notes, shown even when empty ──
        if (reason != null || notes != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (reason != null)
                  _NoteBox('REASON', reason!, 'No reason given.'),
                if (reason != null && notes != null) const SizedBox(height: 12),
                if (notes != null)
                  _NoteBox('NOTES', notes!, 'No notes for this return.'),
              ],
            ),
          ),

        if (split.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Column(
              children: [for (final (l, v) in split) ViewRow(l, v)],
            ),
          ),

        // ── The value ──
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
                child: ViewFigure(label: valueLabel, value: value),
              ),
              ViewFigure(label: 'ITEMS', value: '$itemCount', end: true),
            ],
          ),
        ),
      ],
    );
    return Container(
      decoration: raisedSurface(),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? body
          : Material(
              type: MaterialType.transparency,
              child: InkWell(
                splashColor: Tone.wash,
                highlightColor: Tone.wash,
                onTap: onTap,
                child: body,
              ),
            ),
    );
  }
}

/// A labelled grey box for free text (the invoice view's notes box).
class _NoteBox extends StatelessWidget {
  const _NoteBox(this.label, this.text, this.empty);
  final String label;
  final String text;
  final String empty;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: viewLabel),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Tone.wash,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Tone.hairline),
        ),
        child: Text(
          text.isEmpty ? empty : text,
          style: AppText.xs.copyWith(
            color: text.isEmpty ? Tone.faint : Tone.body,
            fontStyle: text.isEmpty ? FontStyle.italic : null,
          ),
        ),
      ),
    ],
  );
}

/// One returned line as a small card, like an invoice line: icon, name
/// and kind, the figures in grey cells, and the line total in a strip.
class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.name,
    required this.service,
    required this.batch,
    required this.qty,
    required this.unit,
    required this.amount,
    required this.unitLabel,
  });
  final String name;

  /// Null when the kind isn't known (supplier returns are all products).
  final bool? service;
  final String batch;
  final double qty;
  final double unit;
  final double amount;
  final String unitLabel;

  @override
  Widget build(BuildContext context) {
    final q = qty == qty.roundToDouble()
        ? '${qty.toInt()}'
        : qty.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    final cells = <(String, String)>[
      ('QTY', q),
      if (service != true) ('BATCH', batch),
      (unitLabel, formatAmount(unit)),
    ];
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
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      service == true
                          ? LucideIcons.stethoscope
                          : LucideIcons.package,
                      size: 15,
                      color: Tone.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w600,
                          color: Tone.ink,
                        ),
                      ),
                    ),
                    if (service != null) ...[
                      const SizedBox(width: 8),
                      service!
                          ? const ViewTag(
                              icon: LucideIcons.stethoscope,
                              text: 'Labour',
                              fg: Color(0xFF4338CA),
                              bg: Color(0xFFE0E7FF),
                            )
                          : const ViewTag(
                              icon: LucideIcons.package,
                              text: 'Part',
                              fg: Color(0xFF047857),
                              bg: Color(0xFFECFDF5),
                            ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, c) {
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
              children: [
                Expanded(
                  child: Text(
                    '$q × ${formatAmount(unit)}',
                    style: AppText.xs.copyWith(
                      color: Tone.muted,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
                Text(
                  'Total ${formatAmount(amount)}',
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

/// The returned lines, each its own card, under one titled section.
class _Items extends StatelessWidget {
  const _Items(this.cards);
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) => ViewSection(
    icon: LucideIcons.packageOpen,
    title: 'Returned Items',
    child: cards.isEmpty
        ? Text(
            'No items on this return.',
            style: AppText.xs.copyWith(color: Tone.muted),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, card) in cards.indexed) ...[
                if (i > 0) const SizedBox(height: 10),
                card,
              ],
            ],
          ),
  );
}

/// A tappable accent link inside a line of text.
InlineSpan _link(String text, VoidCallback onTap) => WidgetSpan(
  alignment: PlaceholderAlignment.baseline,
  baseline: TextBaseline.alphabetic,
  child: GestureDetector(
    onTap: onTap,
    child: Text(
      text,
      style: AppText.xs.copyWith(
        fontWeight: FontWeight.w700,
        color: Tone.accent,
      ),
    ),
  ),
);

ListView _detailList(BuildContext context, List<Widget> children) => ListView(
  padding: EdgeInsets.fromLTRB(
    16,
    16,
    16,
    32 + MediaQuery.paddingOf(context).bottom,
  ),
  children: children,
);

/// Cancel Return, pinned to the bottom: stock goes back out and an unused
/// credit note is voided.
class _CancelReturnBar extends ConsumerWidget {
  const _CancelReturnBar(this.id, this.r);
  final int id;
  final ClientReturn r;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PinnedActionBar(
    child: AppButton.positive(
      label: 'Cancel Return',
      icon: LucideIcons.ban,
      expand: true,
      onPressed: () async {
        final ok = await showConfirmSheet(
          context,
          title: 'Cancel ${r.number}?',
          message: r.action == 'CREDIT_NOTE'
              ? "The credit note is voided and returned parts leave stock again. This can't be undone."
              : "Returned parts leave stock again. This can't be undone.",
          yes: 'Cancel Return',
          no: 'Keep It',
        );
        if (!ok) return;
        final err = await ref.read(clientReturnDetail(id).notifier).cancel();
        if (context.mounted) toast(context, err ?? '${r.number} cancelled');
      },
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
    // A cash refund has been paid out, so only other returns can be undone
    final cancellable =
        r != null &&
        r.status == 'COMPLETED' &&
        r.action != 'CASH_REFUND' &&
        (ref.watch(returnsApiProvider)?.canCancel ?? false);
    return Scaffold(
      backgroundColor: Tone.canvas,
      extendBody: true,
      bottomNavigationBar: cancellable ? _CancelReturnBar(id, r) : null,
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
              child: _detailList(context, [
                _HeroCard(
                  number: r.number,
                  status: _StatusBadge(r.status),
                  name: r.clientName.isEmpty
                      ? 'Walk-in Customer'
                      : r.clientName,
                  onName: clientId != null && r.clientName.isNotEmpty
                      ? () => openClient(context, clientId)
                      : null,
                  who: _invoiceLine(context, r),
                  facts: [
                    ('RETURN DATE', LucideIcons.calendar, _day(r.date)),
                    ('ACTION', LucideIcons.wallet, statusWords(r.action)),
                    if (r.refundMode.isNotEmpty)
                      ('REFUND MODE', LucideIcons.creditCard, r.refundMode),
                    if (r.reference.isNotEmpty)
                      ('REFERENCE ID', LucideIcons.hash, r.reference),
                    ('STOCK HANDLING', LucideIcons.warehouse, r.stockLabel),
                  ],
                  reason: r.reason,
                  notes: r.notes,
                  split: r.advanceRefund > 0
                      ? [
                          (
                            'Applied advance refunded',
                            formatAmount(r.advanceRefund),
                          ),
                          (
                            'Regular payment refunded',
                            formatAmount(r.regularRefund),
                          ),
                        ]
                      : const [],
                  valueLabel: 'REFUND VALUE',
                  value: formatAmount(r.amount),
                  itemCount: r.itemCount,
                ),
                const SizedBox(height: 16),
                _Items([
                  for (final it in r.items)
                    _ItemCard(
                      name: it.name,
                      service: it.service,
                      batch: it.batchNumber.ifEmptyDash,
                      qty: it.quantity,
                      unit: it.unitRefund,
                      amount: it.total,
                      unitLabel: 'UNIT REFUND',
                    ),
                ]),
                if (r.action == 'CASH_REFUND') ...[
                  const SizedBox(height: 16),
                  _Receipts(r.receipts),
                ],
              ]),
            ),
    );
  }
}

class _Receipts extends StatelessWidget {
  const _Receipts(this.receipts);
  final List<RefundReceipt> receipts;

  @override
  Widget build(BuildContext context) => ViewSection(
    title: 'Return Receipts',
    icon: LucideIcons.receipt,
    child: receipts.isEmpty
        ? Text(
            'No refund receipt details are available for this return.',
            style: AppText.xs.copyWith(color: Tone.muted),
          )
        : Column(
            children: [
              for (final (i, p) in receipts.indexed) ...[
                if (i > 0) const Divider(height: 20, color: Tone.hairline),
                Row(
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
                              if (p.reference.isNotEmpty) 'Ref ${p.reference}',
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
                        fontFeatures: tabular,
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
              child: _detailList(context, [
                _HeroCard(
                  number: r.number,
                  status: _StatusBadge(r.status),
                  name: r.vendorName.ifEmptyDash,
                  who: Text(
                    'Supplier',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                  facts: [
                    ('RETURN DATE', LucideIcons.calendar, _day(r.date)),
                    ('PICKUP DATE', LucideIcons.truck, _day(r.pickupDate)),
                    (
                      'SETTLEMENT',
                      LucideIcons.wallet,
                      statusWords(r.settlement),
                    ),
                    ('GRN', LucideIcons.clipboardList, 'GRN-${r.grnId}'),
                    (
                      'SUPPLIER INVOICE',
                      LucideIcons.fileText,
                      r.invoiceNo.ifEmptyDash,
                    ),
                  ],
                  reason: r.reason,
                  notes: r.notes,
                  valueLabel: 'RETURN VALUE',
                  value: formatAmount(r.amount),
                  itemCount: r.itemCount,
                ),
                const SizedBox(height: 16),
                _Items([
                  for (final it in r.items)
                    _ItemCard(
                      name: it.product,
                      service: null,
                      batch: it.batchNumber.ifEmptyDash,
                      qty: it.quantity,
                      unit: it.unitCost,
                      amount: it.total,
                      unitLabel: 'UNIT COST',
                    ),
                ]),
              ]),
            ),
    );
  }
}

extension on String {
  String get ifEmptyDash => isEmpty ? '—' : this;
}
