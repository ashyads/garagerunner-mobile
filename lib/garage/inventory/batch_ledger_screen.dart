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
import '../data/garage_models.dart';
import 'inventory_data.dart';
import 'inventory_screen.dart' show CountTabs, FilterPill, ResultLine;
import 'item_detail_screen.dart' show batchColors, openItem;
import 'csv_export.dart';

/// Batch Ledger, which the menu also lists as Inventory Report (the
/// dashboard's `/inventory/batch-ledger`, mobile view): every stock batch
/// with its GRN and supplier, expiry, quantity in / used / left, a "Use
/// First" marker on the earliest-expiring live batch of each product, and
/// its status. Status tabs, category / supplier / sort filters; a card
/// opens the item.

void openBatchLedger(
  BuildContext context, {
  String title = 'Batch Ledger',
  String query = '',
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => BatchLedgerScreen(pushed: true, title: title, query: query),
  ),
);

enum LedgerSort {
  expiry('Expiry (Soonest)'),
  received('Recently Received'),
  product('Product'),
  value('Stock Value');

  const LedgerSort(this.label);
  final String label;
}

double _r2(num n) => (n * 100).roundToDouble() / 100;

/// One batch as the ledger shows it.
class LedgerRow {
  LedgerRow({
    required this.batch,
    required this.status,
    required this.name,
    required this.code,
    required this.category,
    required this.unit,
    required this.mrp,
    required this.sale,
    required this.cost,
    this.grnNo,
  });

  final Batch batch;
  final BatchStatus status;
  final String name;
  final String code;

  /// The product's first category.
  final String category;

  /// Dispense UoM.
  final String unit;

  /// Per dispense unit.
  final double mrp;
  final double sale;
  final double cost;

  /// Null for opening stock.
  final String? grnNo;

  /// The batch to sell from first (FEFO).
  bool fefo = false;

  double get used => (batch.initial - batch.current).clamp(0, double.infinity);
  double get value => batch.current * cost;
}

/// Every batch, with "Use First" on the earliest-expiring usable batch of
/// each product that has more than one (oldest received when none
/// expire).
List<LedgerRow> ledgerRows(InventoryState inv, Map<int, String> grnNumbers) {
  final rows = [
    for (final b in inv.batches)
      () {
        final p = inv.product(b.productId);
        final upp = p?.unitsPerPack ?? 1;
        return LedgerRow(
          batch: b,
          status: inv.batchStatus(b),
          name: p?.name ?? b.productId,
          code: p?.code ?? '',
          category: p?.categories.firstOrNull ?? '—',
          unit: p?.dispenseUom ?? 'unit',
          mrp: p?.mrp ?? 0,
          sale: p?.selling ?? 0,
          cost: _r2(b.purchaseRate / (upp > 0 ? upp : 1)),
          grnNo: b.grnId == null
              ? null
              : grnNumbers[b.grnId] ?? 'GRN-${b.grnId}',
        );
      }(),
  ];
  final byProduct = <String, List<LedgerRow>>{};
  for (final r in rows) {
    if (r.status == BatchStatus.depleted || r.status == BatchStatus.expired) {
      continue;
    }
    (byProduct[r.batch.productId] ??= []).add(r);
  }
  for (final list in byProduct.values) {
    if (list.length < 2) continue;
    list.sort((a, b) {
      final e = (a.batch.expiry ?? '9999').compareTo(b.batch.expiry ?? '9999');
      return e != 0 ? e : a.batch.received.compareTo(b.batch.received);
    });
    list.first.fefo = true;
  }
  return rows;
}

const _tabs = [
  BatchStatus.active,
  BatchStatus.expiring,
  BatchStatus.low,
  BatchStatus.expired,
  BatchStatus.depleted,
];

class BatchLedgerScreen extends ConsumerStatefulWidget {
  const BatchLedgerScreen({
    super.key,
    this.pushed = false,
    this.title = 'Batch Ledger',
    this.query = '',
  });

