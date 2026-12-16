import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../features/documents/pdf_store.dart' show pdfToolsProvider;
import '../data/garage_models.dart';
import 'inventory_data.dart' show lakhs;
import 'inventory_screen.dart' show CountTabs, FilterPill, ResultLine;
import 'procurement_data.dart';
import 'supplier_detail_screen.dart';
import 'supplier_form.dart';
import 'csv_export.dart';

/// Suppliers (the dashboard's `/inventory/suppliers`, mobile view): the
/// supplier count, what is owed, open POs and this month's purchases up
/// top; Due / Partial / Paid tabs; search by name, contact, GSTIN or city;
/// GST and sort filters; a card per supplier that opens it, with its phone
/// number and Edit / Delete.

void openSuppliers(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(builder: (_) => const SuppliersScreen(pushed: true)),
);

enum SupplierSort {
  name('Name'),
  outstanding('Outstanding'),
  latest('Newest');

  const SupplierSort(this.label);
  final String label;
}

/// Paid green, Partial amber, Due red.
(Color, Color) supplierPayColors(SupplierPay s) => switch (s) {
  SupplierPay.paid => (const Color(0xFFECFDF3), const Color(0xFF067647)),
  SupplierPay.partial => (const Color(0xFFFFFAEB), const Color(0xFFB54708)),
  SupplierPay.due => (Tone.negativeWash, Tone.negative),
};

/// The dialler with [phone] in it; the number is copied when the phone
/// can't open one.
Future<void> callSupplier(
  BuildContext context,
  WidgetRef ref,
  String phone,
) async {
  final opened = await ref.read(pdfToolsProvider).openLink('tel:+91$phone');
  if (opened || !context.mounted) return;
  await Clipboard.setData(ClipboardData(text: '+91$phone'));
  if (context.mounted) toast(context, 'Number copied');
}

/// Edit opens the form; Delete is refused while the supplier has POs or
/// GRNs, and otherwise asks first.
Future<void> deleteSupplier(
  BuildContext context,
  WidgetRef ref,
  Supplier s, {
  VoidCallback? onDeleted,
}) async {
  if (!ref.read(procurementProvider).canDeleteSupplier(s.id)) {
    toast(
      context,
      "${s.name} has purchase orders or GRNs, so it can't be deleted.",
    );
    return;
  }
  final ok = await showConfirmSheet(
    context,
    title: 'Delete Supplier',
    message:
        'Are you sure you want to delete ${s.name}? This action cannot be '
        'undone.',
    icon: LucideIcons.trash2,
    yes: 'Yes, Delete',
    no: 'No, Keep It',
  );
  if (!ok || !context.mounted) return;
  ref.read(procurementStore.notifier).deleteSupplier(s.id);
  toast(context, 'Supplier deleted successfully');
  onDeleted?.call();
}

class SuppliersScreen extends ConsumerStatefulWidget {
  const SuppliersScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<SuppliersScreen> createState() => _SuppliersState();
}

class _SuppliersState extends ConsumerState<SuppliersScreen> {
  String _query = '';

  /// Null is All.
  SupplierPay? _tab;

  /// Null is All; else registered or not.
  bool? _gst;
  SupplierSort _sort = SupplierSort.name;

