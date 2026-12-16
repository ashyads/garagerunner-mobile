import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';
import 'inventory_data.dart';
import 'procurement_data.dart';
import 'grn_scan.dart' show ScannedGrn;
import 'procurement_fields.dart';
import 'product_form.dart' show openProductForm;
import 'supplier_form.dart';

/// New GRN, or Complete a draft [editing] (the dashboard's `GrnDrawer`):
/// GRN Source (Direct or an open PO, which fills the lines with what is
/// still to come), Supplier (+ Add), GRN Date, Purchase Invoice No. and
/// Purchase Date; a card per batch received — Product, Purchase UoM, Paid
/// and Free Qty, Batch, Mfg and Expiry, Purchase Rate (Excl / Incl GST),
/// MRP and Selling per pack, Discount (₹ / %), GST and Amount; remarks and
/// an Overall Discount; then the totals with Cancel · Draft · Save GRN.
/// A draft leaves stock alone; Save GRN adds the batches. With [scanned]
/// it is Review Scanned GRN: the invoice read by Scan GRN, to check before
/// creating. Resolves to the saved GRN.
Future<Grn?> openGrnForm(
  BuildContext context, {
  Grn? editing,
  int? poId,
  String? productId,
  ScannedGrn? scanned,
}) => Navigator.of(context).push<Grn>(
  MaterialPageRoute(
    builder: (_) => GrnFormScreen(
      editing: editing,
      poId: poId,
      productId: productId,
      scanned: scanned,
    ),
  ),
);

/// Units a product can be bought in, with dispense units in one of them.
List<({String uom, double factor})> uomOptions(Product? p) {
  if (p == null) return const [];
  final out = [(uom: p.packUom, factor: p.unitsPerPack)];
  if (p.unitsPerPack > 1 && p.dispenseUom != p.packUom) {
    out.add((uom: p.dispenseUom, factor: 1));
  }
  for (final u in p.purchaseUoms) {
    if (u.uom.isEmpty || out.any((o) => o.uom == u.uom)) continue;
    out.add((
      uom: u.uom,
      factor: u.contains * (u.to == p.packUom ? p.unitsPerPack : 1),
    ));
  }
  return out;
}

double _r2(num x) => (x * 100).roundToDouble() / 100;

class _Line {
  _Line(this.key);

  final int key;
  String? productId;
  int? poItemId;

  /// Packs still open on the PO line.
  double? poRemaining;
  String uom = '';
  String paid = '';
  String free = '';
  String batchNo = '';
  String mfg = '';
  String expiry = '';

  /// Per purchase UoM, as typed.
  String rate = '';
  bool inclusive = false;

  /// Per pack.
  String mrp = '';
  String sale = '';
  String disc = '';
  bool discPct = false;
  double gst = 0;

  /// The invoice line as read by Scan GRN.
  String? scanText;
}

class _Calc {
  const _Calc({
    required this.p,
    required this.factor,
    required this.paidUnits,
    required this.freeUnits,
    required this.cost,
    required this.gross,
    required this.disc,
    required this.amount,
  });

  final Product? p;
  final double factor;
  final double paidUnits;
  final double freeUnits;
  final double cost;
  final double gross;
  final double disc;
  final double amount;
}

class GrnFormScreen extends ConsumerStatefulWidget {
  const GrnFormScreen({
    super.key,
    this.editing,
    this.poId,
    this.productId,
    this.scanned,
  });

  final Grn? editing;
  final int? poId;
  final String? productId;
  final ScannedGrn? scanned;

  @override
  ConsumerState<GrnFormScreen> createState() => _GrnFormState();
}

class _GrnFormState extends ConsumerState<GrnFormScreen> {
  /// Null is Direct.
  int? _source;
  int? _supplier;
  late String _date;
  String _invoiceNo = '';
  late String _purchaseDate;
  String _remarks = '';
  String _overall = '';
  final _lines = <_Line>[];
  var _keys = 0;
  bool _submitted = false;

  /// Bumped when lines are refilled, so their fields show the new values.
  var _gen = 0;

  ProcurementState get _proc => ref.read(procurementProvider);

