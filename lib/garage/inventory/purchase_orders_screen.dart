import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_screen.dart'
    show CardStat, CardStatDivider, StatTile;
import '../../features/clients/clients_widgets.dart';
import '../../features/documents/pdf_viewer_screen.dart' show openPdf;
import '../data/garage_models.dart';
import '../invoices/garage_pdf.dart' show garagePoPdfUrl;
import 'inventory_data.dart' show fmtIsoDay, lakhs;
import 'inventory_screen.dart' show CountTabs, FilterPill, ResultLine;
import 'procurement_data.dart';
import 'purchase_order_detail_screen.dart';
import 'purchase_order_form.dart';
import 'supplier_detail_screen.dart' show poColors;
import 'csv_export.dart';

/// Purchase Orders (the dashboard's `/inventory/purchase-orders`, phone
/// view): POs, open orders, pending value and this month's orders up top;
/// All · Draft · Pending · Partial · Completed · Cancelled; search by PO
/// number, supplier or product; supplier and sort filters; a card per PO
/// that opens it, with Download PO.

void openPurchaseOrders(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => const PurchaseOrdersScreen(pushed: true),
  ),
);

enum PoSort {
  latest('Newest First'),
  oldest('Oldest First'),
  value('Highest Value');

  const PoSort(this.label);
  final String label;
}

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// Opens the PO's PDF.
void downloadPo(BuildContext context, PurchaseOrder po) =>
    openPdf(context, garagePoPdfUrl(po.id), title: po.no);

class PurchaseOrdersScreen extends ConsumerStatefulWidget {
  const PurchaseOrdersScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<PurchaseOrdersScreen> createState() => _PosState();
}

typedef _PoRow = ({
  PurchaseOrder po,
  PoStatus st,
  String supplier,
  double total,
  int received,
});

class _PosState extends ConsumerState<PurchaseOrdersScreen> {
  String _query = '';

  /// Null is All.
  PoStatus? _tab;
  int? _supplier;
  PoSort _sort = PoSort.latest;

