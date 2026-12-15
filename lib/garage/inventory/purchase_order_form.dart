import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';
import 'inventory_data.dart' show gstText;
import 'procurement_data.dart';
import 'procurement_fields.dart';
import 'purchase_order_detail_screen.dart' show showPoShare;
import 'supplier_form.dart';

/// New Purchase Order, or Edit for a draft [editing] (the dashboard's
/// `PurchaseOrderDrawer`): Supplier (+ Add) and PO Date; a card per line —
/// product, Qty, Rate per pack, Disc %, GST % with Disc ₹, Net, GST ₹ and
/// Amount worked out; notes for the supplier; then Net / GST / Total and
/// Save Draft · Share with Supplier · Save PO. Resolves to the saved PO.
Future<PurchaseOrder?> openPurchaseOrderForm(
  BuildContext context, {
  PurchaseOrder? editing,
  int? supplierId,
}) => Navigator.of(context).push<PurchaseOrder>(
  MaterialPageRoute(
    builder: (_) =>
        PurchaseOrderFormScreen(editing: editing, supplierId: supplierId),
  ),
);

class _Line {
  _Line({
    required this.key,
    this.itemId = 0,
    this.productId,
    this.qty = '',
    this.rate = '',
    this.discPct = '',
    this.gst = 0,
  });

  final int key;

  /// The saved line's id; 0 for a new one.
  final int itemId;
  String? productId;
  String qty;
  String rate;
  String discPct;
  double gst;
}

class PurchaseOrderFormScreen extends ConsumerStatefulWidget {
  const PurchaseOrderFormScreen({super.key, this.editing, this.supplierId});

  final PurchaseOrder? editing;
  final int? supplierId;

  @override
  ConsumerState<PurchaseOrderFormScreen> createState() => _PoFormState();
}

class _PoFormState extends ConsumerState<PurchaseOrderFormScreen> {
  int? _supplier;
  late String _date;
  String _remarks = '';
  final _lines = <_Line>[];
  var _keys = 0;
  bool _submitted = false;

  /// Bumped when a product is picked, so its Rate field shows the new rate.
  var _gen = 0;

  @override
  void initState() {
    super.initState();
    final today = ref.read(procurementProvider).inv.today;
    final po = widget.editing;
    if (po == null) {
      _supplier = widget.supplierId;
      _date = today;
      return;
    }
    _supplier = po.supplierId;
    _date = po.date;
    _remarks = po.remarks ?? '';
    for (final i in po.items) {
      _lines.add(
        _Line(
          key: _keys++,
          itemId: i.id,
          productId: i.productId,
          qty: numText(i.qty),
          rate: numText(i.rate),
          discPct: i.discPct == 0 ? '' : numText(i.discPct),
          gst: i.gst,
        ),
      );
    }
  }

  ({double qty, double rate, double discPct, double gst}) _nums(_Line l) => (
    qty: numOf(l.qty),
    rate: numOf(l.rate),
    discPct: numOf(l.discPct),
    gst: l.gst,
  );

  Map<String, String> _lineErrors(_Line l) => {
    if (l.productId == null) 'product': 'Product is required',
    if (!(numOf(l.qty) > 0)) 'qty': 'Qty must be > 0',
    if (!(numOf(l.rate) > 0)) 'rate': 'Rate must be > 0',
  };

  Map<String, String> _errors(String today) => {
    if (_supplier == null) 'supplier': 'Supplier is required',
    if (_date.isEmpty)
      'date': 'PO Date is required'
    else if (_date.compareTo(today) > 0)
      'date': 'PO Date cannot be in the future',
    if (_lines.isEmpty) 'lines': 'At least one line item is required',
  };

  void _pick(_Line l, String productId) {
    final p = ref.read(procurementProvider).inv.product(productId);
    if (p == null) return;
    if (_lines.any((o) => o.key != l.key && o.productId == productId)) {
      toast(context, '${p.name} is already on this PO');
    }
    setState(() {
      l.productId = productId;
      l.rate = numText(p.purchase);
      l.gst = p.gst;
      if (l.qty.isEmpty) l.qty = '1';
      _gen++;
    });
  }