  @override
  void initState() {
    super.initState();
    final proc = _proc;
    final today = proc.inv.today;
    final g = widget.editing;
    if (g != null) {
      _source = g.poId;
      _supplier = g.supplierId ?? proc.supplierIdOf(g);
      _date = g.date;
      _invoiceNo = g.invoiceNo;
      _purchaseDate = g.purchaseDate ?? g.date;
      _remarks = g.remarks ?? '';
      final overall = _r2(
        g.batches.fold(0.0, (s, b) => s + (b.overallDiscount ?? 0)),
      );
      _overall = overall == 0 ? '' : numText(overall);
      final po = proc.po(g.poId);
      for (final b in g.batches) {
        final p = proc.inv.product(b.itemId);
        final factor = b.purchaseFactor ?? p?.unitsPerPack ?? 1;
        final gst = b.gst ?? p?.gst ?? 0;
        final free = b.free ?? 0;
        final rateExcl = b.cost * factor;
        final upp = p?.unitsPerPack ?? 1;
        final poItem = po?.items.where((i) => i.id == b.poItemId).firstOrNull;
        _lines.add(
          _Line(_keys++)
            ..productId = b.itemId
            ..poItemId = b.poItemId
            ..poRemaining = po != null && poItem != null
                ? proc.remainingPacks(po, poItem)
                : null
            ..uom = b.purchaseUom ?? p?.packUom ?? ''
            ..paid = numText(_r2((b.received - free) / factor))
            ..free = free > 0 ? numText(_r2(free / factor)) : ''
            ..batchNo = b.batchNo
            ..mfg = b.mfg ?? ''
            ..expiry = b.expiry ?? ''
            ..rate = numText(
              _r2(
                b.rateMode == 'INCLUSIVE'
                    ? rateExcl * (1 + gst / 100)
                    : rateExcl,
              ),
            )
            ..inclusive = b.rateMode == 'INCLUSIVE'
            ..mrp = numText(_r2((b.mrp ?? p?.mrp ?? 0) * upp))
            ..sale = numText(_r2((b.sale ?? p?.selling ?? 0) * upp))
            ..disc = (b.discount ?? 0) > 0 ? numText(b.discount!) : ''
            ..gst = gst,
        );
      }
      return;
    }
    _date = today;
    _purchaseDate = today;
    final po = proc.po(widget.poId);
    final scan = widget.scanned;
    if (scan != null) {
      _supplier = proc.supplier(scan.supplierId)?.id;
      _invoiceNo = scan.invoiceNo;
      _purchaseDate = scan.invoiceDate.isEmpty ? today : scan.invoiceDate;
      _overall = scan.overallDiscount > 0 ? numText(scan.overallDiscount) : '';
      for (final sl in scan.lines) {
        final l = sl.productId == null
            ? _Line(_keys++)
            : _productLine(sl.productId!, _Line(_keys++));
        final p = proc.inv.product(sl.productId ?? '');
        _lines.add(
          l
            ..scanText = sl.description
            ..uom = p?.packUom ?? ''
            ..paid = numText(sl.paid)
            ..free = sl.free > 0 ? numText(sl.free) : ''
            ..batchNo = sl.batchNo
            ..mfg = sl.mfg ?? ''
            ..expiry = sl.expiry ?? ''
            ..rate = numText(sl.rate)
            ..mrp = numText(sl.mrp)
            ..sale = l.sale.isEmpty ? numText(sl.mrp) : l.sale
            ..disc = sl.discPct != null ? numText(sl.discPct!) : ''
            ..discPct = sl.discPct != null
            ..gst = sl.gst,
        );
      }
    } else if (po != null) {
      _source = po.id;
      _supplier = po.supplierId;
      _lines.addAll(_linesFromPo(po));
    } else if (widget.productId != null) {
      _lines.add(_productLine(widget.productId!, _Line(_keys++)));
    }
  }

  List<_Line> _linesFromPo(PurchaseOrder po) {
    final proc = _proc;
    return [
      for (final i in po.items)
        if (proc.remainingPacks(po, i) > 0)
          () {
            final p = proc.inv.product(i.productId);
            final left = proc.remainingPacks(po, i);
            final upp = p?.unitsPerPack ?? 1;
            return _Line(_keys++)
              ..productId = i.productId
              ..poItemId = i.id
              ..poRemaining = left
              ..uom = p?.packUom ?? ''
              ..paid = numText(left)
              ..rate = numText(i.rate)
              ..mrp = numText(_r2((p?.mrp ?? 0) * upp))
              ..sale = numText(_r2((p?.selling ?? 0) * upp))
              ..disc = i.discPct > 0 ? numText(i.discPct) : ''
              ..discPct = i.discPct > 0
              ..gst = i.gst;
          }(),
    ];
  }

