import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../data/garage_data.dart';
import '../invoices/garage_invoices.dart';
import '../returns/garage_returns.dart';

/// Master Inventory on the workshop's own records (`inventory.ts` on the
/// dashboard): one product per unique part with its pack and dispense
/// units, pricing, GST, sale switch and critical stock. Stock lives in
/// batches (GRN batches plus opening stock); the movement log is rebuilt
/// from GRNs, bills and returns. Changes stay on the phone until the
/// GarageRunner backend is in.

double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
String _s(Object? v) => v == null ? '' : '$v';
String? _opt(Object? v) => v == null || '$v'.isEmpty ? null : '$v';
List<String> _strs(Object? v) => [
  for (final e in (v is List ? v : const [])) '$e',
];
double _r2(num x) => (x * 100).roundToDouble() / 100;

/// Extra packaging used only on GRNs: 1 Carton contains 12 Box.
class PurchaseUom {
  const PurchaseUom({
    required this.uom,
    required this.contains,
    required this.to,
  });

  final String uom;
  final double contains;
  final String to;

  factory PurchaseUom.fromJson(Map<String, dynamic> j) => PurchaseUom(
    uom: _s(j['uom']),
    contains: _d(j['contains']),
    to: _s(j['to']),
  );
}

class Product {
  const Product({
    required this.id,
    required this.code,
    required this.name,
    required this.brand,
    required this.categories,
    required this.hsn,
    required this.tags,
    required this.packUom,
    required this.dispenseUom,
    required this.unitsPerPack,
    required this.purchase,
    required this.selling,
    required this.mrp,
    required this.gst,
    required this.saleEnabled,
    required this.ledger,
    required this.critical,
    this.purchaseUoms = const [],
    this.archived = false,
    required this.createdOn,
  });

  final String id;
  final String code;
  final String name;
  final String brand;
  final List<String> categories;
  final String hsn;
  final List<String> tags;
  final String packUom;
  final String dispenseUom;
  final double unitsPerPack;

  /// Per pack.
  final double purchase;

  /// Per dispense unit.
  final double selling;
  final double mrp;
  final double gst;
  final bool saleEnabled;

  /// Billing account id (`gst` / `exempt`).
  final String ledger;

  /// In dispense units; at or below this the part is Low Stock.
  final double critical;
  final List<PurchaseUom> purchaseUoms;
  final bool archived;
  final DateTime createdOn;

  /// Purchase price of one dispense unit.
  double get perUnitCost => purchase / unitsPerPack;

  factory Product.fromJson(Map<String, dynamic> j) => Product(
    id: _s(j['id']),
    code: _s(j['code']),
    name: _s(j['name']),
    brand: _s(j['brand']),
    categories: _strs(j['categories']),
    hsn: _s(j['hsn']),
    tags: _strs(j['tags']),
    packUom: _s(j['packUom']),
    dispenseUom: _s(j['dispenseUom']),
    unitsPerPack: _d(j['unitsPerPack']) <= 0 ? 1 : _d(j['unitsPerPack']),
    purchase: _d(j['purchase']),
    selling: _d(j['selling']),
    mrp: _d(j['mrp']),
    gst: _d(j['gst']),
    saleEnabled: j['saleEnabled'] != false,
    ledger: _s(j['ledger']).isEmpty ? 'gst' : _s(j['ledger']),
    critical: _d(j['critical']),
    purchaseUoms: [
      for (final u in (j['purchaseUoms'] as List? ?? const []))
        PurchaseUom.fromJson(Map<String, dynamic>.from(u as Map)),
    ],
    archived: j['archived'] == true,
    createdOn: DateTime.tryParse(_s(j['createdOn'])) ?? DateTime(2026),
  );

  Product copyWith({bool? archived, List<String>? categories}) => Product(
    id: id,
    code: code,
    name: name,
    brand: brand,
    categories: categories ?? this.categories,
    hsn: hsn,
    tags: tags,
    packUom: packUom,
    dispenseUom: dispenseUom,
    unitsPerPack: unitsPerPack,
    purchase: purchase,
    selling: selling,
    mrp: mrp,
    gst: gst,
    saleEnabled: saleEnabled,
    ledger: ledger,
    critical: critical,
    purchaseUoms: purchaseUoms,
    archived: archived ?? this.archived,
    createdOn: createdOn,
  );
}