  void _save(String mode, {bool share = false}) {
    setState(() => _submitted = true);
    final today = ref.read(procurementProvider).inv.today;
    final errors = _errors(today);
    final lineOk = _lines.every((l) => _lineErrors(l).isEmpty);
    if (errors.isNotEmpty || !lineOk) {
      toast(
        context,
        errors.values.firstOrNull ?? 'Complete the highlighted line items',
      );
      return;
    }
    final old = widget.editing;
    final po = ref
        .read(procurementStore.notifier)
        .savePurchaseOrder(
          supplierId: _supplier!,
          date: _date,
          status: mode,
          remarks: _remarks,
          editId: old?.id,
          items: [
            for (final l in _lines)
              () {
                final n = _nums(l);
                return PoItem(
                  id: l.itemId,
                  productId: l.productId!,
                  qty: n.qty,
                  rate: n.rate,
                  discPct: n.discPct,
                  gst: n.gst,
                );
              }(),
          ],
        );
    toast(
      context,
      mode == 'DRAFT'
          ? '${po.no} saved as draft'
          : old?.status == 'DRAFT'
          ? '${po.no} sent to supplier'
          : '${po.no} created',
    );
    final nav = Navigator.of(context);
    nav.pop(po);
    if (share) showPoShare(nav.context, ref, po);
  }