  final bool pushed;

  /// Search to start with (a GRN's batch number).
  final String query;

  /// "Batch Ledger" or "Inventory Report": the same page under either
  /// menu entry, as on the web.
  final String title;

  @override
  ConsumerState<BatchLedgerScreen> createState() => _BatchLedgerState();
}

class _BatchLedgerState extends ConsumerState<BatchLedgerScreen> {
  late String _query = widget.query;

  /// Null is All.
  BatchStatus? _tab;
  String? _category;
  String? _supplier;
  LedgerSort _sort = LedgerSort.expiry;

  @override
  Widget build(BuildContext context) {
    final inv = ref.watch(inventoryStore);
    final rows = ledgerRows(inv, ref.watch(grnNumbersProvider));
    final suppliers = <String>{
      for (final r in rows) ?r.batch.supplier,
    }.toList();

    final q = _query.trim().toLowerCase();
    final shown = [
      for (final r in rows)
        if ((_tab == null || r.status == _tab) &&
            (_category == null || r.category == _category) &&
            (_supplier == null || r.batch.supplier == _supplier) &&
            (q.isEmpty ||
                [
                  r.name,
                  r.code,
                  r.batch.batchNo,
                  r.grnNo ?? '',
                  r.batch.supplier ?? '',
                ].join('|').toLowerCase().contains(q)))
          r,
    ];
    int byExpiry(LedgerRow a, LedgerRow b) =>
        (a.batch.expiry ?? '9999').compareTo(b.batch.expiry ?? '9999');
    shown.sort(switch (_sort) {
      LedgerSort.expiry => byExpiry,
      LedgerSort.received => (a, b) => b.batch.received.compareTo(
        a.batch.received,
      ),
      LedgerSort.product => (a, b) {
        final n = a.name.compareTo(b.name);
        return n != 0 ? n : byExpiry(a, b);
      },
      LedgerSort.value => (a, b) => b.value.compareTo(a.value),
    });

    int count(BatchStatus s) => rows.where((r) => r.status == s).length;
    final live = rows.where((r) => r.status != BatchStatus.depleted).toList();
    final stockValue = live.fold(0.0, (s, r) => s + r.value);
    final expiredValue = rows
        .where((r) => r.status == BatchStatus.expired)
        .fold(0.0, (s, r) => s + r.value);
    final tiles = [
      (
        'Live Batches',
        LucideIcons.layers,
        '${live.length}',
        '${rows.length} batches in all',
      ),
      (
        'Stock Value',
        LucideIcons.indianRupee,
        lakhs(stockValue, formatInr),
        'At purchase cost',
      ),
      (
        'Expiring Soon',
        LucideIcons.calendarClock,
        '${count(BatchStatus.expiring)}',
        'Within 120 days',
      ),
      (
        'Expired',
        LucideIcons.timerOff,
        '${count(BatchStatus.expired)}',
        expiredValue > 0
            ? '${formatInr(expiredValue.roundToDouble())} to return or '
                  'write off'
            : 'Nothing expired',
      ),
    ];

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: widget.title,
            showBack: widget.pushed,
            actions: [
              AppButton.negative(
                label: 'Export',
                icon: LucideIcons.download,
                size: AppButtonSize.small,
                onPressed: () => exportCsv(
                  context,
                  ref,
                  filename: 'batch-ledger.csv',
                  rows: [
                    [
                      'Product',
                      'Code',
                      'Batch No.',
                      'GRN',
                      'Supplier',
                      'Mfg',
                      'Expiry',
                      'MRP',
                      'Purchase Rate',
                      'Selling Rate',
                      'Qty In',
                      'Qty Used',
                      'Balance',
                      'FEFO',
                      'Status',
                    ],
                    for (final r in shown)
                      [
                        r.name,
                        r.code,
                        r.batch.batchNo,
                        r.grnNo ?? 'Opening stock',
                        r.batch.supplier ?? '',
                        r.batch.mfg ?? '',
                        r.batch.expiry ?? '',
                        csvNum(r.mrp),
                        csvNum(r.cost),
                        csvNum(r.sale),
                        csvNum(r.batch.initial),
                        csvNum(r.used),
                        csvNum(r.batch.current),
                        r.fefo ? 'Use First' : '',
                        r.status.label,
                      ],
                  ],
                  count: shown.length,
                  what: 'batches',
                ),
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
                        hint: 'Search by product, batch, GRN or supplier',
                        initialValue: widget.query,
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
                    child: CountTabs<BatchStatus?>(
                      active: _tab,
                      tabs: [
                        (null, 'All', LucideIcons.layoutGrid, rows.length),
                        for (final s in _tabs) (s, s.label, null, count(s)),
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
                            icon: LucideIcons.layoutGrid,
                            label: _category ?? 'All Categories',
                            on: _category != null,
                            onTap: () async {
                              final v = await showAppPicker<String?>(
                                context,
                                title: 'Category',
                                selected: _category,
                                options: [
                                  const DropOption(null, 'All Categories'),
                                  for (final c in inv.categories)
                                    DropOption(c, c),
                                ],
                              );
                              if (v != null) {
                                setState(() => _category = v.value);
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                          FilterPill(
                            icon: LucideIcons.building2,
                            label: _supplier ?? 'All Suppliers',
                            on: _supplier != null,
                            onTap: () async {
                              final v = await showAppPicker<String?>(
                                context,
                                title: 'Supplier',
                                selected: _supplier,
                                options: [
                                  const DropOption(null, 'All Suppliers'),
                                  for (final s in suppliers) DropOption(s, s),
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
                            on: _sort != LedgerSort.expiry,
                            onTap: () async {
                              final v = await showAppPicker<LedgerSort>(
                                context,
                                title: 'Sort By',
                                selected: _sort,
                                options: [
                                  for (final s in LedgerSort.values)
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
                      '${shown.length} batch${shown.length == 1 ? '' : 'es'}',
                    ),
                  ),
                  if (shown.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: SectionCard(
                          child: EmptyNote(
                            icon: LucideIcons.layers,
                            text: 'No batches found.',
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
                      itemBuilder: (_, i) => LedgerCard(row: shown[i]),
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
}

/// "↑ Use First", on the batch to sell from first.
class UseFirstPill extends StatelessWidget {
  const UseFirstPill({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xFFEEF2FF),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(LucideIcons.arrowUp, size: 12, color: Tone.accent),
        const SizedBox(width: 2),
        Text(
          'Use First',
          style: AppText.xs.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Tone.accent,
          ),
        ),
      ],
    ),
  );
}

/// One batch, as the web's phone card in the app's card style: product,
/// batch no · GRN, status and Use First; then Expiry, Used / In and
/// Balance. Opens the item.
class LedgerCard extends StatelessWidget {
  const LedgerCard({super.key, required this.row});

  final LedgerRow row;

  @override
  Widget build(BuildContext context) {
    final r = row;
    final b = r.batch;
    final (bg, fg) = batchColors(r.status);
    String n(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => openItem(context, b.productId),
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
                            r.name,
                            style: AppText.base.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Tone.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: b.batchNo,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Tone.body,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                TextSpan(
                                  text: ' · ${r.grnNo ?? 'Opening stock'}',
                                ),
                              ],
                            ),
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Pill(r.status.label, fg: fg, bg: bg),
                        if (r.fefo) ...[
                          const SizedBox(height: 4),
                          const UseFirstPill(),
                        ],
                      ],
                    ),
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
                    CardStat(
                      label: 'Expiry',
                      value: b.expiry == null
                          ? 'No expiry'
                          : fmtIsoDay(b.expiry),
                      color: r.status == BatchStatus.expired
                          ? Tone.negative
                          : null,
                    ),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Used / In',
                      value: '${n(r.used)} / ${n(b.initial)}',
                    ),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Balance',
                      value: qtyText(b.current, r.unit),
                    ),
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
