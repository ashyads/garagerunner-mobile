import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/app_snack.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_screen.dart'
    show CardStat, CardStatDivider, StatTile;
import '../../features/clients/clients_widgets.dart';
import '../data/garage_models.dart';
import 'inventory_data.dart';
import 'item_detail_screen.dart';
import 'product_form.dart';
import 'category_sheets.dart';
import 'csv_export.dart';
import 'import_sheet.dart';

/// Master Inventory (the dashboard's `/inventory`, mobile view): search,
/// four key numbers, All / In Stock / Low Stock / Out of Stock / Archived
/// tabs, category and sort filters, and a card per product. A card opens
/// the item; its ⋮ edits, shows batches or archives it.

enum InventoryTab {
  all('All', LucideIcons.layoutGrid),
  inStock('In Stock', LucideIcons.packageCheck),
  low('Low Stock', LucideIcons.triangleAlert),
  out('Out of Stock', LucideIcons.packageX),
  archived('Archived', LucideIcons.archive);

  const InventoryTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum InventorySort {
  name('Name'),
  code('Code'),
  category('Category'),
  stock('Stock'),
  price('Price');

  const InventorySort(this.label);
  final String label;
}

void openInventory(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(builder: (_) => const InventoryScreen(pushed: true)),
);

/// In Stock green, Low Stock amber, Out of Stock red.
(Color, Color) stockColors(StockStatus s) => switch (s) {
  StockStatus.inStock => (const Color(0xFFECFDF3), const Color(0xFF067647)),
  StockStatus.low => (const Color(0xFFFFFAEB), const Color(0xFFB54708)),
  StockStatus.out => (Tone.negativeWash, Tone.negative),
};

class StockChip extends StatelessWidget {
  const StockChip(this.status, {super.key});

  final StockStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = stockColors(status);
    return Pill(status.label, fg: fg, bg: bg);
  }
}

/// "Sale OFF" in rose, as on the web.
class SaleOffPill extends StatelessWidget {
  const SaleOffPill({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF1F2),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      'Sale OFF',
      style: AppText.xs.copyWith(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: const Color(0xFFE11D48),
      ),
    ),
  );
}

/// A product's tags as soft accent pills.
class TagPills extends StatelessWidget {
  const TagPills(this.tags, {super.key});