  @override
  Widget build(BuildContext context) {
    final proc = ref.watch(procurementProvider);
    final gstRates = ref.watch(gstRatesProvider);
    final today = proc.inv.today;
    final errors = _errors(today);
    String? err(String k) => _submitted ? errors[k] : null;
    final totals = poMath(
      PurchaseOrder(
        id: 0,
        no: '',
        supplierId: 0,
        date: '',
        status: '',
        createdAt: '',
        items: [
          for (final l in _lines)
            () {
              final n = _nums(l);
              return PoItem(
                id: 0,
                productId: l.productId ?? '',
                qty: n.qty,
                rate: n.rate,
                discPct: n.discPct,
                gst: n.gst,
              );
            }(),
        ],
      ),
    );
    const gap = SizedBox(height: 14);
    final editing = widget.editing;

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: editing == null
                ? 'New Purchase Order'
                : 'Edit ${editing.no}',
            subtitle: 'Procurement request — sent to supplier',
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                pinnedBarInset(context, 150),
              ),
              children: [
                FormCard(
                  title: 'Order Details',
                  icon: LucideIcons.shoppingCart,
                  children: [
                    AppDropdown<int>(
                      label: 'Supplier',
                      required: true,
                      icon: LucideIcons.building2,
                      hint: 'Select supplier',
                      sheetTitle: 'Supplier',
                      searchable: true,
                      value: _supplier,
                      options: [
                        for (final s in proc.suppliers)
                          DropOption(s.id, s.name, subtitle: s.city),
                      ],
                      onChanged: (v) => setState(() => _supplier = v),
                    ),
                    FieldError(err('supplier')),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () async {
                          final s = await openSupplierForm(context);
                          if (s != null) setState(() => _supplier = s.id);
                        },
                        icon: const Icon(LucideIcons.plus, size: 15),
                        label: const Text('Add Supplier'),
                        style: TextButton.styleFrom(
                          foregroundColor: Tone.accent,
                          textStyle: AppText.sm.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    DateField(
                      label: 'PO Date',
                      required: true,
                      value: _date,
                      last: DateTime.parse(today),
                      error: err('date'),
                      onPicked: (d) => setState(() => _date = d),
                    ),
                  ],
                ),
                FormCard(
                  title: 'Line Items',
                  icon: LucideIcons.listChecks,
                  trailing: Text(
                    '${_lines.length} line${_lines.length == 1 ? '' : 's'}',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                  children: [
                    if (_lines.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 26),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: err('lines') != null
                                ? Tone.negative
                                : Tone.hairline,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'No line items yet · tap below to add',
                          style: AppText.sm.copyWith(
                            color: err('lines') != null
                                ? Tone.negative
                                : Tone.faint,
                          ),
                        ),
                      ),
                    for (final l in _lines) ...[
                      _lineCard(l, gstRates),
                      const SizedBox(height: 12),
                    ],
                    const SizedBox(height: 4),
                    OutlinedButton.icon(
                      onPressed: () =>
                          setState(() => _lines.add(_Line(key: _keys++))),
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: const Text('Add Line Item'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        foregroundColor: Tone.ink,
                        side: const BorderSide(color: Tone.hairline),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
                FormCard(
                  title: 'Notes',
                  icon: LucideIcons.stickyNote,
                  children: [
                    AppInput(
                      label: 'Notes for Supplier (Optional)',
                      hint: 'Delivery instructions, brand preferences…',
                      maxLines: 3,
                      initialValue: _remarks,
                      onChanged: (v) => _remarks = v,
                    ),
                  ],
                ),
                gap,
              ],
            ),
          ),
        ],
      ),
      bar: PinnedActionBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: SumCell('Net', amt(totals.net))),
                Expanded(child: SumCell('GST', amt(totals.gst))),
                Expanded(
                  child: SumCell('Total', amt(totals.total), strong: true),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Save Draft',
                    expand: true,
                    onPressed: () => _save('DRAFT'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton.negative(
                    label: 'Share',
                    icon: LucideIcons.share2,
                    expand: true,
                    onPressed: () => _save('SENT', share: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton.positive(
                    label: 'Save PO',
                    icon: LucideIcons.check,
                    expand: true,
                    onPressed: () => _save('SENT'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _lineCard(_Line l, List<double> gstRates) {
    final proc = ref.read(procurementProvider);
    final p = l.productId == null ? null : proc.inv.product(l.productId!);
    final e = _submitted ? _lineErrors(l) : const <String, String>{};
    final n = _nums(l);
    final x = poItemMath(
      qty: n.qty,
      rate: n.rate,
      discPct: n.discPct,
      gst: n.gst,
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Tone.hairline),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppDropdown<String>(
                  label: 'Product',
                  required: true,
                  icon: LucideIcons.package,
                  hint: 'Search product',
                  sheetTitle: 'Product',
                  searchable: true,
                  value: l.productId,
                  options: [
                    for (final q in proc.purchasableProducts)
                      DropOption(
                        q.id,
                        '${q.code} · ${q.name}',
                        subtitle: q.brand,
                      ),
                  ],
                  onChanged: (v) => _pick(l, v),
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: IconButton(
                  tooltip: 'Remove line',
                  onPressed: () => setState(() => _lines.remove(l)),
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 18,
                    color: Tone.muted,
                  ),
                ),
              ),
            ],
          ),
          FieldError(e['product']),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppInput(
                  key: ValueKey('qty-${l.key}-$_gen'),
                  label: 'Qty${p == null ? '' : ' (${p.packUom})'}',
                  required: true,
                  numeric: true,
                  initialValue: l.qty,
                  error: e['qty'],
                  onChanged: (v) => setState(() => l.qty = v),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppInput(
                  key: ValueKey('rate-${l.key}-$_gen'),
                  label: p == null ? 'Rate' : 'Rate per ${p.packUom}',
                  required: true,
                  numeric: true,
                  prefixText: '₹ ',
                  initialValue: l.rate,
                  error: e['rate'],
                  onChanged: (v) => setState(() => l.rate = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppInput(
                  key: ValueKey('disc-${l.key}'),
                  label: 'Disc %',
                  numeric: true,
                  hint: '0',
                  initialValue: l.discPct,
                  onChanged: (v) => setState(() => l.discPct = v),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppDropdown<double>(
                  label: 'GST %',
                  sheetTitle: 'GST %',
                  value: l.gst,
                  options: [
                    for (final g in gstRates) DropOption(g, gstText(g)),
                  ],
                  onChanged: (v) => setState(() => l.gst = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FB),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: CalcCell(label: 'Disc ₹', value: amt(x.disc)),
                ),
                Expanded(
                  child: CalcCell(label: 'Net', value: amt(x.net)),
                ),
                Expanded(
                  child: CalcCell(label: 'GST ₹', value: amt(x.gstAmt)),
                ),
                Expanded(
                  child: CalcCell(
                    label: 'Amount',
                    value: amt(x.amount),
                    strong: true,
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
