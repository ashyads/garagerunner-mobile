import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/garage_data.dart';
import '../returns/garage_returns.dart';
import 'inventory_data.dart';

/// Procurement on the workshop's own records (`procurement.ts` on the
/// dashboard): suppliers own purchase orders; a GRN receives stock against
/// a PO (or directly) and carries the supplier payments. Debit notes from
/// Returns to Supplier reduce what is still owed on a GRN. Changes stay on
/// the phone until the GarageRunner backend is in.

double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
String _s(Object? v) => v == null ? '' : '$v';
String? _opt(Object? v) => v == null || '$v'.isEmpty ? null : '$v';
double? _optD(Object? v) => v == null ? null : _d(v);
double _r2(num x) => (x * 100).roundToDouble() / 100;
List<Map<String, dynamic>> _maps(Object? v) => [
  for (final e in (v is List ? v : const []))
    if (e is Map) Map<String, dynamic>.from(e),
];

// ── Suppliers ───────────────────────────────────────────────────────────

class Supplier {
  const Supplier({
    required this.id,
    required this.name,
    this.contact,
    this.phone,
    this.email,
    required this.gstRegistered,
    this.gstin,
    this.state,
    this.legalName,
    this.address,
    this.city,
    this.pin,
    this.terms,
    this.creditLimit,
    this.bank,
    this.account,
    this.ifsc,
    this.notes,
    required this.createdOn,
  });

  final int id;
  final String name;
  final String? contact;

  /// Ten digits, no +91.
  final String? phone;
  final String? email;
  final bool gstRegistered;
  final String? gstin;
  final String? state;
  final String? legalName;
  final String? address;
  final String? city;
  final String? pin;

  /// "Net 30".
  final String? terms;
  final double? creditLimit;
  final String? bank;
  final String? account;
  final String? ifsc;
  final String? notes;

  /// yyyy-mm-dd
  final String createdOn;

  factory Supplier.fromJson(Map<String, dynamic> j) => Supplier(
    id: _i(j['id']),
    name: _s(j['name']),
    contact: _opt(j['contact']),
    phone: _opt(j['phone']),
    email: _opt(j['email']),
    gstRegistered: j['gstRegistered'] == true,
    gstin: _opt(j['gstin']),
    state: _opt(j['state']),
    legalName: _opt(j['legalName']),
    address: _opt(j['address']),
    city: _opt(j['city']),
    pin: _opt(j['pin']),
    terms: _opt(j['terms']),
    creditLimit: _optD(j['creditLimit']),
    bank: _opt(j['bank']),
    account: _opt(j['account']),
    ifsc: _opt(j['ifsc']),
    notes: _opt(j['notes']),
    createdOn: _s(j['createdOn']),
  );

  /// The same supplier with [id] and [createdOn] taken from [base].
  Supplier keeping(Supplier base) => Supplier(
    id: base.id,
    name: name,
    contact: contact,
    phone: phone,
    email: email,
    gstRegistered: gstRegistered,
    gstin: gstin,
    state: state,
    legalName: legalName,
    address: address,
    city: city,
    pin: pin,
    terms: terms,
    creditLimit: creditLimit,
    bank: bank,
    account: account,
    ifsc: ifsc,
    notes: notes ?? base.notes,
    createdOn: base.createdOn,
  );
}

/// "+91 98100 22451", or "—".
String phoneText(String? p) => p == null || p.length < 6
    ? (p ?? '—')
    : '+91 ${p.substring(0, 5)} ${p.substring(5)}';

const paymentTerms = [
  'Immediate',
  'Net 7',
  'Net 15',
  'Net 30',
  'Net 45',
  'Net 60',
];

// ── Purchase orders ─────────────────────────────────────────────────────

enum PoStatus {
  draft('Draft'),
  sent('Pending'),
  partial('Partial'),
  received('Completed'),
  cancelled('Cancelled');

  const PoStatus(this.label);
  final String label;
}

class PoItem {
  const PoItem({
    required this.id,
    required this.productId,
    required this.qty,
    required this.rate,
    required this.discPct,
    required this.gst,
  });

  final int id;
  final String productId;

  /// In the product's Pack UoM.
  final double qty;

  /// Per pack, before GST.
  final double rate;
  final double discPct;
  final double gst;

