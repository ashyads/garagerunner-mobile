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
import 'batch_ledger_screen.dart' show openBatchLedger;
import 'grn_detail_screen.dart';
import 'grn_form.dart';
import 'inventory_data.dart' show fmtIsoDay, lakhs;
import 'inventory_screen.dart' show CountTabs, FilterPill, ResultLine;
import 'procurement_data.dart';
import 'purchase_orders_screen.dart' show monthNames;
import 'supplier_detail_screen.dart' show grnPayColors;
import 'csv_export.dart';
import 'grn_scan.dart';

/// Goods Receipts (the dashboard's `/inventory/grn`, phone view): GRNs,
/// amount due, this month's receipts and batches created up top; All ·
/// Completed · Draft; search by GRN, invoice, supplier, product or batch;
/// payment and supplier filters; a card per GRN with its payment and Print
/// Labels; Export, and Scan GRN to read a supplier invoice into a draft.

void openGrns(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const GrnsScreen(pushed: true)));

const grnDraftColors = (Color(0xFFFEF9C3), Color(0xFF854D0E));
const grnDoneColors = (Color(0xFFE6F8F0), Color(0xFF12B76A));

enum _GrnTab { completed, draft }

class GrnsScreen extends ConsumerStatefulWidget {
  const GrnsScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<GrnsScreen> createState() => _GrnsState();
}

class _GrnsState extends ConsumerState<GrnsScreen> {
  String _query = '';
  _GrnTab? _tab;
  GrnPayStatus? _payment;
  int? _supplier;