  final List<String> tags;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final t in tags)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: Tone.selectedWash,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            t,
            style: AppText.xs.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Tone.accent,
            ),
          ),
        ),
    ],
  );
}

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  String _query = '';
  InventoryTab _tab = InventoryTab.all;
  String? _category;
  InventorySort _sort = InventorySort.name;

  @override
  Widget build(BuildContext context) {
    final inv = ref.watch(inventoryStore);
    final rows = [for (final p in inv.products) (p, inv.stockOf(p))];
    final live = [
      for (final r in rows)
        if (!r.$1.archived) r,
    ];
    int count(StockStatus s) => live.where((r) => r.$2.status == s).length;

    final q = _query.trim().toLowerCase();
    final shown = [
      for (final r in rows)
        if ((_tab == InventoryTab.archived ? r.$1.archived : !r.$1.archived) &&
            switch (_tab) {
              InventoryTab.inStock => r.$2.status == StockStatus.inStock,
              InventoryTab.low => r.$2.status == StockStatus.low,
              InventoryTab.out => r.$2.status == StockStatus.out,
              _ => true,
            } &&
            (_category == null || r.$1.categories.contains(_category)) &&
            (q.isEmpty ||
                [
                  r.$1.code,
                  r.$1.name,
                  r.$1.brand,
                  r.$1.hsn,
                  ...r.$1.categories,
                  ...r.$1.tags,
                ].join('|').toLowerCase().contains(q)))
          r,
    ];
    int byName((Product, StockInfo) a, (Product, StockInfo) b) =>
        a.$1.name.toLowerCase().compareTo(b.$1.name.toLowerCase());
    shown.sort(switch (_sort) {
      InventorySort.name => byName,
      InventorySort.code => (a, b) => a.$1.code.compareTo(b.$1.code),
      InventorySort.category => (a, b) {
        final c = (a.$1.categories.firstOrNull ?? '').compareTo(
          b.$1.categories.firstOrNull ?? '',
        );
        return c != 0 ? c : byName(a, b);
      },
      InventorySort.stock => (a, b) => a.$2.qty.compareTo(b.$2.qty),
      InventorySort.price => (a, b) => b.$1.selling.compareTo(a.$1.selling),
    });

    final value = live.fold(0.0, (s, r) => s + r.$2.value);
    final tiles = [
      (
        'Total SKUs',
        LucideIcons.package,
        '${live.length}',
        null as double?,
        'Across ${{for (final r in live) ...r.$1.categories}.length} '
            'categories',
      ),
      (
        'Low Stock Items',
        LucideIcons.triangleAlert,
        '${count(StockStatus.low)}',
        null,
        'At or under critical',
      ),
      (
        'Out of Stock',
        LucideIcons.packageX,
        '${count(StockStatus.out)}',
        null,
        'Restock now',
      ),
      (
        'Inventory Value',
        LucideIcons.indianRupee,
        lakhs(value, formatInr),
        4.0,
        null,
      ),
    ];
    final counts = {
      InventoryTab.all: live.length,
      InventoryTab.inStock: count(StockStatus.inStock),
      InventoryTab.low: count(StockStatus.low),
      InventoryTab.out: count(StockStatus.out),
      InventoryTab.archived: rows.length - live.length,
    };

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Master Inventory',
            showBack: widget.pushed,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.ellipsisVertical,
                tooltip: 'More',
                onTap: () => showActionMenu(
                  context,
                  title: 'Master Inventory',
                  actions: [
                    MenuAction(
                      'Manage Categories',
                      LucideIcons.layoutGrid,
                      () => showManageCategories(context),
                    ),
                    MenuAction(
                      'Import',
                      LucideIcons.upload,
                      () => showImportSheet(context),
                    ),
                    MenuAction(
                      'Export',
                      LucideIcons.download,
                      () => exportCsv(
                        context,
                        ref,
                        filename: 'master-inventory.csv',
                        rows: [
                          [
                            'Code',
                            'Product Name',
                            'Category',
                            'Brand',
                            'HSN',
                            'Stock',
                            'Purchase Price',
                            'Selling Price',
                            'GST',
                            'MRP',
                          ],
                          for (final (p, st) in shown)
                            [
                              p.code,
                              p.name,
                              p.categories.join(', '),
                              p.brand,
                              p.hsn,
                              csvNum(st.qty),
                              csvNum(p.purchase),
                              csvNum(p.selling),
                              '${csvNum(p.gst)}%',
                              csvNum(p.mrp),
                            ],
                        ],
                        count: shown.length,
                        what: 'items',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppButton.positive(
                label: 'New Product',
                icon: LucideIcons.plus,
                size: AppButtonSize.small,
                onPressed: () => createProduct(context),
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
                        hint: 'Search by code, name, brand or HSN',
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
                          final (title, icon, v, growth, note) = tiles[i];
                          return StatTile(
                            title: title,
                            icon: icon,
                            value: v,
                            growth: growth,
                            hero: i == 0,
                            note: note,
                          );
                        },
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: CountTabs<InventoryTab>(
                      active: _tab,
                      tabs: [
                        for (final t in InventoryTab.values)
                          (t, t.label, t.icon, counts[t] ?? 0),
                      ],
                      onTap: (t) => setState(() => _tab = t),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Row(
                        children: [
                          Flexible(
                            child: FilterPill(
                              icon: LucideIcons.layoutGrid,
                              label: _category ?? 'All Categories',
                              on: _category != null,
                              onTap: () async {
                                final v = await showAppPicker<String>(
                                  context,
                                  title: 'Category',
                                  selected: _category ?? '',
                                  options: [
                                    const DropOption('', 'All Categories'),
                                    for (final c in inv.categories)
                                      DropOption(c, c),
                                  ],
                                );
                                if (v != null) {
                                  setState(
                                    () => _category = v.value.isEmpty
                                        ? null
                                        : v.value,
                                  );
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilterPill(
                            icon: LucideIcons.arrowUpDown,
                            label: 'Sort: ${_sort.label}',
                            on: _sort != InventorySort.name,
                            onTap: () async {
                              final v = await showAppPicker<InventorySort>(
                                context,
                                title: 'Sort By',
                                selected: _sort,
                                options: [
                                  for (final s in InventorySort.values)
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
                      '${shown.length} item${shown.length == 1 ? '' : 's'}',
                    ),
                  ),
                  if (shown.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: SectionCard(
                          child: EmptyNote(
                            icon: LucideIcons.packageX,
                            text: q.isNotEmpty || _category != null
                                ? 'No items match your search or filters'
                                : _tab == InventoryTab.archived
                                ? 'No archived items'
                                : 'No items here',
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
                      itemBuilder: (_, i) =>
                          ProductCard(product: shown[i].$1, stock: shown[i].$2),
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

/// New Product from anywhere: the form, then the new item.
Future<void> createProduct(BuildContext context) async {
  final p = await openProductForm(context);
  if (p != null && context.mounted) openItem(context, p.id);
}

/// Archive or restore, with Undo.
void archiveProduct(
  BuildContext context,
  WidgetRef ref,
  Product p, {
  required bool archive,
}) {
  final store = ref.read(inventoryStore.notifier);
  store.setArchived({p.id}, archive);
  showUndoSnack(
    context,
    '${p.name} ${archive ? 'archived' : 'restored'}',
    onUndo: () => store.setArchived({p.id}, !archive),
  );
}

/// Edit Product, View Batches, Archive / Unarchive.
Future<void> productActions(BuildContext context, WidgetRef ref, Product p) =>
    showActionMenu(
      context,
      title: p.name,
      subtitle: p.code,
      actions: [
        MenuAction(
          'Edit Product',
          LucideIcons.pencil,
          () => openProductForm(context, editing: p),
        ),
        MenuAction(
          'View Batches',
          LucideIcons.boxes,
          () => openItem(context, p.id),
        ),
        MenuAction(
          p.archived ? 'Unarchive' : 'Archive',
          p.archived ? LucideIcons.archiveRestore : LucideIcons.archive,
          () => archiveProduct(context, ref, p, archive: !p.archived),
          danger: !p.archived,
        ),
      ],
    );

/// A row of pill tabs, each with an optional icon and a count (the
/// Payments tabs).
class CountTabs<T> extends StatelessWidget {
  const CountTabs({
    super.key,
    required this.active,
    required this.tabs,
    required this.onTap,
  });

  final T active;

  /// Value, label, icon, count.
  final List<(T, String, IconData?, int)> tabs;
  final ValueChanged<T> onTap;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        for (final (t, label, icon, count) in tabs)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: t == active ? Tone.navy : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(99),
                side: BorderSide(
                  color: t == active ? Tone.navy : Tone.hairline,
                ),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => onTap(t),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(
                          icon,
                          size: 13,
                          color: t == active
                              ? Colors.white.withValues(alpha: 0.85)
                              : Tone.muted,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        label,
                        style: AppText.sm.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: t == active ? Colors.white : Tone.body,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: t == active
                              ? Colors.white.withValues(alpha: 0.16)
                              : Tone.wash,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '$count',
                          style: AppText.xs.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: t == active ? Colors.white : Tone.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// A rounded filter button: icon, value, chevron; accent when set.
class FilterPill extends StatelessWidget {
  const FilterPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.on = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final fg = on ? Tone.accent : Tone.body;
    return Material(
      color: on ? Tone.selectedWash : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(99),
        side: BorderSide(
          color: on ? Tone.accent.withValues(alpha: 0.3) : Tone.hairline,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: on ? Tone.accent : Tone.muted),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sm.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(LucideIcons.chevronDown, size: 14, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

class ResultLine extends StatelessWidget {
  const ResultLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
    child: Text(
      text.toUpperCase(),
      style: AppText.xs.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: Tone.muted,
      ),
    ),
  );
}

/// One product, as the web's phone card in the app's card style: name and
/// Sale OFF, code · brand · category, tags, the stock chip and ⋮; then
/// Stock, Selling and GST · MRP.
class ProductCard extends ConsumerWidget {
  const ProductCard({super.key, required this.product, required this.stock});

  final Product product;
  final StockInfo stock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => openItem(context, p.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 4, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                p.name,
                                style: AppText.base.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: Tone.ink,
                                ),
                              ),
                              if (!p.saleEnabled) const SaleOffPill(),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: p.code,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Tone.body,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                TextSpan(
                                  text:
                                      ' · ${p.brand} · '
                                      '${p.categories.join(', ')}',
                                ),
                              ],
                            ),
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                          if (p.tags.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            TagPills(p.tags),
                          ],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: StockChip(stock.status),
                    ),
                    IconButton(
                      tooltip: 'Options for ${p.name}',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => productActions(context, ref, p),
                      icon: const Icon(
                        LucideIcons.ellipsisVertical,
                        size: 18,
                        color: Tone.body,
                      ),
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
                      label: 'Stock',
                      value: qtyText(stock.qty, p.dispenseUom),
                      color: stock.qty <= 0 ? Tone.negative : null,
                    ),
                    const CardStatDivider(),
                    CardStat(label: 'Selling', value: formatInr(p.selling)),
                    const CardStatDivider(),
                    CardStat(
                      label: 'GST · MRP',
                      value: '${p.gst.round()}% · ${formatInr(p.mrp)}',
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