  _Line _productLine(String productId, _Line l) {
    final p = _proc.inv.product(productId);
    if (p == null) return l;
    return l
      ..productId = productId
      ..poItemId = null
      ..poRemaining = null
      ..uom = p.packUom
      ..rate = numText(p.purchase)
      ..mrp = numText(_r2(p.mrp * p.unitsPerPack))
      ..sale = numText(_r2(p.selling * p.unitsPerPack))
      ..gst = p.gst
      ..paid = l.paid.isEmpty ? '1' : l.paid;
  }

  void _pickSource(int? v) {
    setState(() {
      _source = v;
      _gen++;
      if (v == null) {
        _lines.removeWhere((l) => l.poItemId != null);
        return;
      }
      final po = _proc.po(v);
      if (po == null) return;
      _supplier = po.supplierId;
      _lines
        ..clear()
        ..addAll(_linesFromPo(po));
    });
  }

  _Calc _calc(_Line l) {
    final p = l.productId == null ? null : _proc.inv.product(l.productId!);
    final factor =
        uomOptions(p).where((o) => o.uom == l.uom).firstOrNull?.factor ??
        p?.unitsPerPack ??
        1;
    final rateExcl = l.inclusive
        ? numOf(l.rate) / (1 + l.gst / 100)
        : numOf(l.rate);
    final gross = _r2(numOf(l.paid) * rateExcl);
    final disc = _r2(l.discPct ? gross * numOf(l.disc) / 100 : numOf(l.disc));
    final net = math.max(0, gross - disc);
    return _Calc(
      p: p,
      factor: factor,
      paidUnits: _r2(numOf(l.paid) * factor),
      freeUnits: _r2(numOf(l.free) * factor),
      cost: factor > 0 ? rateExcl / factor : 0,
      gross: gross,
      disc: disc,
      amount: _r2(net * (1 + l.gst / 100)),
    );
  }

  ({
    double gross,
    double lineDiscount,
    double overallDiscount,
    double taxable,
    double gst,
    double rounding,
    double total,
  })
  _totals(List<_Calc> calcs) {
    final shares = allocateOverall([
      for (final c in calcs) (gross: c.gross, disc: c.disc),
    ], numOf(_overall));
    final gross = _r2(calcs.fold(0.0, (s, c) => s + c.gross));
    final lineDiscount = _r2(calcs.fold(0.0, (s, c) => s + c.disc));
    final taxableLines = [
      for (final (i, c) in calcs.indexed)
        math.max(0.0, c.gross - c.disc - (shares.elementAtOrNull(i) ?? 0)),
    ];
    final taxable = _r2(taxableLines.fold(0.0, (s, v) => s + v));
    var gst = 0.0;
    for (final (i, v) in taxableLines.indexed) {
      gst += v * _lines[i].gst / 100;
    }
    gst = _r2(gst);
    final exact = _r2(taxable + gst);
    final total = exact.roundToDouble();
    return (
      gross: gross,
      lineDiscount: lineDiscount,
      overallDiscount: _r2(numOf(_overall)),
      taxable: taxable,
      gst: gst,
      rounding: _r2(total - exact),
      total: total,
    );
  }

  Map<String, String> _head(double grossAfterLineDisc) {
    final today = _proc.inv.today;
    final overall = numOf(_overall);
    return {
      if (_supplier == null) 'supplier': 'Supplier is required',
      if (_invoiceNo.trim().isEmpty)
        'invoiceNo': 'Purchase invoice number is required',
      if (_date.isEmpty)
        'date': 'GRN date is required'
      else if (_date.compareTo(today) > 0)
        'date': 'GRN date cannot be in the future',
      if (_purchaseDate.isEmpty)
        'purchaseDate': 'Purchase date is required'
      else if (_purchaseDate.compareTo(_date) > 0)
        'purchaseDate': 'Purchase date cannot be after the GRN date',
      if (_lines.isEmpty) 'lines': 'Add at least one product',
      if (overall < 0)
        'overall': 'Cannot be negative'
      else if (overall > grossAfterLineDisc)
        'overall': 'More than the value after line discounts',
    };
  }