  @override
  Widget build(BuildContext context) {
    final proc = ref.watch(procurementProvider);
    final rows = <_PoRow>[
      for (final po in proc.pos)
        (
          po: po,
          st: proc.poStatus(po),
          supplier: proc.supplier(po.supplierId)?.name ?? '—',
          total: poMath(po).total,
          received: po.items
              .where((i) => proc.receivedPacks(po, i) >= i.qty)
              .length,
        ),
    ];
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final r in rows)
        if ((_tab == null || r.st == _tab) &&
            (_supplier == null || r.po.supplierId == _supplier) &&
            (q.isEmpty ||
                [
                  r.po.no,
                  r.supplier,
                  for (final i in r.po.items)
                    proc.inv.product(i.productId)?.name ?? '',
                ].join('|').toLowerCase().contains(q)))
          r,
    ];
    shown.sort(switch (_sort) {
      PoSort.latest => (a, b) {
        final c = b.po.date.compareTo(a.po.date);
        return c != 0 ? c : b.po.id - a.po.id;
      },
      PoSort.oldest => (a, b) {
        final c = a.po.date.compareTo(b.po.date);
        return c != 0 ? c : a.po.id - b.po.id;
      },
      PoSort.value => (a, b) => b.total.compareTo(a.total),
    });

    int count(PoStatus s) => rows.where((r) => r.st == s).length;
    final open = rows.where(
      (r) => r.st == PoStatus.sent || r.st == PoStatus.partial,
    );
    final pendingValue = open.fold(0.0, (s, r) {
      var v = 0.0;
      for (final i in r.po.items) {
        v += poItemMath(
          qty: proc.remainingPacks(r.po, i),
          rate: i.rate,
          discPct: i.discPct,
          gst: i.gst,
        ).amount;
      }
      return s + v;
    });
    final month = proc.inv.today.substring(0, 7);
    final monthValue = rows
        .where(
          (r) =>
              r.st != PoStatus.draft &&
              r.st != PoStatus.cancelled &&
              r.po.date.startsWith(month),
        )
        .fold(0.0, (s, r) => s + r.total);
    final drafts = count(PoStatus.draft);
    final tiles = [
      (
        'Purchase Orders',
        LucideIcons.shoppingCart,
        '${rows.length}',
        '$drafts draft${drafts == 1 ? '' : 's'} not sent',
      ),
      (
        'Open Orders',
        LucideIcons.truck,
        '${open.length}',
        '${count(PoStatus.partial)} partly received',
      ),
      (
        'Pending Value',
        LucideIcons.indianRupee,
        lakhs(pendingValue, formatInr),
        'Ordered, not yet received',
      ),
      (
        'Ordered This Month',
        LucideIcons.fileText,
        lakhs(monthValue, formatInr),
        'Sent POs in ${monthNames[int.parse(month.substring(5)) - 1]}',
      ),
    ];
    final filtered = q.isNotEmpty || _supplier != null || _tab != null;

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Purchase Orders',
            showBack: widget.pushed,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.download,
                tooltip: 'Export',
                onTap: () => exportCsv(
                  context,
                  ref,
                  filename: 'purchase-orders.csv',
                  rows: [
                    [
                      'PO No.',
                      'Supplier',
                      'Date',
                      'Items',
                      'Lines Received',
                      'Total',
                      'Status',
                    ],
                    for (final r in shown)
                      [
                        r.po.no,
                        r.supplier,
                        r.po.date,
                        r.po.items.length,
                        '${r.received}/${r.po.items.length}',
                        csvNum(r.total),
                        r.st.label,
                      ],
                  ],
                  count: shown.length,
                  what: 'purchase orders',
                ),
              ),
              const SizedBox(width: 8),
              AppButton.positive(
                label: 'New PO',
                icon: LucideIcons.plus,
                size: AppButtonSize.small,
                onPressed: () => _newPo(context),
              ),
            ],
          ),
          Expanded(
            child: AppRefresh(
              onRefresh: mockRefresh,
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: AppSearchField(
                        hint: 'Search by PO number, supplier or product',
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 148,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                        itemCount: tiles.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, i) {
                          final (title, icon, v, note) = tiles[i];
                          return StatTile(
                            title: title,
                            icon: icon,
                            value: v,
                            growth: null,
                            hero: i == 0,
                            note: note,
                          );
                        },
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: CountTabs<PoStatus?>(
                      active: _tab,
                      tabs: [
                        (null, 'All', LucideIcons.layoutGrid, rows.length),
                        for (final s in PoStatus.values)
                          (s, s.label, null, count(s)),
                      ],
                      onTap: (t) => setState(() => _tab = t),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Row(
                        children: [
                          FilterPill(
                            icon: LucideIcons.building2,
                            label: _supplier == null
                                ? 'All Suppliers'
                                : proc.supplier(_supplier)?.name ?? 'Supplier',
                            on: _supplier != null,
                            onTap: () async {
                              final v = await showAppPicker<int?>(
                                context,
                                title: 'Supplier',
                                selected: _supplier,
                                options: [
                                  const DropOption(null, 'All Suppliers'),
                                  for (final s in proc.suppliers)
                                    DropOption(s.id, s.name),
                                ],
                              );
                              if (v != null) {
                                setState(() => _supplier = v.value);
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                          FilterPill(
                            icon: LucideIcons.arrowUpDown,
                            label: 'Sort: ${_sort.label}',
                            on: _sort != PoSort.latest,
                            onTap: () async {
                              final v = await showAppPicker<PoSort>(
                                context,
                                title: 'Sort By',
                                selected: _sort,
                                options: [
                                  for (final s in PoSort.values)
                                    DropOption(s, s.label),
                                ],
                              );
                              if (v != null) setState(() => _sort = v.value);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: ResultLine(
                      '${shown.length} purchase order'
                      '${shown.length == 1 ? '' : 's'}',
                    ),
                  ),
                  if (shown.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: SectionCard(
                          child: EmptyNote(
                            icon: LucideIcons.shoppingCart,
                            text: filtered
                                ? 'No purchase orders match your search or '
                                      'filters.'
                                : 'No purchase orders yet.',
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    // Clear of the phone's own buttons when opened full
                    // screen from the menu.
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      32 +
                          (widget.pushed
                              ? MediaQuery.paddingOf(context).bottom
                              : 0),
                    ),
                    sliver: SliverList.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) => _PoCard(row: shown[i]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return widget.pushed ? Scaffold(body: body) : body;
  }

  Future<void> _newPo(BuildContext context) async {
    final po = await openPurchaseOrderForm(context);
    if (po != null && context.mounted) openPurchaseOrder(context, po.id);
  }
}

/// The web's phone card in the app's card style: number, supplier and
/// status; Date, Items and Total; then Download PO.
class _PoCard extends StatelessWidget {
  const _PoCard({required this.row});

  final _PoRow row;

  @override
  Widget build(BuildContext context) {
    final r = row;
    final (bg, fg) = poColors(r.st);
    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => openPurchaseOrder(context, r.po.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.po.no,
                            style: AppText.base.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Tone.accent,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            r.supplier,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.sm.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Tone.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Pill(r.st.label, fg: fg, bg: bg),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FB),
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  children: [
                    CardStat(label: 'Date', value: fmtIsoDay(r.po.date)),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Items',
                      value:
                          '${r.po.items.length}'
                          '${r.st == PoStatus.partial ? ' · ${r.received} in' : ''}',
                    ),
                    const CardStatDivider(),
                    CardStat(label: 'Total', value: formatInr(r.total)),
                  ],
                ),
              ),
              Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: TextButton.icon(
                  onPressed: () => downloadPo(context, r.po),
                  icon: const Icon(LucideIcons.download, size: 15),
                  label: const Text('Download PO'),
                  style: TextButton.styleFrom(
                    foregroundColor: Tone.accent,
                    textStyle: AppText.sm.copyWith(fontWeight: FontWeight.w600),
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
