import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import 'checkout_sheets.dart';
import 'checkout_store.dart';
import 'checkout_widgets.dart';

/// One billing entity (`LedgerCard.tsx`): coloured header with subtotal,
/// item cards on slate-50, Add Item, and a Net / GST / Total footer.
class LedgerCard extends ConsumerWidget {
  const LedgerCard({super.key, required this.ledger});

  final Ledger ledger;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final items = s.itemsOf(ledger.id);
    final subtotal = s.subtotalOf(ledger);
    final net = s.netOf(ledger);
    final isGst = ledger.isGst;

    return CheckoutCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          GlossyHeader(
            // bg-[#0d945a] / bg-[#0074c7].
            colors: [isGst ? AppColors.ledgerGst : AppColors.ledgerExempt],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ledger.title,
                  style: AppText.lg.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  ledger.subtitle,
                  style: AppText.sm.copyWith(
                    fontSize: 13,
                    color: AppColors.white.withValues(alpha: 0.8),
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
                        color: AppColors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Text(
                        isGst ? 'GST' : 'EXEMPT',
                        style: AppText.xs.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: AppColors.white,
                        ),
                      ),
                    ),
                    if (!s.isClinic) ...[
                      const SizedBox(width: 10),
                      Material(
                        color: AppColors.white.withValues(
                          alpha: items.isEmpty ? 0.05 : 0.1,
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          onTap: items.isEmpty
                              ? null
                              : () => openEstimateSheet(context, ledger),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              LucideIcons.printer,
                              size: 20,
                              color: AppColors.white.withValues(
                                alpha: items.isEmpty ? 0.3 : 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'SUBTOTAL',
                          style: AppText.xs.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: AppColors.white.withValues(alpha: 0.8),
                          ),
                        ),
                        Text(
                          formatAmount(subtotal),
                          style: AppText.xxl.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.white,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Body
          Container(
            color: AppColors.slate50,
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in items) ...[
                  LedgerItemCard(item: item, isGstLedger: isGst),
                  const SizedBox(height: 14),
                ],
                if (!s.blankHidden.contains(ledger.id)) ...[
                  _BlankLine(ledger: ledger),
                  const SizedBox(height: 14),
                ] else if (items.isEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.slate300),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          isGst ? LucideIcons.pill : LucideIcons.stethoscope,
                          size: 28,
                          color: AppColors.slate300,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No items yet. Add an item here.',
                          textAlign: TextAlign.center,
                          style: AppText.sm.copyWith(color: AppColors.slate500),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                DecoratedBox(
                  decoration: raisedDecoration(radius: 12),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        ref
                            .read(checkoutStore.notifier)
                            .setBlankLine(ledger.id, open: true);
                        openCatalogSheet(context, ref, ledger.id);
                      },
                      child: SizedBox(
                        height: 50,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              LucideIcons.plus,
                              size: 16,
                              color: AppColors.slate700,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Add Item',
                              style: AppText.sm.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.slate700,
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
          ),
          // Footer
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.slate200)),
            ),
            padding: const EdgeInsets.all(16),
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 18,
              runSpacing: 6,
              children: [
                _FooterAmount('Net', net),
                if (isGst) _FooterAmount('GST', subtotal - net),
                Text(
                  'Total: ${formatAmount(subtotal)}',
                  style: AppText.base.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate900,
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

/// The empty line kept open under a ledger's items (the web's blank
/// `LedgerItemRow`): tap to pick a product or service; the bin closes it.
class _BlankLine extends ConsumerWidget {
  const _BlankLine({required this.ledger});

  final Ledger ledger;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clinic = ref.watch(checkoutStore.select((s) => s.isClinic));
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: AppColors.slate50,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => openCatalogSheet(context, ref, ledger.id),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.search,
                        size: 16,
                        color: AppColors.slate400,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          clinic
                              ? 'Search product...'
                              : 'Search product or service...',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.sm.copyWith(color: AppColors.slate400),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Remove line',
            onPressed: () => ref
                .read(checkoutStore.notifier)
                .setBlankLine(ledger.id, open: false),
            icon: const Icon(
              LucideIcons.trash2,
              size: 18,
              color: AppColors.slate400,
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterAmount extends StatelessWidget {
  const _FooterAmount(this.label, this.value);

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: '$label: ',
        style: AppText.sm.copyWith(color: AppColors.slate500),
        children: [
          TextSpan(
            text: formatAmount(value),
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.slate700,
            ),
          ),
        ],
      ),
    );
  }
}

/// One line (`LedgerItemRow.tsx`): name, staff, stock, QTY / MRP / RATE,
/// discount / GST % / HSN, then GROSS / NET / GST and the line total.
class LedgerItemCard extends ConsumerWidget {
  const LedgerItemCard({
    super.key,
    required this.item,
    required this.isGstLedger,
  });