/// Stock received together: a GRN line or opening stock.
class Batch {
  const Batch({
    required this.id,
    required this.productId,
    required this.batchNo,
    this.grnId,
    this.supplier,
    this.mfg,
    this.expiry,
    required this.received,
    required this.initial,
    required this.current,
    required this.purchaseRate,
  });

  final String id;
  final String productId;
  final String batchNo;
  final int? grnId;
  final String? supplier;

  /// yyyy-mm-dd
  final String? mfg;
  final String? expiry;
  final String received;
  final double initial;
  final double current;

  /// Per pack.
  final double purchaseRate;

  /// The same batch with [current] units left.
  Batch withCurrent(double current) => Batch(
    id: id,
    productId: productId,
    batchNo: batchNo,
    grnId: grnId,
    supplier: supplier,
    mfg: mfg,
    expiry: expiry,
    received: received,
    initial: initial,
    current: current,
    purchaseRate: purchaseRate,
  );

  factory Batch.fromJson(Map<String, dynamic> j) => Batch(
    id: _s(j['id']),
    productId: _s(j['productId']),
    batchNo: _s(j['batchNo']),
    grnId: j['grnId'] == null ? null : _i(j['grnId']),
    supplier: _opt(j['supplier']),
    mfg: _opt(j['mfg']),
    expiry: _opt(j['expiry']),
    received: _s(j['received']),
    initial: _d(j['initial']),
    current: _d(j['current']),
    purchaseRate: _d(j['purchaseRate']),
  );
}

enum StockStatus {
  inStock('In Stock'),
  low('Low Stock'),
  out('Out of Stock');

  const StockStatus(this.label);
  final String label;
}

enum BatchStatus {
  active('Active'),
  expiring('Expiring'),
  low('Low'),
  expired('Expired'),
  depleted('Depleted');

  const BatchStatus(this.label);
  final String label;
}

/// The stock summary of one product.
class StockInfo {
  const StockInfo({
    required this.qty,
    required this.value,
    required this.avgCost,
    required this.activeBatches,
    required this.nearestExpiry,
    required this.status,
  });

  final double qty;
  final double value;
  final double avgCost;
  final int activeBatches;
  final String? nearestExpiry;
  final StockStatus status;
}

enum MoveType {
  grn('GRN Received'),
  opening('Opening Stock'),
  sold('Sold'),
  customerReturn('Customer Return'),
  supplierReturn('Return to Supplier'),
  usedInJob('Used in Job'),
  damaged('Damaged');

  const MoveType(this.label);
  final String label;
}

/// One line of an item's movement log.
class Movement {
  const Movement({
    required this.at,
    required this.type,
    required this.qty,
    required this.reference,
    required this.note,
    this.billId,
    this.clientReturnId,
    this.supplierReturnId,
  });

  final DateTime at;
  final MoveType type;
  final double qty;
  final String reference;
  final String note;

  /// Where the reference opens.
  final int? billId;
  final int? clientReturnId;
  final int? supplierReturnId;
}

/// A category's optional details, as Furcrew's category form keeps them:
/// a parent (one level), a default GST rate and HSN.
class CategoryInfo {
  const CategoryInfo({this.parent, this.gst, this.hsn});
  final String? parent;
  final double? gst;
  final String? hsn;
}

class InventoryState {
  const InventoryState({
    required this.products,
    required this.batches,
    required this.categories,
    required this.brands,
    required this.today,
    this.categoryInfo = const {},
  });

  final Map<String, CategoryInfo> categoryInfo;

  /// Products filed under [c] (archived ones keep their category).
  int categoryCount(String c) =>
      products.where((p) => p.categories.contains(c)).length;

  List<String> childCategories(String c) => [
    for (final x in categories)
      if (categoryInfo[x]?.parent == c) x,
  ];