  Map<String, String> _lineErr(_Line l, _Calc c) {
    final proc = _proc;
    final no = l.batchNo.trim().toLowerCase();
    final dup =
        no.isNotEmpty &&
        (_lines.any(
              (o) =>
                  o.key != l.key &&
                  o.productId == l.productId &&
                  o.batchNo.trim().toLowerCase() == no,
            ) ||
            proc.inv.batches.any(
              (b) =>
                  b.productId == l.productId &&
                  b.batchNo.toLowerCase() == no &&
                  b.grnId != widget.editing?.id,
            ));
    final packs = c.p == null
        ? 0
        : _r2(numOf(l.paid) * c.factor / c.p!.unitsPerPack);
    final paid = numOf(l.paid);
    return {
      if (l.productId == null) 'product': 'Select a product',
      if (paid < 0)
        'paid': 'Cannot be negative'
      else if (paid + numOf(l.free) <= 0)
        'paid': 'Enter a quantity'
      else if (l.poRemaining != null && packs > l.poRemaining! + 0.001)
        'paid':
            'Only ${numText(l.poRemaining!)} ${c.p?.packUom ?? ''} left on '
            'the PO',
      if (l.batchNo.trim().isEmpty)
        'batchNo': 'Batch number is required'
      else if (dup)
        'batchNo': 'Batch already exists for this product',
      if (l.expiry.isNotEmpty && l.expiry.compareTo(l.mfg) <= 0)
        'expiry': 'Expiry must be after Mfg'
      else if (l.expiry.isNotEmpty && l.expiry.compareTo(_date) <= 0)
        'expiry': 'Already expired',
      if (l.mfg.isNotEmpty && l.mfg.compareTo(_date) > 0)
        'mfg': 'Mfg cannot be after the GRN date',
      if (paid > 0 && !(numOf(l.rate) > 0)) 'rate': 'Rate must be > 0',
      if (!(numOf(l.mrp) > 0)) 'mrp': 'MRP is required',
      if (c.disc < 0)
        'disc': 'Cannot be negative'
      else if (c.disc > c.gross)
        'disc': 'More than the line value',
    };
  }

  GrnInput _input({required bool onlyComplete}) {
    final calcs = [for (final l in _lines) _calc(l)];
    return GrnInput(
      supplierId: _supplier!,
      poId: _source,
      date: _date,
      invoiceNo: _invoiceNo,
      purchaseDate: _purchaseDate,
      remarks: _remarks,
      overallDiscount: numOf(_overall),
      lines: [
        for (final (i, l) in _lines.indexed)
          if (!onlyComplete || l.productId != null)
            GrnLineInput(
              productId: l.productId ?? '',
              poItemId: l.poItemId,
              batchNo: l.batchNo,
              mfg: l.mfg.isEmpty ? null : l.mfg,
              expiry: l.expiry.isEmpty ? null : l.expiry,
              purchaseUom: l.uom,
              purchaseFactor: calcs[i].factor,
              paidUnits: calcs[i].paidUnits,
              freeUnits: calcs[i].freeUnits,
              cost: (calcs[i].cost * 10000).roundToDouble() / 10000,
              mrp: calcs[i].p == null
                  ? 0
                  : _r2(numOf(l.mrp) / calcs[i].p!.unitsPerPack),
              sale: calcs[i].p == null
                  ? 0
                  : _r2(numOf(l.sale) / calcs[i].p!.unitsPerPack),
              discount: calcs[i].disc,
              gst: l.gst,
              rateMode: l.inclusive ? 'INCLUSIVE' : 'EXCLUSIVE',
            ),
      ],
    );
  }

  void _finish(bool draft) {
    final g = ref
        .read(procurementStore.notifier)
        .saveGrn(
          _input(onlyComplete: draft),
          draft: draft,
          editId: widget.editing?.id,
        );
    final n = g.batches.length;
    final batches = '$n batch${n == 1 ? '' : 'es'} added to stock';
    toast(
      context,
      draft
          ? '${g.no} saved as draft — stock not updated yet'
          : widget.scanned != null
          ? 'Scanned GRN created after review · ${g.no} · $batches'
          : '${g.no} saved · $batches',
    );
    Navigator.of(context).pop(g);
  }