  factory PoItem.fromJson(Map<String, dynamic> j) => PoItem(
    id: _i(j['id']),
    productId: _s(j['productId']),
    qty: _d(j['qty']),
    rate: _d(j['rate']),
    discPct: _d(j['discPct']),
    gst: _d(j['gst']),
  );
}

class PurchaseOrder {
  const PurchaseOrder({
    required this.id,
    required this.no,
    required this.supplierId,
    required this.date,
    required this.status,
    required this.items,
    this.remarks,
    required this.createdAt,
  });

  final int id;
  final String no;
  final int supplierId;

  /// yyyy-mm-dd
  final String date;

  /// The saved status, DRAFT / SENT / CANCELLED; Pending, Partial and
  /// Completed are worked out from the GRNs ([ProcurementState.poStatus]).
  final String status;
  final List<PoItem> items;
  final String? remarks;
  final String createdAt;

  factory PurchaseOrder.fromJson(Map<String, dynamic> j) => PurchaseOrder(
    id: _i(j['id']),
    no: _s(j['no']),
    supplierId: _i(j['supplierId']),
    date: _s(j['date']),
    status: _s(j['status']),
    items: [for (final i in _maps(j['items'])) PoItem.fromJson(i)],
    remarks: _opt(j['remarks']),
    createdAt: _s(j['createdAt']),
  );

  PurchaseOrder withStatus(String to) => PurchaseOrder(
    id: id,
    no: no,
    supplierId: supplierId,
    date: date,
    status: to,
    items: items,
    remarks: remarks,
    createdAt: createdAt,
  );
}

const paymentModes = ['Cash', 'UPI', 'Bank Transfer', 'Cheque', 'Card'];

/// The po number for an id: `PO-0007`.
String poNoOf(int id) => 'PO-${'$id'.padLeft(4, '0')}';

/// One PO line's money: before and after discount, GST and amount.
({double gross, double disc, double net, double gstAmt, double amount})
poItemMath({
  required double qty,
  required double rate,
  required double discPct,
  required double gst,
}) {
  final gross = qty * rate;
  final disc = gross * discPct / 100;
  final net = gross - disc;
  final gstAmt = net * gst / 100;
  return (
    gross: gross,
    disc: _r2(disc),
    net: _r2(net),
    gstAmt: _r2(gstAmt),
    amount: _r2(net + gstAmt),
  );
}

({double net, double gst, double total}) poMath(PurchaseOrder po) {
  final lines = [
    for (final i in po.items)
      poItemMath(qty: i.qty, rate: i.rate, discPct: i.discPct, gst: i.gst),
  ];
  final net = _r2(lines.fold(0.0, (s, l) => s + l.net));
  final gst = _r2(lines.fold(0.0, (s, l) => s + l.gstAmt));
  return (net: net, gst: gst, total: _r2(net + gst));
}

// ── GRNs ────────────────────────────────────────────────────────────────

class GrnPayment {
  const GrnPayment({
    required this.id,
    required this.paidAt,
    required this.amount,
    required this.mode,
    this.note,
  });

  final int id;

  /// yyyy-mm-ddThh:mm
  final String paidAt;
  final double amount;
  final String mode;
  final String? note;

  factory GrnPayment.fromJson(Map<String, dynamic> j) => GrnPayment(
    id: _i(j['id']),
    paidAt: _s(j['paidAt']),
    amount: _d(j['amount']),
    mode: _s(j['mode']),
    note: _opt(j['note']),
  );
}

class GrnBatch {
  const GrnBatch({
    required this.batchId,
    required this.itemId,
    required this.name,
    required this.batchNo,
    this.mfg,
    this.expiry,
    required this.received,
    required this.onHand,
    required this.cost,
    this.poItemId,
    this.free,
    this.mrp,
    this.sale,
    this.discount,
    this.overallDiscount,
    this.gst,
    this.purchaseUom,
    this.purchaseFactor,
    this.rateMode,
  });

  final int batchId;

  /// Product id.
  final String itemId;
  final String name;
  final String batchNo;
  final String? mfg;
  final String? expiry;

  /// Dispense units, free ones included.
  final double received;
  final double onHand;

  /// Purchase cost per dispense unit.
  final double cost;
  final int? poItemId;
  final double? free;
  final double? mrp;
  final double? sale;
  final double? discount;
  final double? overallDiscount;
  final double? gst;