  @override
  Widget build(BuildContext context) {
    final proc = ref.watch(procurementProvider);
    final rows = [
      for (final s in proc.suppliers) (s, proc.supplierStats(s.id)),
    ];
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final r in rows)
        if ((_tab == null || r.$2.status == _tab) &&
            (_gst == null || r.$1.gstRegistered == _gst) &&
            (q.isEmpty ||
                [
                  r.$1.name,
                  r.$1.legalName ?? '',
                  r.$1.contact ?? '',
                  r.$1.phone ?? '',
                  r.$1.gstin ?? '',
                  r.$1.city ?? '',
                ].join('|').toLowerCase().contains(q)))
          r,
    ];
    shown.sort(switch (_sort) {
      SupplierSort.name => (a, b) => a.$1.name.compareTo(b.$1.name),
      SupplierSort.outstanding => (a, b) => b.$2.outstanding.compareTo(
        a.$2.outstanding,
      ),
      SupplierSort.latest => (a, b) => b.$1.createdOn.compareTo(a.$1.createdOn),
    });

    int count(SupplierPay s) => rows.where((r) => r.$2.status == s).length;
    final outstanding = rows.fold(0.0, (s, r) => s + r.$2.outstanding);
    final month = proc.inv.today.substring(0, 7);
    final monthBilled = proc.grns
        .where((g) => !g.draft && g.date.startsWith(month))
        .fold(0.0, (s, g) => s + proc.grnMath(g).total);
    final monthName = const [
      'January', 'February', 'March', 'April', 'May', 'June', 'July', //
      'August', 'September', 'October', 'November', 'December',
    ][int.parse(month.substring(5)) - 1];
    final tiles = [
      (
        'Suppliers',
        LucideIcons.building2,
        '${rows.length}',
        '${rows.where((r) => r.$1.gstRegistered).length} GST registered',
      ),
      (
        'Total Outstanding',
        LucideIcons.indianRupee,
        lakhs(outstanding, formatInr),
        '${count(SupplierPay.due) + count(SupplierPay.partial)} suppliers '
            'to pay',
      ),
      (
        'Open Purchase Orders',
        LucideIcons.shoppingCart,
        '${proc.openPurchaseOrders.length}',
        'Pending or partly received',
      ),
      (
        'Purchases This Month',
        LucideIcons.truck,
        lakhs(monthBilled, formatInr),
        'Billed on GRNs in $monthName',
      ),
    ];

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Suppliers',
            showBack: widget.pushed,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.download,
                tooltip: 'Export',
                onTap: () => exportCsv(
                  context,
                  ref,
                  filename: 'suppliers.csv',
                  rows: [
                    [
                      'Supplier',
                      'Legal Name',
                      'Contact',
                      'Mobile',
                      'Email',
                      'GSTIN',
                      'Payment Terms',
                      'Outstanding',
                      'Status',
                    ],
                    for (final (s, st) in shown)
                      [
                        s.name,
                        s.legalName ?? '',
                        s.contact ?? '',
                        s.phone ?? '',
                        s.email ?? '',
                        s.gstin ?? 'Unregistered',
                        s.terms ?? '',
                        csvNum(st.outstanding),
                        st.status.label,
                      ],
                  ],
                  count: shown.length,
                  what: 'suppliers',
                ),
              ),
              const SizedBox(width: 8),
              AppButton.positive(
                label: 'New Supplier',
                icon: LucideIcons.plus,
                size: AppButtonSize.small,
                onPressed: () => openSupplierForm(context),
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
                        hint: 'Search by name, contact, GSTIN or city',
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
                    child: CountTabs<SupplierPay?>(
                      active: _tab,
                      tabs: [
                        (null, 'All', LucideIcons.layoutGrid, rows.length),
                        for (final s in [
                          SupplierPay.due,
                          SupplierPay.partial,
                          SupplierPay.paid,
                        ])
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
                            icon: LucideIcons.receiptText,
                            label: switch (_gst) {
                              null => 'GST Status: All',
                              true => 'Registered',
                              false => 'Unregistered',
                            },
                            on: _gst != null,
                            onTap: () async {
                              final v = await showAppPicker<bool?>(
                                context,
                                title: 'GST Status',
                                selected: _gst,
                                options: const [
                                  DropOption(null, 'All'),
                                  DropOption(true, 'Registered'),
                                  DropOption(false, 'Unregistered'),
                                ],
                              );
                              if (v != null) setState(() => _gst = v.value);
                            },
                          ),
                          const SizedBox(width: 8),
                          FilterPill(
                            icon: LucideIcons.arrowUpDown,
                            label: 'Sort: ${_sort.label}',
                            on: _sort != SupplierSort.name,
                            onTap: () async {
                              final v = await showAppPicker<SupplierSort>(
                                context,
                                title: 'Sort By',
                                selected: _sort,
                                options: [
                                  for (final s in SupplierSort.values)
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
                      '${shown.length} supplier${shown.length == 1 ? '' : 's'}',
                    ),
                  ),
                  if (shown.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: SectionCard(
                          child: EmptyNote(
                            icon: LucideIcons.building2,
                            text: q.isNotEmpty || _gst != null
                                ? 'No suppliers match your search or filters.'
                                : 'No suppliers found.',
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
                      itemBuilder: (_, i) => SupplierCard(
                        supplier: shown[i].$1,
                        stats: shown[i].$2,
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

/// "GST" with the GSTIN, or "Unregistered".
class GstBadge extends StatelessWidget {
  const GstBadge(this.supplier, {super.key});

  final Supplier supplier;

  @override
  Widget build(BuildContext context) => supplier.gstRegistered
      ? Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Pill('GST', fg: Color(0xFF067647), bg: Color(0xFFECFDF3)),
            if (supplier.gstin != null)
              Text(
                supplier.gstin!,
                style: AppText.xs.copyWith(
                  color: Tone.muted,
                  letterSpacing: 0.4,
                ),
              ),
          ],
        )
      : const Pill('Unregistered', fg: Tone.body, bg: Tone.wash);
}

/// One supplier, as the web's phone card in the app's card style: name,
/// legal name, GST and the payment status; Contact, Terms and Outstanding;
/// then the phone number with Edit and Delete.
class SupplierCard extends ConsumerWidget {
  const SupplierCard({super.key, required this.supplier, required this.stats});

  final Supplier supplier;
  final SupplierStats stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = supplier;
    final (bg, fg) = supplierPayColors(stats.status);
    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => openSupplier(context, s.id),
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
                            s.name,
                            style: AppText.base.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Tone.ink,
                            ),
                          ),
                          if (s.legalName != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              s.legalName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.xs.copyWith(color: Tone.muted),
                            ),
                          ],
                          const SizedBox(height: 8),
                          GstBadge(s),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Pill(stats.status.label, fg: fg, bg: bg),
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
                    CardStat(label: 'Contact', value: s.contact ?? '—'),
                    const CardStatDivider(),
                    CardStat(label: 'Terms', value: s.terms ?? '—'),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Outstanding',
                      value: formatInr(stats.outstanding),
                      color: stats.outstanding > 0 ? Tone.negative : null,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 2, 6, 2),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (s.phone != null)
                      Flexible(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => callSupplier(context, ref, s.phone!),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 12,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.phone,
                                  size: 14,
                                  color: Tone.accent,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    phoneText(s.phone),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.sm.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: Tone.accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 12,
                        ),
                        child: Text(
                          'No phone',
                          style: AppText.sm.copyWith(color: Tone.faint),
                        ),
                      ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit ${s.name}',
                          onPressed: () =>
                              openSupplierForm(context, editing: s),
                          icon: const Icon(
                            LucideIcons.pencil,
                            size: 17,
                            color: Tone.muted,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete ${s.name}',
                          onPressed: () => deleteSupplier(context, ref, s),
                          icon: const Icon(
                            LucideIcons.trash2,
                            size: 17,
                            color: Tone.muted,
                          ),
                        ),
                      ],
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