  /// Each top-level category followed by its sub-categories.
  List<({String name, bool child})> get orderedCategories {
    final out = <({String name, bool child})>[];
    for (final c in categories.where((c) => categoryInfo[c]?.parent == null)) {
      out.add((name: c, child: false));
      for (final k in childCategories(c)) {
        out.add((name: k, child: true));
      }
    }
    for (final c in categories) {
      if (!out.any((o) => o.name == c)) out.add((name: c, child: true));
    }
    return out;
  }

  final List<Product> products;
  final List<Batch> batches;
  final List<String> categories;
  final List<String> brands;

  /// The day the sample data is set on (`TODAY` in `inventory.ts`), which
  /// expiry and batch status are counted from.
  final String today;

  Product? product(String id) => products.where((p) => p.id == id).firstOrNull;

  List<Batch> batchesOf(String productId) =>
      batches.where((b) => b.productId == productId).toList();

  /// A batch's number in checkout and returns (its place in [batches],
  /// from 1; batches are only ever added at the end).
  int keyOf(Batch b) => batches.indexWhere((x) => x.id == b.id) + 1;

  Batch? batchOfKey(int? key) =>
      key == null || key < 1 || key > batches.length ? null : batches[key - 1];

  Batch? batch(String id) => batches.where((b) => b.id == id).firstOrNull;

  /// Whether [b] is past its expiry on [today].
  bool expired(Batch b) => b.expiry != null && b.expiry!.compareTo(today) < 0;

  /// Parts checkout can bill: on sale and not archived.
  List<Product> get sellable => [
    for (final p in products)
      if (p.saleEnabled && !p.archived) p,
  ];

  /// The product behind a checkout line's [itemId] ([partItemId]).
  Product? productOfItem(int? itemId) => itemId == null
      ? null
      : products.where((p) => partItemId(p) == itemId).firstOrNull;

  /// A product's batches in the order stock leaves them: the earliest
  /// expiry first (no expiry last), then the oldest received.
  List<Batch> pickOrder(String productId) => batchesOf(productId)
    ..sort((a, b) {
      final e = (a.expiry ?? '9999').compareTo(b.expiry ?? '9999');
      return e != 0 ? e : a.received.compareTo(b.received);
    });

  /// Where returned stock of [productId] goes back: the batch it most
  /// likely left (the first in [pickOrder] with room), else the newest.
  Batch? restockBatch(String productId) {
    final order = pickOrder(productId);
    return order.where((b) => b.current < b.initial).firstOrNull ??
        (order.isEmpty
            ? null
            : (order.toList()..sort((a, b) => a.received.compareTo(b.received)))
                  .last);
  }

  StockInfo stockOf(Product p) {
    final bs = batchesOf(p.id);
    final qty = bs.fold(0.0, (s, b) => s + b.current);
    final value = bs.fold(
      0.0,
      (s, b) => s + b.current * b.purchaseRate / p.unitsPerPack,
    );
    final received = bs.fold(0.0, (s, b) => s + b.initial);
    final avgCost = received > 0
        ? bs.fold(
                0.0,
                (s, b) => s + b.initial * b.purchaseRate / p.unitsPerPack,
              ) /
              received
        : p.perUnitCost;
    final live = bs.where((b) => b.current > 0).toList();
    final expiries = [
      for (final b in live)
        if (b.expiry != null) b.expiry!,
    ]..sort();
    return StockInfo(
      qty: qty,
      value: value,
      avgCost: avgCost,
      activeBatches: live.length,
      nearestExpiry: expiries.firstOrNull,
      status: qty <= 0
          ? StockStatus.out
          : qty <= p.critical
          ? StockStatus.low
          : StockStatus.inStock,
    );
  }

  BatchStatus batchStatus(Batch b) {
    if (b.current <= 0) return BatchStatus.depleted;
    final e = b.expiry;
    if (e != null && e.compareTo(today) < 0) return BatchStatus.expired;
    if (e != null && daysBetween(today, e) <= 120) return BatchStatus.expiring;
    // A batch down to its last fifth is running low.
    if (b.initial > 0 && b.current <= b.initial * 0.2) return BatchStatus.low;
    return BatchStatus.active;
  }
}