  void _saveDraft() {
    if (_supplier == null) {
      setState(() => _submitted = true);
      toast(context, 'Pick a supplier before saving a draft');
      return;
    }
    if (!_lines.any((l) => l.productId != null)) {
      setState(() => _submitted = true);
      toast(context, 'Add at least one product before saving a draft');
      return;
    }
    _finish(true);
  }

  Future<void> _savePost() async {
    setState(() => _submitted = true);
    final calcs = [for (final l in _lines) _calc(l)];
    final t = _totals(calcs);
    final head = _head(t.gross - t.lineDiscount);
    final linesOk = [
      for (final (i, l) in _lines.indexed) _lineErr(l, calcs[i]),
    ].every((e) => e.isEmpty);
    if (head.isNotEmpty || !linesOk) {
      toast(
        context,
        head.values.firstOrNull ?? 'Complete the highlighted fields',
      );
      return;
    }
    final over = [
      for (final (i, l) in _lines.indexed)
        if (numOf(l.sale) > numOf(l.mrp))
          '${calcs[i].p?.name ?? ''}: MRP ${amt(numOf(l.mrp))} · Selling '
              '${amt(numOf(l.sale))} / ${calcs[i].p?.packUom ?? ''}',
    ];
    if (over.isNotEmpty) {
      final ok = await showConfirmSheet(
        context,
        title: 'Selling Rate exceeds MRP',
        message:
            "The Selling Rate is higher than the entered MRP. Parts can't be "
            'sold above their labelled MRP. Labour or fitting charges should '
            'preferably be billed as a separate service.\n\n'
            '${over.join('\n')}',
        yes: 'Continue Anyway',
        no: 'Review Prices',
      );
      if (!ok || !mounted) return;
    }
    _finish(false);
  }