  @override
  Widget build(BuildContext context) {
    final proc = ref.watch(procurementProvider);
    final rows = [for (final g in proc.grns) (g: g, m: proc.grnMath(g))];
    final q = _query.trim().toLowerCase();
    final shown =
        [
          for (final r in rows)
            if (!(_tab == _GrnTab.draft && !r.g.draft) &&
                !(_tab == _GrnTab.completed && r.g.draft) &&
                (_payment == null || (!r.g.draft && r.m.payment == _payment)) &&
                (_supplier == null || proc.supplierIdOf(r.g) == _supplier) &&
                (q.isEmpty ||
                    [
                      r.g.no,
                      r.g.supplier,
                      r.g.invoiceNo,
                      if (r.g.poId != null) proc.poNo(r.g.poId!),
                      for (final b in r.g.batches) '${b.name}|${b.batchNo}',
                    ].join('|').toLowerCase().contains(q)))
              r,
        ]..sort((a, b) {
          final c = b.g.date.compareTo(a.g.date);
          return c != 0 ? c : b.g.id - a.g.id;
        });

    final posted = rows.where((r) => !r.g.draft).toList();
    final drafts = rows.length - posted.length;
    final due = posted.fold(0.0, (s, r) => s + r.m.balance);
    final dueCount = posted.where((r) => r.m.balance > 0).length;
    final month = proc.inv.today.substring(0, 7);
    final inMonth = posted.where((r) => r.g.date.startsWith(month)).toList();
    final tiles = [
      (
        'Goods Receipts',
        LucideIcons.packageCheck,
        '${posted.length}',
        '$drafts draft${drafts == 1 ? '' : 's'} pending',
        null,
      ),
      (
        'Amount Due',
        LucideIcons.indianRupee,
        lakhs(due, formatInr),
        '$dueCount GRN${dueCount == 1 ? '' : 's'} unpaid or partial',
        null,
      ),
      (
        'Received This Month',
        LucideIcons.receiptIndianRupee,
        lakhs(inMonth.fold(0.0, (s, r) => s + r.m.total), formatInr),
        '${inMonth.length} GRN${inMonth.length == 1 ? '' : 's'} in '
            '${monthNames[int.parse(month.substring(5)) - 1]}',
        null,
      ),
      (
        'Batches Created',
        LucideIcons.layers,
        '${posted.fold(0, (s, r) => s + r.g.batches.length)}',
        'See the batch ledger',
        () => openBatchLedger(context),
      ),
    ];
    final filtered =
        q.isNotEmpty || _payment != null || _supplier != null || _tab != null;

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Goods Receipts',
            showBack: widget.pushed,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.download,
                tooltip: 'Export',
                onTap: () => exportCsv(
                  context,
                  ref,
                  filename: 'grns.csv',
                  rows: [
                    [
                      'GRN No.',
                      'Linked PO',
                      'Supplier',
                      'Invoice No.',
                      'GRN Date',
                      'Items',
                      'Total',
                      'Paid',
                      'Balance',
                      'Payment',
                      'Status',
                    ],
                    for (final r in shown)
                      [
                        r.g.no,
                        r.g.poId == null ? 'Direct' : proc.poNo(r.g.poId!),
                        r.g.supplier,
                        r.g.invoiceNo,
                        r.g.date,
                        r.g.batches.length,
                        csvNum(r.m.total),
                        csvNum(r.m.paid),
                        csvNum(r.m.balance),
                        r.g.draft ? '' : r.m.payment.label,
                        r.g.draft ? 'Draft' : 'Completed',
                      ],
                  ],
                  count: shown.length,
                  what: 'GRNs',
                ),
              ),
              const SizedBox(width: 8),
              HeaderIconButton(
                icon: LucideIcons.scanLine,
                tooltip: 'Scan GRN',
                onTap: () => scanGrn(context),
              ),
              const SizedBox(width: 8),
              AppButton.positive(
                label: 'New GRN',
                icon: LucideIcons.plus,
                size: AppButtonSize.small,
                onPressed: () async {
                  final g = await openGrnForm(context);
                  if (g != null && context.mounted) openGrn(context, g.id);
                },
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
                        hint:
                            'Search by GRN, invoice, supplier, product or '
                            'batch',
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
                          final (title, icon, v, note, onTap) = tiles[i];
                          final tile = StatTile(
                            title: title,
                            icon: icon,
                            value: v,
                            growth: null,
                            hero: i == 0,
                            note: note,
                          );
                          return onTap == null
                              ? tile
                              : GestureDetector(onTap: onTap, child: tile);
                        },
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: CountTabs<_GrnTab?>(
                      active: _tab,
                      tabs: [
                        (null, 'All', LucideIcons.layoutGrid, rows.length),
                        (_GrnTab.completed, 'Completed', null, posted.length),
                        (_GrnTab.draft, 'Draft', null, drafts),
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
                            icon: LucideIcons.wallet,
                            label: _payment?.label ?? 'All Payment Status',
                            on: _payment != null,
                            onTap: () async {
                              final v = await showAppPicker<GrnPayStatus?>(
                                context,
                                title: 'Payment',
                                selected: _payment,
                                options: [
                                  const DropOption(null, 'All Payment Status'),
                                  for (final s in [
                                    GrnPayStatus.unpaid,
                                    GrnPayStatus.partial,
                                    GrnPayStatus.paid,
                                  ])
                                    DropOption(s, s.label),
                                ],
                              );
                              if (v != null) {
                                setState(() => _payment = v.value);
                              }
                            },
                          ),
                          const SizedBox(width: 8),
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
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: ResultLine(
                      '${shown.length} GRN${shown.length == 1 ? '' : 's'}',
                    ),
                  ),
                  if (shown.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: SectionCard(
                          child: EmptyNote(
                            icon: LucideIcons.packageCheck,
                            text: filtered
                                ? 'No GRNs match your search or filters.'
                                : 'No GRNs yet.',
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
                      itemBuilder: (_, i) => _GrnCard(
                        grn: shown[i].g,
                        math: shown[i].m,
                        poNo: shown[i].g.poId == null
                            ? null
                            : proc.poNo(shown[i].g.poId!),
                      ),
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

/// The payment pill with what is still due under it; "—" on a draft.
class GrnPayCell extends StatelessWidget {
  const GrnPayCell({super.key, required this.grn, required this.math});

  final Grn grn;
  final GrnMath math;

  @override
  Widget build(BuildContext context) {
    if (grn.draft) {
      return Text('—', style: AppText.sm.copyWith(color: Tone.faint));
    }
    final (bg, fg) = grnPayColors(math.payment);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Pill(math.payment.label, fg: fg, bg: bg),
        if (math.balance > 0) ...[
          Text(
            '${formatInr(math.balance)} due',
            style: AppText.xs.copyWith(
              fontWeight: FontWeight.w600,
              color: Tone.negative,
            ),
          ),
        ],
      ],
    );
  }
}

/// The web's phone card in the app's card style: number with its PO (or
/// Direct), supplier and status; Date, Invoice and Total; then payment and
/// Labels.
class _GrnCard extends StatelessWidget {
  const _GrnCard({required this.grn, required this.math, this.poNo});

  final Grn grn;
  final GrnMath math;
  final String? poNo;

  @override
  Widget build(BuildContext context) {
    final g = grn;
    final (bg, fg) = g.draft ? grnDraftColors : grnDoneColors;
    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => openGrn(context, g.id),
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
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: g.no),
                                TextSpan(
                                  text: '   ${poNo ?? 'Direct'}',
                                  style: AppText.xs.copyWith(
                                    fontWeight: FontWeight.w400,
                                    color: Tone.muted,
                                  ),
                                ),
                              ],
                            ),
                            style: AppText.base.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Tone.accent,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            g.supplier,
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
                    Pill(g.draft ? 'Draft' : 'Completed', fg: fg, bg: bg),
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
                    CardStat(label: 'Date', value: fmtIsoDay(g.date)),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Invoice',
                      value: g.invoiceNo.isEmpty ? '—' : g.invoiceNo,
                    ),
                    const CardStatDivider(),
                    CardStat(label: 'Total', value: formatInr(math.total)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
                constraints: const BoxConstraints(minHeight: 48),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: GrnPayCell(grn: g, math: math),
                      ),
                    ),
                    if (!g.draft)
                      TextButton.icon(
                        onPressed: () => printGrnLabels(context, g),
                        icon: const Icon(LucideIcons.printer, size: 15),
                        label: const Text('Labels'),
                        style: TextButton.styleFrom(
                          foregroundColor: Tone.accent,
                          textStyle: AppText.sm.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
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