/// A part's item id in checkout (8000 + the number in `P-07`), which a
/// bill line carries back to the product.
int partItemId(Product p) =>
    8000 + (int.tryParse(p.id.replaceAll(RegExp(r'\D'), '')) ?? 0);

int daysBetween(String a, String b) =>
    DateTime.parse(b).difference(DateTime.parse(a)).inDays;

/// "3 Pieces", "1 Can", "500 ml".
String qtyText(num n, String uom) {
  final v = n == n.roundToDouble() ? '${n.round()}' : '$n';
  return '$v $uom${n == 1 || uom == 'ml' || uom.isEmpty ? '' : 's'}';
}

/// "06 Dec 2026", or "—".
String fmtIsoDay(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso);
  return d == null ? '—' : DateFormat('dd MMM yyyy').format(d);
}

/// ₹1.2L at a lakh and above.
String lakhs(double n, String Function(num) inr) =>
    n >= 100000 ? '₹${(n / 100000).toStringAsFixed(1)}L' : inr(n.round());

String gstText(double g) =>
    g == 0 ? 'Exempt' : '${g % 1 == 0 ? g.round() : g}%';

class InventoryStore extends Notifier<InventoryState> {
  @override
  InventoryState build() {
    final raw = (ref.read(garageDataProvider).raw['inventory'] as Map?) ?? {};
    List<Map<String, dynamic>> maps(Object? v) => [
      for (final e in (v is List ? v : const []))
        if (e is Map) Map<String, dynamic>.from(e),
    ];
    return InventoryState(
      products: [for (final j in maps(raw['PRODUCTS'])) Product.fromJson(j)],
      batches: [for (final j in maps(raw['BATCHES'])) Batch.fromJson(j)],
      categories: _strs(raw['CATEGORIES']),
      brands: _strs(raw['BRANDS']),
      today: _s(raw['TODAY']).isEmpty
          ? DateFormat('yyyy-MM-dd').format(DateTime.now())
          : _s(raw['TODAY']),
    );
  }

  /// Stock batches a posted GRN created.
  void addBatches(List<Batch> bs) =>
      state = _with(batches: [...state.batches, ...bs]);

  /// Takes [units] of [productId] out of stock, earliest expiry first
  /// (a bill or workshop use). Takes what there is when short.
  /// [from] first when given (the batch picked in checkout), then the
  /// rest earliest expiry first. Returns what came off each batch, which
  /// the bill keeps.
  List<({Batch batch, double qty})> take(
    String productId,
    double units, {
    String? from,
  }) {
    var left = units;
    final out = <({Batch batch, double qty})>[];
    final order = state.pickOrder(productId)
      ..sort((a, b) => (a.id == from ? 0 : 1) - (b.id == from ? 0 : 1));
    for (final b in order) {
      if (left <= 0) break;
      final t = math.min(left, b.current);
      if (t <= 0) continue;
      out.add((batch: b, qty: t));
      left = _r2(left - t);
    }
    _adjust({for (final t in out) t.batch.id: -t.qty});
    return out;
  }

  /// Puts [units] back on batch [batchId] (a restocked customer return),
  /// or takes them off it when negative (a return to the supplier).
  void adjustBatch(String batchId, double units) => _adjust({batchId: units});

  void _adjust(Map<String, double> by) {
    if (by.isEmpty) return;
    state = _with(
      batches: [
        for (final b in state.batches)
          by[b.id] == null
              ? b
              : b.withCurrent(math.max(0, _r2(b.current + by[b.id]!))),
      ],
    );
  }

  /// A supplier's new name, on the batches that show it.
  void renameSupplier(String from, String to) => state = _with(
    batches: [
      for (final b in state.batches)
        b.supplier == from
            ? Batch(
                id: b.id,
                productId: b.productId,
                batchNo: b.batchNo,
                grnId: b.grnId,
                supplier: to,
                mfg: b.mfg,
                expiry: b.expiry,
                received: b.received,
                initial: b.initial,
                current: b.current,
                purchaseRate: b.purchaseRate,
              )
            : b,
    ],
  );