  @override
  Widget build(BuildContext context) {
    final proc = ref.watch(procurementProvider);
    final today = proc.inv.today;
    final calcs = [for (final l in _lines) _calc(l)];
    final t = _totals(calcs);
    final head = _head(t.gross - t.lineDiscount);
    String? err(String k) => _submitted ? head[k] : null;
    final editing = widget.editing;
    final scanned = widget.scanned;
    final sourcePo = proc.po(_source);
    final openPos = [...proc.openPurchaseOrders];
    if (sourcePo != null && !openPos.contains(sourcePo)) {
      openPos.insert(0, sourcePo);
    }
    const gap = SizedBox(height: 14);

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: editing != null
                ? 'Complete ${editing.no}'
                : scanned != null
                ? 'Review Scanned GRN'
                : 'New GRN',
            subtitle: scanned != null
                ? 'Draft · verify all fields before creation'
                : 'Goods received note — adds stock by batch',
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
                  title: 'GRN Details',
                  icon: LucideIcons.packageCheck,
                  children: [
                    AppDropdown<int?>(
                      label: 'GRN Source',
                      icon: LucideIcons.shoppingCart,
                      sheetTitle: 'GRN Source',
                      value: _source,
                      enabled: editing?.poId == null,
                      options: [
                        const DropOption(null, 'Direct GRN (no PO)'),
                        for (final p in openPos)
                          DropOption(
                            p.id,
                            '${p.no} · ${proc.supplier(p.supplierId)?.name ?? ''}',
                          ),
                      ],
                      onChanged: _pickSource,
                    ),
                    gap,
                    AppDropdown<int>(
                      label: 'Supplier',
                      required: true,
                      icon: LucideIcons.building2,
                      hint: 'Select supplier',
                      sheetTitle: 'Supplier',
                      searchable: true,
                      enabled: _source == null,
                      value: _supplier,
                      options: [
                        for (final s in proc.suppliers)
                          DropOption(s.id, s.name, subtitle: s.city),
                      ],
                      onChanged: (v) => setState(() => _supplier = v),
                    ),
                    FieldError(err('supplier')),
                    if (_source == null)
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
                      )
                    else
                      gap,
                    DateField(
                      label: 'GRN Date',
                      required: true,
                      value: _date,
                      last: DateTime.parse(today),
                      error: _submitted || _date.compareTo(today) > 0
                          ? head['date']
                          : null,
                      onPicked: (d) => setState(() => _date = d),
                    ),
                    gap,
                    AppInput(
                      label: 'Purchase Invoice No.',
                      required: true,
                      hint: "Supplier's bill number",
                      initialValue: _invoiceNo,
                      error: err('invoiceNo'),
                      onChanged: (v) => setState(() => _invoiceNo = v),
                    ),
                    gap,
                    DateField(
                      label: 'Purchase Date',
                      required: true,
                      value: _purchaseDate,
                      last: DateTime.tryParse(_date) ?? DateTime.parse(today),
                      error: _submitted || _purchaseDate.compareTo(_date) > 0
                          ? head['purchaseDate']
                          : null,
                      onPicked: (d) => setState(() => _purchaseDate = d),
                    ),
                  ],
                ),
                if (scanned != null)
                  _ScannedNote(
                    scanned,
                    unmatched: _lines.any(
                      (l) => l.scanText != null && l.productId == null,
                    ),
                  )
                else
                  _InfoNote(
                    sourcePo != null
                        ? 'Lines are filled from ${sourcePo.no} with what is '
                              'still to come. Adjust quantities to what actually '
                              "arrived and add the batch details. Drafts don't "
                              'change stock until you save the GRN.'
                        : 'Each line becomes a stock batch. Rates are per '
                              'purchase unit; MRP and selling price are per '
                              "pack. Expiry is optional for parts that don't "
                              "expire. Drafts don't change stock until you save "
                              'the GRN.',
                  ),
                const SizedBox(height: 14),
                FormCard(
                  title: 'Items Received',
                  icon: LucideIcons.boxes,
                  trailing: Text(
                    '${_lines.length} line${_lines.length == 1 ? '' : 's'}',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                  children: [
                    if (_lines.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 26,
                          horizontal: 12,
                        ),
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
                          sourcePo != null
                              ? 'Everything on ${sourcePo.no} has been '
                                    'received.'
                              : 'No items yet · add a line for each batch '
                                    'received',
                          textAlign: TextAlign.center,
                          style: AppText.sm.copyWith(
                            color: err('lines') != null
                                ? Tone.negative
                                : Tone.faint,
                          ),
                        ),
                      ),
                    for (final (i, l) in _lines.indexed) ...[
                      _lineCard(l, calcs[i]),
                      const SizedBox(height: 12),
                    ],
                    const SizedBox(height: 4),
                    OutlinedButton.icon(
                      onPressed: () =>
                          setState(() => _lines.add(_Line(_keys++))),
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: const Text('Add Line'),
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
                  title: 'Remarks & Discount',
                  icon: LucideIcons.stickyNote,
                  children: [
                    AppInput(
                      label: 'Remarks (Optional)',
                      hint: 'Damaged cartons, short supply…',
                      initialValue: _remarks,
                      onChanged: (v) => _remarks = v,
                    ),
                    gap,
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppInput(
                            label: 'Overall Discount',
                            numeric: true,
                            prefixText: '₹ ',
                            hint: '0',
                            initialValue: _overall,
                            error: head['overall'],
                            onChanged: (v) => setState(() => _overall = v),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Bill-level discount, shared across lines by '
                            'value.',
                            style: AppText.xs.copyWith(
                              color: const Color(0xFFB45309),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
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
                Expanded(child: SumCell('Taxable', amt(t.taxable))),
                Expanded(child: SumCell('GST', amt(t.gst))),
                Expanded(
                  child: SumCell('Final Amount', amt(t.total), strong: true),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Cancel',
                    expand: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton.negative(
                    label: 'Draft',
                    expand: true,
                    onPressed: _saveDraft,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 7,
                  child: AppButton.positive(
                    label: scanned != null ? 'Create GRN' : 'Save GRN',
                    icon: LucideIcons.packagePlus,
                    expand: true,
                    onPressed: _savePost,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _lineCard(_Line l, _Calc c) {
    final proc = ref.read(procurementProvider);
    final gstRates = ref.read(gstRatesProvider);
    final all = _lineErr(l, c);
    // Before Save, only a clash with an existing batch and a bad expiry
    // show (as on the web).
    String? show(String k) {
      if (_submitted) return all[k];
      if (k == 'batchNo' && all[k] == 'Batch already exists for this product') {
        return all[k];
      }
      if (k == 'expiry') return all[k];
      // A scanned line the reader couldn't match is highlighted at once.
      if (k == 'product' && l.scanText != null) return all[k];
      return null;
    }

    final p = c.p;
    Widget half(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ],
    );
    const gap = SizedBox(height: 12);
    final above = numOf(l.sale) > numOf(l.mrp) && numOf(l.mrp) > 0;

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
                child: l.poItemId != null && p != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const AppFieldLabel('Product', required: true),
                          Container(
                            height: 46,
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: Tone.wash,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.sm.copyWith(
                                fontWeight: FontWeight.w600,
                                color: Tone.ink,
                              ),
                            ),
                          ),
                        ],
                      )
                    : AppDropdown<String>(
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
                        onChanged: (v) => setState(() {
                          // A scanned line keeps the rate, MRP and GST
                          // printed on the invoice.
                          final (rate, mrp, gst) = (l.rate, l.mrp, l.gst);
                          _productLine(v, l);
                          if (l.scanText != null && rate.isNotEmpty) {
                            l
                              ..rate = rate
                              ..mrp = mrp.isEmpty ? l.mrp : mrp
                              ..gst = gst;
                          }
                          _gen++;
                        }),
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
          if (l.scanText != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 4),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.scanLine,
                    size: 12,
                    color: Color(0xFF4338CA),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Invoice: ${l.scanText}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.xs.copyWith(
                        color: const Color(0xFF4338CA),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (p != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 4),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${p.code} · HSN ${p.hsn}'),
                    if (l.poRemaining != null)
                      TextSpan(
                        text: ' · ${numText(l.poRemaining!)} open on PO',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Tone.accent,
                        ),
                      ),
                  ],
                ),
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () async {
                  final made = await openProductForm(context);
                  if (made != null && mounted) {
                    setState(() {
                      _productLine(made.id, l);
                      _gen++;
                    });
                  }
                },
                style: TextButton.styleFrom(
                  foregroundColor: Tone.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  textStyle: AppText.xs.copyWith(fontWeight: FontWeight.w700),
                ),
                child: const Text('+ Create new product'),
              ),
            ),
          FieldError(show('product')),
          gap,
          half(
            AppDropdown<String>(
              label: 'Purchase UoM',
              sheetTitle: 'Purchase UoM',
              hint: '—',
              enabled: p != null && l.poItemId == null,
              value: l.uom.isEmpty ? null : l.uom,
              options: [
                for (final o in uomOptions(p))
                  DropOption(
                    o.uom,
                    o.uom,
                    subtitle: o.factor > 1
                        ? '${numText(o.factor)} ${p?.dispenseUom ?? ''}'
                        : null,
                  ),
              ],
              onChanged: (v) => setState(() => l.uom = v),
            ),
            AppInput(
              key: ValueKey('paid-${l.key}-$_gen'),
              label: 'Paid Qty',
              required: true,
              numeric: true,
              initialValue: l.paid,
              error: show('paid'),
              onChanged: (v) => setState(() => l.paid = v),
            ),
          ),
          gap,
          half(
            AppInput(
              key: ValueKey('free-${l.key}-$_gen'),
              label: 'Free Qty',
              numeric: true,
              hint: '0',
              initialValue: l.free,
              onChanged: (v) => setState(() => l.free = v),
            ),
            AppInput(
              key: ValueKey('batch-${l.key}-$_gen'),
              label: 'Batch Number',
              required: true,
              hint: 'e.g. BRK-2612-A',
              initialValue: l.batchNo,
              error: show('batchNo'),
              inputFormatters: [_UpperCase()],
              onChanged: (v) => setState(() => l.batchNo = v.toUpperCase()),
            ),
          ),
          gap,
          half(
            DateField(
              label: 'Mfg Date',
              value: l.mfg,
              last: DateTime.tryParse(_date),
              error: show('mfg'),
              onPicked: (d) => setState(() => l.mfg = d),
            ),
            DateField(
              label: 'Expiry Date',
              value: l.expiry,
              error: show('expiry'),
              onPicked: (d) => setState(() => l.expiry = d),
            ),
          ),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AppInput(
                  key: ValueKey('rate-${l.key}-$_gen'),
                  label: 'Purchase Rate',
                  required: true,
                  numeric: true,
                  prefixText: '₹ ',
                  initialValue: l.rate,
                  onChanged: (v) => setState(() => l.rate = v),
                ),
              ),
              const SizedBox(width: 8),
              SegToggle<bool>(
                value: l.inclusive,
                options: const [(false, 'Excl'), (true, 'Incl')],
                onChanged: (v) => setState(() => l.inclusive = v),
              ),
            ],
          ),
          FieldError(show('rate')),
          gap,
          half(
            AppInput(
              key: ValueKey('mrp-${l.key}-$_gen'),
              label: 'MRP / Pack',
              required: true,
              numeric: true,
              prefixText: '₹ ',
              initialValue: l.mrp,
              error: show('mrp'),
              onChanged: (v) => setState(() => l.mrp = v),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppInput(
                  key: ValueKey('sale-${l.key}-$_gen'),
                  label: 'Selling / Pack',
                  numeric: true,
                  prefixText: '₹ ',
                  initialValue: l.sale,
                  onChanged: (v) => setState(() => l.sale = v),
                ),
                if (above)
                  Padding(
                    padding: const EdgeInsets.only(top: 5, left: 4),
                    child: Text(
                      'Above MRP',
                      style: AppText.xs.copyWith(
                        color: const Color(0xFFD97706),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AppInput(
                  key: ValueKey('disc-${l.key}-$_gen'),
                  label: 'Discount',
                  numeric: true,
                  hint: '0',
                  initialValue: l.disc,
                  onChanged: (v) => setState(() => l.disc = v),
                ),
              ),
              const SizedBox(width: 8),
              SegToggle<bool>(
                value: l.discPct,
                options: const [(false, '₹'), (true, '%')],
                onChanged: (v) => setState(() => l.discPct = v),
              ),
            ],
          ),
          FieldError(show('disc')),
          gap,
          AppDropdown<double>(
            label: 'GST',
            sheetTitle: 'GST',
            value: l.gst,
            options: [
              for (final g in gstRates) DropOption(g, '${numText(g)}%'),
            ],
            onChanged: (v) => setState(() => l.gst = v),
          ),
          gap,
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FB),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Amount',
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Tone.muted,
                    ),
                  ),
                ),
                Text(
                  amt(c.amount),
                  style: AppText.base.copyWith(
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

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

/// Scanned draft — review required: in place of the blue note on a scan.
class _ScannedNote extends StatelessWidget {
  const _ScannedNote(this.scan, {required this.unmatched});

  final ScannedGrn scan;
  final bool unmatched;

  @override
  Widget build(BuildContext context) {
    final n = scan.lines.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF),
        border: Border.all(color: const Color(0xFFC7D2FE)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  LucideIcons.scanLine,
                  size: 16,
                  color: Color(0xFF3244F9),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scanned draft — review required',
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF1E1B4B),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${scan.images} image${scan.images == 1 ? '' : 's'} · '
                      '$n extracted line${n == 1 ? '' : 's'} · '
                      '${scan.creditsUsed} scan'
                      '${scan.creditsUsed == 1 ? '' : 's'} used',
                      style: AppText.xs.copyWith(
                        color: const Color(0xFF3730A3),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFC7D2FE)),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'Draft Mode',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF4338CA),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Confirm the supplier and match every invoice line to the right '
            'inventory product. Missing batch, expiry, UoM or price details '
            'must be completed before creating the GRN.',
            style: AppText.xs.copyWith(
              color: const Color(0xFF312E81),
              height: 1.45,
            ),
          ),
          if (unmatched) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                border: Border.all(color: const Color(0xFFFDE68A)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Some invoice lines could not be matched safely. Pick the '
                'product in the highlighted fields, create it, or remove the '
                'line.',
                style: AppText.xs.copyWith(color: const Color(0xFF78350F)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The blue note under the GRN details.
class _InfoNote extends StatelessWidget {
  const _InfoNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: const Color(0xFFEFF6FF),
      border: Border.all(color: const Color(0xFFDBEAFE)),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(LucideIcons.info, size: 16, color: Color(0xFF1E40AF)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: AppText.sm.copyWith(
              color: const Color(0xFF1E40AF),
              height: 1.45,
            ),
          ),
        ),
      ],
    ),
  );
}