  /// The unit it was bought in, and dispense units in one of it.
  final String? purchaseUom;
  final double? purchaseFactor;

  /// EXCLUSIVE or INCLUSIVE (of GST), as the rate was typed.
  final String? rateMode;

  factory GrnBatch.fromJson(Map<String, dynamic> j) => GrnBatch(
    batchId: _i(j['batchId']),
    itemId: _s(j['itemId']),
    name: _s(j['name']),
    batchNo: _s(j['batchNo']),
    mfg: _opt(j['mfg']),
    expiry: _opt(j['expiry']),
    received: _d(j['received']),
    onHand: _d(j['onHand']),
    cost: _d(j['cost']),
    poItemId: j['poItemId'] == null ? null : _i(j['poItemId']),
    free: _optD(j['free']),
    mrp: _optD(j['mrp']),
    sale: _optD(j['sale']),
    discount: _optD(j['discount']),
    overallDiscount: _optD(j['overallDiscount']),
    gst: _optD(j['gst']),
    purchaseUom: _opt(j['purchaseUom']),
    purchaseFactor: _optD(j['purchaseFactor']),
    rateMode: _opt(j['rateMode']),
  );
}

class Grn {
  const Grn({
    required this.id,
    required this.no,
    required this.supplier,
    required this.invoiceNo,
    required this.date,
    required this.batches,
    this.supplierId,
    this.poId,
    this.purchaseDate,
    this.draft = false,
    this.payments = const [],
    this.remarks,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String no;

  /// The supplier's name as shown.
  final String supplier;
  final String invoiceNo;

  /// yyyy-mm-dd
  final String date;
  final List<GrnBatch> batches;
  final int? supplierId;
  final int? poId;
  final String? purchaseDate;
  final bool draft;
  final List<GrnPayment> payments;
  final String? remarks;
  final String? createdAt;
  final String? updatedAt;

  factory Grn.fromJson(Map<String, dynamic> j) => Grn(
    id: _i(j['id']),
    no: _s(j['no']),
    supplier: _s(j['supplier']),
    invoiceNo: _s(j['invoiceNo']),
    date: _s(j['date']),
    batches: [for (final b in _maps(j['batches'])) GrnBatch.fromJson(b)],
    supplierId: j['supplierId'] == null ? null : _i(j['supplierId']),
    poId: j['poId'] == null ? null : _i(j['poId']),
    purchaseDate: _opt(j['purchaseDate']),
    draft: j['draft'] == true,
    payments: [for (final p in _maps(j['payments'])) GrnPayment.fromJson(p)],
    remarks: _opt(j['remarks']),
    createdAt: _opt(j['createdAt']),
    updatedAt: _opt(j['updatedAt']),
  );

  Grn withSupplier(String name) => copyWith(supplier: name);

  Grn copyWith({
    String? supplier,
    List<GrnPayment>? payments,
    String? updatedAt,
  }) => Grn(
    id: id,
    no: no,
    supplier: supplier ?? this.supplier,
    invoiceNo: invoiceNo,
    date: date,
    batches: batches,
    supplierId: supplierId,
    poId: poId,
    purchaseDate: purchaseDate,
    draft: draft,
    payments: payments ?? this.payments,
    remarks: remarks,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

enum GrnPayStatus {
  paid('Paid'),
  partial('Partial'),
  unpaid('Unpaid');

  const GrnPayStatus(this.label);
  final String label;
}

/// One GRN line's money (older sample lines fall back to the product).
class GrnLineMath {
  const GrnLineMath({
    required this.product,
    required this.upp,
    required this.paidPacks,
    required this.freePacks,
    required this.ratePack,
    required this.mrp,
    required this.sale,
    required this.gross,
    required this.disc,
    required this.overall,
    required this.taxable,
    required this.gst,
    required this.gstAmt,
    required this.total,
  });

  final Product? product;

  /// Dispense units in a pack.
  final double upp;
  final double paidPacks;
  final double freePacks;

  /// Per pack, before GST.
  final double ratePack;

  /// Per dispense unit.
  final double mrp;
  final double sale;
  final double gross;
  final double disc;
  final double overall;
  final double taxable;
  final double gst;
  final double gstAmt;
  final double total;
}

class GrnMath {
  const GrnMath({
    required this.lines,
    required this.gross,
    required this.lineDiscount,
    required this.overallDiscount,
    required this.rounding,
    required this.taxable,
    required this.gst,
    required this.total,
    required this.paid,
    required this.debitNotes,
    required this.balance,
    required this.payment,
  });

  final List<GrnLineMath> lines;
  final double gross;
  final double lineDiscount;
  final double overallDiscount;
  final double rounding;
  final double taxable;
  final double gst;

  /// Rounded to the rupee.
  final double total;
  final double paid;
  final double debitNotes;
  final double balance;
  final GrnPayStatus payment;
}

// ── Suppliers' totals ───────────────────────────────────────────────────

enum SupplierPay {
  paid('Paid'),
  partial('Partial'),
  due('Due');

  const SupplierPay(this.label);
  final String label;
}

class SupplierStats {
  const SupplierStats({
    required this.pos,
    required this.poValue,
    required this.grns,
    required this.billed,
    required this.paid,
    required this.debitNotes,
    required this.pending,
    required this.outstanding,
    required this.status,
  });

  final List<PurchaseOrder> pos;

  /// Of the POs not cancelled.
  final double poValue;

  /// Posted GRNs.
  final List<Grn> grns;
  final double billed;
  final double paid;
  final double debitNotes;

  /// Still to be received on open POs.
  final double pending;
  final double outstanding;
  final SupplierPay status;
}

class ProcurementState {
  const ProcurementState({
    required this.suppliers,
    required this.pos,
    required this.grns,
    required this.inv,
    required this.supplierReturns,
  });

  final List<Supplier> suppliers;
  final List<PurchaseOrder> pos;
  final List<Grn> grns;
  final InventoryState inv;
  final List<ReturnRecord> supplierReturns;

  Supplier? supplier(int? id) => suppliers.where((s) => s.id == id).firstOrNull;

  PurchaseOrder? po(int? id) => pos.where((p) => p.id == id).firstOrNull;

  Grn? grn(int? id) => grns.where((g) => g.id == id).firstOrNull;

  /// "PO-0007", from the PO when it is still on the phone.
  String poNo(int id) => po(id)?.no ?? poNoOf(id);

  /// Products that can go on a PO or GRN: those not archived.
  List<Product> get purchasableProducts => [
    for (final p in inv.products)
      if (!p.archived) p,
  ];

  /// The stock batch a posted GRN line became (after sales, jobs and
  /// returns).
  Batch? batchOf(Grn g, GrnBatch b) => inv.batches
      .where((x) => x.id == 'B-${b.batchId}' && x.grnId == g.id)
      .firstOrNull;

  int? supplierIdOf(Grn g) =>
      g.supplierId ??
      suppliers.where((s) => s.name == g.supplier).firstOrNull?.id;

  List<Grn> grnsOf(int supplierId) => [
    for (final g in grns)
      if (g.supplierId == supplierId || supplierIdOf(g) == supplierId) g,
  ];

  /// Posted GRNs raised against a PO.
  List<Grn> grnsOfPo(int poId) => [
    for (final g in grns)
      if (g.poId == poId && !g.draft) g,
  ];

  /// Packs of a PO line received so far (free units don't fill an order).
  double receivedPacks(PurchaseOrder po, PoItem item) {
    final upp = inv.product(item.productId)?.unitsPerPack ?? 1;
    final units = grnsOfPo(po.id)
        .expand((g) => g.batches)
        .where((b) => b.poItemId == item.id)
        .fold(0.0, (s, b) => s + b.received - (b.free ?? 0));
    return _r2(units / (upp > 0 ? upp : 1));
  }

  double remainingPacks(PurchaseOrder po, PoItem item) =>
      math.max(0, _r2(item.qty - receivedPacks(po, item)));

  PoStatus poStatus(PurchaseOrder po) {
    if (po.status == 'DRAFT') return PoStatus.draft;
    if (po.status == 'CANCELLED') return PoStatus.cancelled;
    final got = [for (final i in po.items) receivedPacks(po, i)];
    var all = true;
    for (final (k, i) in po.items.indexed) {
      if (got[k] < i.qty) all = false;
    }
    if (all) return PoStatus.received;
    if (got.any((g) => g > 0)) return PoStatus.partial;
    return PoStatus.sent;
  }

  /// POs a GRN can be raised against: sent, with something still to come.
  List<PurchaseOrder> get openPurchaseOrders => [
    for (final p in pos)
      if ({PoStatus.sent, PoStatus.partial}.contains(poStatus(p)) &&
          p.items.any((i) => remainingPacks(p, i) > 0))
        p,
  ];

  GrnLineMath grnLine(GrnBatch b) {
    final p = inv.product(b.itemId);
    final free = b.free ?? 0;
    final gross = _r2((b.received - free) * b.cost);
    final disc = _r2(b.discount ?? 0);
    final overall = _r2(b.overallDiscount ?? 0);
    final taxable = _r2(math.max(0, gross - disc - overall));
    final gst = b.gst ?? p?.gst ?? 0;
    final gstAmt = _r2(taxable * gst / 100);
    final upp = (p?.unitsPerPack ?? 1) > 0 ? p?.unitsPerPack ?? 1 : 1.0;
    return GrnLineMath(
      product: p,
      upp: upp,
      paidPacks: _r2((b.received - free) / upp),
      freePacks: _r2(free / upp),
      ratePack: _r2(b.cost * upp),
      mrp: b.mrp ?? p?.mrp ?? 0,
      sale: b.sale ?? p?.selling ?? 0,
      gross: gross,
      disc: disc,
      overall: overall,
      taxable: taxable,
      gst: gst,
      gstAmt: gstAmt,
      total: _r2(taxable + gstAmt),
    );
  }

  /// Value of a return to supplier.
  static double returnValue(ReturnRecord r) => _r2(
    _maps(r['items']).fold(0.0, (s, i) => s + _d(i['qty']) * _d(i['unitCost'])),
  );

  GrnMath grnMath(Grn g) {
    final lines = [for (final b in g.batches) grnLine(b)];
    final taxable = _r2(lines.fold(0.0, (s, l) => s + l.taxable));
    final gst = _r2(lines.fold(0.0, (s, l) => s + l.gstAmt));
    final exact = _r2(taxable + gst);
    final total = exact.roundToDouble();
    final paid = _r2(g.payments.fold(0.0, (s, p) => s + p.amount));
    final debitNotes = _r2(
      supplierReturns
          .where(
            (r) =>
                _i(r['grnId']) == g.id &&
                r['status'] != 'CANCELLED' &&
                r['settlement'] == 'DEBIT_NOTE',
          )
          .fold(0.0, (s, r) => s + returnValue(r)),
    );
    final balance = g.draft
        ? 0.0
        : math.max(0.0, _r2(total - paid - debitNotes));
    return GrnMath(
      lines: lines,
      gross: _r2(lines.fold(0.0, (s, l) => s + l.gross)),
      lineDiscount: _r2(lines.fold(0.0, (s, l) => s + l.disc)),
      overallDiscount: _r2(lines.fold(0.0, (s, l) => s + l.overall)),
      rounding: _r2(total - exact),
      taxable: taxable,
      gst: gst,
      total: total,
      paid: paid,
      debitNotes: debitNotes,
      balance: balance,
      payment: balance <= 0
          ? GrnPayStatus.paid
          : paid + debitNotes > 0
          ? GrnPayStatus.partial
          : GrnPayStatus.unpaid,
    );
  }

  SupplierStats supplierStats(int id) {
    final mine = [
      for (final p in pos)
        if (p.supplierId == id) p,
    ];
    final live = mine.where((p) => p.status != 'CANCELLED').toList();
    final posted = grnsOf(id).where((g) => !g.draft).toList();
    final math = [for (final g in posted) grnMath(g)];
    var pending = 0.0;
    for (final p in live) {
      if (!{PoStatus.sent, PoStatus.partial}.contains(poStatus(p))) continue;
      for (final i in p.items) {
        pending += poItemMath(
          qty: remainingPacks(p, i),
          rate: i.rate,
          discPct: i.discPct,
          gst: i.gst,
        ).amount;
      }
    }
    final paid = _r2(math.fold(0.0, (s, m) => s + m.paid));
    final debitNotes = _r2(math.fold(0.0, (s, m) => s + m.debitNotes));
    final outstanding = _r2(math.fold(0.0, (s, m) => s + m.balance));
    return SupplierStats(
      pos: mine,
      poValue: _r2(live.fold(0.0, (s, p) => s + poMath(p).total)),
      grns: posted,
      billed: _r2(math.fold(0.0, (s, m) => s + m.total)),
      paid: paid,
      debitNotes: debitNotes,
      pending: _r2(pending),
      outstanding: outstanding,
      status: outstanding <= 0
          ? SupplierPay.paid
          : paid + debitNotes > 0
          ? SupplierPay.partial
          : SupplierPay.due,
    );
  }

  /// A supplier with POs or GRNs can't be deleted: their history would be
  /// orphaned.
  bool canDeleteSupplier(int id) =>
      !pos.any((p) => p.supplierId == id) && grnsOf(id).isEmpty;
}

/// One line of a GRN being saved.
class GrnLineInput {
  const GrnLineInput({
    required this.productId,
    this.poItemId,
    required this.batchNo,
    this.mfg,
    this.expiry,
    required this.purchaseUom,
    required this.purchaseFactor,
    required this.paidUnits,
    required this.freeUnits,
    required this.cost,
    required this.mrp,
    required this.sale,
    required this.discount,
    required this.gst,
    required this.rateMode,
  });

  final String productId;
  final int? poItemId;
  final String batchNo;
  final String? mfg;
  final String? expiry;
  final String purchaseUom;

  /// Dispense units in one purchase UoM.
  final double purchaseFactor;

  /// Dispense units.
  final double paidUnits;
  final double freeUnits;

  /// Per dispense unit, before GST.
  final double cost;

  /// Per dispense unit.
  final double mrp;
  final double sale;

  /// Line discount, ₹.
  final double discount;
  final double gst;
  final String rateMode;
}

class GrnInput {
  const GrnInput({
    required this.supplierId,
    this.poId,
    required this.date,
    required this.invoiceNo,
    required this.purchaseDate,
    this.remarks,
    required this.overallDiscount,
    required this.lines,
  });

  final int supplierId;
  final int? poId;
  final String date;
  final String invoiceNo;
  final String purchaseDate;
  final String? remarks;
  final double overallDiscount;
  final List<GrnLineInput> lines;
}

/// Share of the overall discount each line carries: in proportion to its
/// value after line discount (any paisa left by rounding goes on the last).
List<double> allocateOverall(
  List<({double gross, double disc})> lines,
  double overall,
) {
  final base = [for (final l in lines) math.max(0.0, l.gross - l.disc)];
  final sum = base.fold(0.0, (s, v) => s + v);
  if (overall == 0 || sum == 0) return [for (final _ in lines) 0.0];
  final shares = [for (final v in base) _r2(overall * v / sum)];
  shares[shares.length - 1] = _r2(
    shares.last + overall - shares.fold(0.0, (s, v) => s + v),
  );
  return shares;
}

String _yearsBefore(String iso, int years) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final m = DateTime(d.year - years, d.month, d.day);
  String two(int n) => '$n'.padLeft(2, '0');
  return '${m.year}-${two(m.month)}-${two(m.day)}';
}

/// The phone's own suppliers, POs and GRNs, as loaded or since edited.
class ProcurementRecords {
  const ProcurementRecords({
    required this.suppliers,
    required this.pos,
    required this.grns,
  });

  final List<Supplier> suppliers;
  final List<PurchaseOrder> pos;
  final List<Grn> grns;
}

class ProcurementStore extends Notifier<ProcurementRecords> {
  @override
  ProcurementRecords build() {
    final data = ref.read(garageDataProvider).raw;
    final raw = (data['procurement'] as Map?) ?? {};
    final returns = (data['returns'] as Map?) ?? {};
    return ProcurementRecords(
      suppliers: [
        for (final j in _maps(raw['SUPPLIERS'])) Supplier.fromJson(j),
      ],
      pos: [
        for (final j in _maps(raw['PURCHASE_ORDERS']))
          PurchaseOrder.fromJson(j),
      ],
      grns: [for (final j in _maps(returns['GRNS'])) Grn.fromJson(j)],
    );
  }

  void _put({
    List<Supplier>? suppliers,
    List<PurchaseOrder>? pos,
    List<Grn>? grns,
  }) => state = ProcurementRecords(
    suppliers: suppliers ?? state.suppliers,
    pos: pos ?? state.pos,
    grns: grns ?? state.grns,
  );

  /// yyyy-mm-ddThh:mm, on the data's today.
  String _now() {
    final t = DateTime.now();
    String two(int n) => '$n'.padLeft(2, '0');
    return '${ref.read(inventoryStore).today}T${two(t.hour)}:${two(t.minute)}';
  }

  /// The number the next new PO gets.
  String get nextPoNo =>
      poNoOf(state.pos.fold(0, (m, p) => math.max(m, p.id)) + 1);

  /// Creates a PO (first in the list) or saves over [editId]. Line ids of 0
  /// get new ones.
  PurchaseOrder savePurchaseOrder({
    required int supplierId,
    required String date,
    required List<PoItem> items,
    required String status,
    String? remarks,
    int? editId,
  }) {
    var nextItem =
        state.pos.expand((p) => p.items).fold(0, (m, i) => math.max(m, i.id)) +
        1;
    final lines = [
      for (final i in items)
        i.id > 0
            ? i
            : PoItem(
                id: nextItem++,
                productId: i.productId,
                qty: i.qty,
                rate: i.rate,
                discPct: i.discPct,
                gst: i.gst,
              ),
    ];
    final old = state.pos.where((p) => p.id == editId).firstOrNull;
    final note = remarks?.trim();
    if (old != null) {
      final saved = PurchaseOrder(
        id: old.id,
        no: old.no,
        supplierId: supplierId,
        date: date,
        status: status,
        items: lines,
        remarks: note == null || note.isEmpty ? null : note,
        createdAt: old.createdAt,
      );
      _put(pos: [for (final p in state.pos) p.id == old.id ? saved : p]);
      return saved;
    }
    final id = state.pos.fold(0, (m, p) => math.max(m, p.id)) + 1;
    final po = PurchaseOrder(
      id: id,
      no: poNoOf(id),
      supplierId: supplierId,
      date: date,
      status: status,
      items: lines,
      remarks: note == null || note.isEmpty ? null : note,
      createdAt: _now(),
    );
    _put(pos: [po, ...state.pos]);
    return po;
  }

  /// DRAFT → SENT, or → CANCELLED.
  void setPoStatus(int id, String status) => _put(
    pos: [for (final p in state.pos) p.id == id ? p.withStatus(status) : p],
  );

  /// Creates a GRN (or saves over the draft [editId]). Posting
  /// ([draft] false) adds its batches to stock.
  Grn saveGrn(GrnInput input, {required bool draft, int? editId}) {
    final inv = ref.read(inventoryStore);
    final supplier = state.suppliers.firstWhere(
      (s) => s.id == input.supplierId,
    );
    final old = state.grns.where((g) => g.id == editId).firstOrNull;
    var nextBatch =
        state.grns
            .expand((g) => g.batches)
            .fold(0, (m, b) => math.max(m, b.batchId)) +
        1;
    final shares = allocateOverall([
      for (final l in input.lines)
        (gross: l.paidUnits * l.cost, disc: l.discount),
    ], input.overallDiscount);
    final batches = [
      for (final (i, l) in input.lines.indexed)
        GrnBatch(
          batchId: nextBatch++,
          itemId: l.productId,
          name: inv.product(l.productId)?.name ?? l.productId,
          batchNo: l.batchNo.trim(),
          mfg: l.mfg,
          expiry: l.expiry,
          received: l.paidUnits + l.freeUnits,
          onHand: l.paidUnits + l.freeUnits,
          cost: l.cost,
          poItemId: l.poItemId,
          free: l.freeUnits,
          purchaseUom: l.purchaseUom,
          purchaseFactor: l.purchaseFactor,
          mrp: l.mrp,
          sale: l.sale,
          discount: l.discount,
          overallDiscount: shares[i],
          gst: l.gst,
          rateMode: l.rateMode,
        ),
    ];
    final stamp = _now();
    final note = input.remarks?.trim();
    final id = old?.id ?? state.grns.fold(0, (m, g) => math.max(m, g.id)) + 1;
    final g = Grn(
      id: id,
      no: old?.no ?? 'GRN-$id',
      supplier: supplier.name,
      supplierId: supplier.id,
      poId: input.poId,
      invoiceNo: input.invoiceNo.trim(),
      date: input.date,
      purchaseDate: input.purchaseDate,
      remarks: note == null || note.isEmpty ? null : note,
      batches: batches,
      draft: draft,
      payments: old?.payments ?? const [],
      createdAt: old?.createdAt ?? stamp,
      updatedAt: old == null ? null : stamp,
    );
    _put(
      grns: old == null
          ? [g, ...state.grns]
          : [for (final x in state.grns) x.id == g.id ? g : x],
    );
    if (!draft) {
      ref.read(inventoryStore.notifier).addBatches([
        for (final b in g.batches)
          Batch(
            id: 'B-${b.batchId}',
            productId: b.itemId,
            batchNo: b.batchNo,
            grnId: g.id,
            supplier: g.supplier,
            mfg:
                b.mfg ?? (b.expiry == null ? null : _yearsBefore(b.expiry!, 2)),
            expiry: b.expiry,
            received: g.date,
            initial: b.received,
            current: b.onHand,
            purchaseRate: b.cost * (inv.product(b.itemId)?.unitsPerPack ?? 1),
          ),
      ]);
    }
    return g;
  }

  /// Adds a supplier payment to [grnId].
  GrnPayment recordGrnPayment(
    int grnId, {
    required double amount,
    required String mode,
    String? note,
  }) {
    final id =
        state.grns
            .expand((g) => g.payments)
            .fold(0, (m, p) => math.max(m, p.id)) +
        1;
    final p = GrnPayment(
      id: id,
      paidAt: _now(),
      amount: amount,
      mode: mode,
      note: note == null || note.trim().isEmpty ? null : note.trim(),
    );
    _put(
      grns: [
        for (final g in state.grns)
          g.id == grnId
              ? g.copyWith(payments: [...g.payments, p], updatedAt: p.paidAt)
              : g,
      ],
    );
    return p;
  }

  void _set({List<Supplier>? suppliers, List<Grn>? grns}) =>
      state = ProcurementRecords(
        suppliers: suppliers ?? state.suppliers,
        pos: state.pos,
        grns: grns ?? state.grns,
      );

  /// Adds [s] at the top with the next id and today's date.
  Supplier addSupplier(Supplier s) {
    final id = state.suppliers.fold(0, (m, x) => math.max(m, x.id)) + 1;
    final created = s.keeping(
      Supplier(
        id: id,
        name: s.name,
        gstRegistered: s.gstRegistered,
        createdOn: ref.read(inventoryStore).today,
      ),
    );
    _set(suppliers: [created, ...state.suppliers]);
    return created;
  }

  /// Saves [s] over the supplier with its id; a rename follows into the
  /// GRNs and batches that show the supplier's name.
  void updateSupplier(Supplier s) {
    final old = state.suppliers.where((x) => x.id == s.id).firstOrNull;
    if (old == null) return;
    final saved = s.keeping(old);
    _set(
      suppliers: [for (final x in state.suppliers) x.id == s.id ? saved : x],
      grns: old.name == saved.name
          ? null
          : [
              for (final g in state.grns)
                g.supplierId == s.id || g.supplier == old.name
                    ? g.withSupplier(saved.name)
                    : g,
            ],
    );
    if (old.name != saved.name) {
      ref.read(inventoryStore.notifier).renameSupplier(old.name, saved.name);
    }
  }

  void deleteSupplier(int id) => _set(
    suppliers: [
      for (final s in state.suppliers)
        if (s.id != id) s,
    ],
  );

  /// Puts back [s] where it was (an Undo).
  void restoreSupplier(Supplier s, int index) => _set(
    suppliers: [...state.suppliers]
      ..insert(index.clamp(0, state.suppliers.length), s),
  );
}

final procurementStore = NotifierProvider<ProcurementStore, ProcurementRecords>(
  ProcurementStore.new,
);

/// The records with the stock and returns they're worked out against.
final procurementProvider = Provider<ProcurementState>((ref) {
  final r = ref.watch(procurementStore);
  return ProcurementState(
    suppliers: r.suppliers,
    pos: r.pos,
    grns: r.grns,
    inv: ref.watch(inventoryStore),
    supplierReturns: ref.watch(garageReturnsStore).supplier,
  );
});

/// GST slabs a line can carry (`GST_RATES`).
final gstRatesProvider = Provider<List<double>>((ref) {
  final raw = (ref.watch(garageDataProvider).raw['inventory'] as Map?) ?? {};
  return [
    for (final g in (raw['GST_RATES'] as List? ?? const [0, 5, 12, 18, 28]))
      (g as num).toDouble(),
  ];
});