  InventoryState _with({
    List<Product>? products,
    List<Batch>? batches,
    List<String>? categories,
    List<String>? brands,
    Map<String, CategoryInfo>? categoryInfo,
  }) => InventoryState(
    products: products ?? state.products,
    batches: batches ?? state.batches,
    categories: categories ?? state.categories,
    brands: brands ?? state.brands,
    today: state.today,
    categoryInfo: categoryInfo ?? state.categoryInfo,
  );

  /// Saves a category: a new one, or [from] renamed and changed (its
  /// products and sub-categories follow the new name).
  void saveCategory(String name, CategoryInfo info, {String? from}) {
    final rename = from != null && from != name;
    String swap(String c) => rename && c == from ? name : c;
    state = _with(
      categories: from == null
          ? [...state.categories, name]
          : [for (final c in state.categories) swap(c)],
      products: rename
          ? [
              for (final p in state.products)
                p.categories.contains(from)
                    ? p.copyWith(
                        categories: [for (final c in p.categories) swap(c)],
                      )
                    : p,
            ]
          : null,
      categoryInfo: {
        for (final e in state.categoryInfo.entries)
          if (!rename || e.key != from)
            e.key: e.value.parent == from && rename
                ? CategoryInfo(parent: name, gst: e.value.gst, hsn: e.value.hsn)
                : e.value,
        name: info,
      },
    );
  }

  /// Removes a category no product or sub-category uses.
  bool deleteCategory(String c) {
    if (state.categoryCount(c) > 0 || state.childCategories(c).isNotEmpty) {
      return false;
    }
    state = _with(
      categories: [
        for (final x in state.categories)
          if (x != c) x,
      ],
      categoryInfo: {...state.categoryInfo}..remove(c),
    );
    return true;
  }

  void setArchived(Set<String> ids, bool archived) => state = _with(
    products: [
      for (final p in state.products)
        ids.contains(p.id) ? p.copyWith(archived: archived) : p,
    ],
  );

  void addBrand(String b) {
    if (b.isEmpty || state.brands.contains(b)) return;
    state = _with(brands: [...state.brands, b]);
  }

  void addCategory(String c) {
    if (c.isEmpty || state.categories.contains(c)) return;
    state = _with(categories: [...state.categories, c]);
  }

  /// Saves an edited product in place.
  void update(Product p) => state = _with(
    products: [for (final x in state.products) x.id == p.id ? p : x],
  );

  String nextId() {
    final n = state.products
        .map((p) => int.tryParse(p.id.replaceAll(RegExp(r'\D'), '')) ?? 0)
        .fold(0, (a, b) => a > b ? a : b);
    return 'P-${'${n + 1}'.padLeft(2, '0')}';
  }

  /// Adds a new product first in the list, with its opening stock batch.
  void add(
    Product p, {
    double openingQty = 0,
    double openingRate = 0,
    String? openingExpiry,
    String? openingDate,
  }) {
    state = _with(
      products: [p, ...state.products],
      batches: [
        ...state.batches,
        if (openingQty > 0)
          Batch(
            id: 'O-${p.id}',
            productId: p.id,
            batchNo:
                '${p.code.length > 3 ? p.code.substring(0, 3) : p.code}'
                        '-OPEN'
                    .toUpperCase(),
            expiry: openingExpiry,
            received: openingDate ?? state.today,
            initial: openingQty,
            current: openingQty,
            purchaseRate: openingRate,
          ),
      ],
    );
  }
}

final inventoryStore = NotifierProvider<InventoryStore, InventoryState>(
  InventoryStore.new,
);

/// Billing accounts: id → "Auto Procure · GST Ledger".
final ledgerNamesProvider = Provider<Map<String, String>>((ref) {
  final raw =
      (ref.watch(garageDataProvider).raw['checkout'] as Map?)?['LEDGERS'];
  return {
    for (final l in (raw is List ? raw : const []))
      if (l is Map) '${l['id']}': '${l['name']} · ${l['title']}',
  };
});