  final CartItem item;
  final bool isGstLedger;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final i = item;
    final service = i.type == ItemType.service;
    final staff = s.staff.where((x) => x.id == i.staffId).firstOrNull;
    final otherLedger = s.ledgers.where((l) => l.id != i.ledgerId).firstOrNull;
    void update(CartItem Function(CartItem) f) => store.updateItem(i.id, f);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (otherLedger != null)
                PopupMenuButton<int>(
                  tooltip: 'Move item to another entity',
                  padding: EdgeInsets.zero,
                  onSelected: (id) => update((x) => x.copyWith(ledgerId: id)),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: otherLedger.id,
                      child: Text('Move to ${otherLedger.title}'),
                    ),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Icon(
                      LucideIcons.arrowRightLeft,
                      size: 16,
                      color: AppColors.slate400,
                    ),
                  ),
                ),
              Expanded(
                child: Container(
                  height: 40,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Text(
                    i.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.slate700,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                onPressed: () => store.removeItem(i.id),
                icon: const Icon(
                  LucideIcons.trash2,
                  size: 16,
                  color: AppColors.slate400,
                ),
              ),
            ],
          ),
          if (i.labRequestId != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0E7FF),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.flaskConical,
                      size: 12,
                      color: Color(0xFF432DD7),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Lab request',
                      style: AppText.xs.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF432DD7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (service && !s.isClinic) ...[
            const SizedBox(height: 10),
            BoxButton(
              text: staff?.name ?? 'Assign to Staff...',
              icon: LucideIcons.user,
              white: true,
              onTap: () async {
                final v = await showAppPicker<int>(
                  context,
                  title: 'Assign to Staff',
                  selected: staff?.id,
                  options: [
                    for (final m in s.staff)
                      DropOption(m.id, m.name, icon: LucideIcons.user),
                  ],
                );
                if (v != null) {
                  update((x) => x.copyWith(staffId: () => v.value));
                }
              },
            ),
          ],
          if (!service && i.stock != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFD0FAE5),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.box,
                      size: 12,
                      color: AppColors.emerald700,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${i.stockInUnit} ${i.unitLabel} in stock',
                      style: AppText.xs.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.emerald700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(
                width: 80,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FieldLabel('Qty'),
                    NumberBox(
                      fieldId: '${i.id}-qty',
                      value: i.qty,
                      decimals: false,
                      onChanged: (v) => update((x) => x.copyWith(qty: v)),
                    ),
                  ],
                ),
              ),
              if (i.hasPacks) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FieldLabel('Unit'),
                      BoxButton(
                        text: i.unitLabel,
                        height: 38,
                        onTap: () async {
                          final v = await showAppPicker<bool>(
                            context,
                            title: 'Unit',
                            selected: i.byPack,
                            options: [
                              DropOption(false, i.unit, icon: LucideIcons.pill),
                              DropOption(
                                true,
                                i.packUnit,
                                icon: LucideIcons.package,
                              ),
                            ],
                          );
                          if (v != null) store.setItemUnit(i.id, v.value);
                        },
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FieldLabel('MRP'),
                    NumberBox(
                      fieldId: '${i.id}-mrp',
                      value: i.mrp,
                      onChanged: (_) {},
                      readOnlyText: NumberBox.fmt(i.mrp),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FieldLabel(
                      'Rate',
                      color: i.aboveMrp
                          ? AppColors.amber600
                          : AppColors.slate500,
                    ),
                    NumberBox(
                      fieldId: '${i.id}-rate-${i.byPack}',
                      value: i.rate,
                      warn: i.aboveMrp,
                      onChanged: (v) => update((x) => x.copyWith(rate: v)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (i.hasPacks)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '1 ${i.packUnit} = ${i.unitsPerPack} ${i.unit}',
                style: AppText.xs.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.blue600,
                ),
              ),
            ),
          if (i.aboveMrp)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Rate is above MRP',
                style: AppText.xs.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.amber600,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FieldLabel(
                      i.discountType == DiscountType.fixed
                          ? 'Discount (₹)'
                          : 'Discount (%)',
                    ),
                    NumberBox(
                      fieldId: '${i.id}-disc',
                      value: i.discount,
                      toggleLabel: i.discountType == DiscountType.fixed
                          ? '₹'
                          : '%',
                      onToggle: () => update(
                        (x) => x.copyWith(
                          discount: 0,
                          discountType: x.discountType == DiscountType.fixed
                              ? DiscountType.percentage
                              : DiscountType.fixed,
                        ),
                      ),
                      onChanged: (v) => update((x) => x.copyWith(discount: v)),
                    ),
                  ],
                ),
              ),
              if (isGstLedger) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FieldLabel('GST %'),
                      NumberBox(
                        fieldId: '${i.id}-gst',
                        value: i.gst,
                        onChanged: (_) {},
                        readOnlyText: NumberBox.fmt(i.gst),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FieldLabel(service ? 'SAC' : 'HSN'),
                    NumberBox(
                      fieldId: '${i.id}-hsn',
                      value: 0,
                      onChanged: (_) {},
                      readOnlyText: i.hsn,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.slate100),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _Figure('Gross', formatAmount(i.gross)),
                    _Figure('Net', formatAmount(i.net(isGstLedger))),
                    if (isGstLedger)
                      _Figure(
                        'GST',
                        '${formatAmount(i.gstAmount(true))} '
                            '(${NumberBox.fmt(i.gst)}%)',
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatAmount(i.total),
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.slate900,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final base = AppText.xs.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
      color: AppColors.slate400,
    );
    return Text.rich(
      TextSpan(
        text: '${label.toUpperCase()} ',
        style: base,
        children: [
          TextSpan(
            text: value,
            style: const TextStyle(color: AppColors.slate600),
          ),
        ],
      ),
    );
  }
}