/// GRN numbers by id (`GRN-118`).
final grnNumbersProvider = Provider<Map<int, String>>((ref) {
  final raw = (ref.watch(garageDataProvider).raw['returns'] as Map?)?['GRNS'];
  return {
    for (final g in (raw is List ? raw : const []))
      if (g is Map) _i(g['id']): _s(g['no']),
  };
});

DateTime _at(String day, String time) =>
    DateTime.tryParse('${day}T$time') ?? DateTime(2026);

/// The item's movement log, newest first: GRNs and opening stock, bills,
/// customer and supplier returns, and whatever else went into job cards.
List<Movement> movementsOf(
  Product p,
  InventoryState inv, {
  required List<GarageBill> bills,
  required GarageReturns returns,
  required Map<int, String> grnNumbers,
}) {
  final out = <Movement>[];
  final batches = inv.batchesOf(p.id);
  for (final b in batches) {
    out.add(
      b.grnId != null
          ? Movement(
              at: _at(b.received, '10:30'),
              type: MoveType.grn,
              qty: b.initial,
              reference: grnNumbers[b.grnId] ?? 'GRN-${b.grnId}',
              note: 'Batch ${b.batchNo} from ${b.supplier ?? 'supplier'}',
            )
          : Movement(
              at: _at(b.received, '09:00'),
              type: MoveType.opening,
              qty: b.initial,
              reference: 'Opening',
              note: 'Batch ${b.batchNo} carried over',
            ),
    );
  }
  for (final bill in bills.where((x) => !x.draft)) {
    for (final l in bill.lines.where((x) => x.itemId == p.id)) {
      out.add(
        Movement(
          at: bill.at,
          type: MoveType.sold,
          qty: -l.qty,
          reference: bill.no,
          note: l.mechanic.isEmpty ? 'Billed' : 'Billed by ${l.mechanic}',
          billId: bill.id,
        ),
      );
    }
  }
  for (final r in returns.client) {
    final bill = bills.where((x) => x.id == _i(r['invoiceId'])).firstOrNull;
    for (final item in (r['items'] as List? ?? const [])) {
      final i = item as Map;
      final line = bill?.lines
          .where((l) => l.lineId == i['lineId'])
          .firstOrNull;
      if (line?.itemId != p.id) continue;
      // Per part when the return says (an expired batch is written off),
      // else the whole return's choice.
      final restock = (i['restocked'] ?? r['restock']) == true;
      out.add(
        Movement(
          at: _at(_s(r['date']), '16:00'),
          type: restock ? MoveType.customerReturn : MoveType.damaged,
          qty: restock ? _d(i['qty']) : 0,
          reference: _s(r['no']),
          note: restock
              ? 'Restocked · ${_s(r['reason'])}'
              : 'Written off · ${_s(r['reason'])}',
          clientReturnId: _i(r['id']),
        ),
      );
    }
  }
  for (final r in returns.supplier.where((x) => x['status'] != 'CANCELLED')) {
    for (final item in (r['items'] as List? ?? const [])) {
      final i = item as Map;
      final b = inv.batches
          .where(
            (x) => x.grnId == _i(r['grnId']) && x.batchNo == _s(i['batchNo']),
          )
          .firstOrNull;
      if (b?.productId != p.id) continue;
      out.add(
        Movement(
          at: _at(_s(r['date']), '12:00'),
          type: MoveType.supplierReturn,
          qty: -_d(i['qty']),
          reference: _s(r['no']),
          note: _s(r['reason']),
          supplierReturnId: _i(r['id']),
        ),
      );
    }
  }
  // Whatever the above doesn't explain went into job cards on the floor.
  final net = out.fold(0.0, (s, m) => s + m.qty);
  final gap = _r2(net - inv.stockOf(p).qty);
  if (gap > 0) {
    out.add(
      Movement(
        at: _at('2026-12-04', '18:30'),
        type: MoveType.usedInJob,
        qty: -gap,
        reference: 'Job cards',
        note: 'Consumed on the workshop floor',
      ),
    );
  }
  out.sort((a, b) => b.at.compareTo(a.at));
  return out;
}
