import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/checkout/checkout_store.dart'
    show CartItem, CheckoutState, DiscountType, ItemType;
import '../../features/invoices/invoice_view_store.dart';
import '../../features/invoices/invoices_api.dart';
import '../../features/invoices/invoices_store.dart';
import '../../features/invoices/receipt_view_store.dart';
import '../data/garage_data.dart';
import '../checkout/garage_checkout.dart' show labourItemBase;
import '../data/garage_stores.dart';
import '../inventory/inventory_data.dart' show inventoryStore;
import '../payments/garage_payments.dart' show laterBillPayments, payModeOf, paymentsStore;
import '../returns/garage_returns.dart' show garageReturnsStore;
import '../data/garage_api.dart' show garageApiProvider;
import 'bill_edit.dart' show billHistoryStore, editBlockOf;
import 'bills_api.dart';
import 'garage_pdf.dart' show garageInvoicePdfUrl, garageReceiptPdfUrl;
import '../services/services_data.dart';

// The workshop's invoices (`CHECKOUTS` in `checkout.ts`), plus the bills
// made in Checkout on this phone, shaped for the app's Invoices screens:
// list rows, receipts and the invoice view. Kept on the phone until the
// GarageRunner backend is in.

double _r2(num x) => (x * 100).roundToDouble() / 100;

/// The two billing entities (`LEDGERS`): 1 = GST, 2 = non-GST.
const _ledgerIds = {'gst': 1, 'exempt': 2};

/// Units of a billed part that came off one stock batch.
class BillBatch {
  const BillBatch(this.batchId, this.batchNo, this.qty);
  final String batchId;
  final String batchNo;
  final double qty;
}

/// One billed line. [rate] and [mrp] include GST, as the app's checkout
/// and invoice view count them.
class BillLine {
  const BillLine({
    required this.name,
    required this.product,
    required this.ledger,
    required this.qty,
    required this.rate,
    this.mrp,
    this.discount = 0,
    this.pct = false,
    this.gst = 0,
    this.hsn = '',
    this.mechanic = '',
    this.lineId = '',
    this.itemId = '',
    this.batches = const [],
  });

  /// The stock batches a generated bill's part came off (none on drafts,
  /// labour and older bills).
  final List<BillBatch> batches;

  /// The line's id on the bill (`ln-4`) and its catalog item (`P-02`),
  /// which returns refer to.
  final String lineId;
  final String itemId;

  final String name;
  final bool product;
  final int ledger;
  final double qty;
  final double rate;
  final double? mrp;
  final double discount;
  final bool pct;
  final double gst;
  final String hsn;
  final String mechanic;

  double get gross => qty * rate;
  double get discountAmount =>
      math.min(gross, pct ? gross * discount / 100 : discount);
  double get total => _r2(gross - discountAmount);
}

class BillPayment {
  const BillPayment(
    this.mode,
    this.amount, {
    this.ledger,
    this.at,
    this.receiptNo,
    this.reference = '',
    this.note = '',
    this.fromAdvance = '',
  });
  final String mode;
  final double amount;

  /// The ledger it settled; null on older bills (filled in ledger order).
  final int? ledger;

  /// Paid after the bill was saved (Payments → Record Payment); otherwise
  /// with the bill.
  final DateTime? at;
  final String? receiptNo;
  final String reference;
  final String note;

  /// The advance it came from (`ADV-0003`), when set against the bill.
  final String fromAdvance;
}

/// One ledger's share of a bill (`ledgerSettlement`).
class LedgerShare {
  const LedgerShare({
    required this.id,
    required this.total,
    required this.discount,
    required this.due,
    required this.paid,
  });

  final int id;
  final double total;
  final double discount;
  final double due;
  final double paid;

  double get afterDiscount => _r2(total - discount);

  /// Still owed on this ledger (left due plus anything unpaid).
  double get balance => math.max(0, _r2(afterDiscount - paid));
}

/// An invoice (`Checkout`): who, what and how it was paid.
class GarageBill {
  const GarageBill({
    required this.id,
    required this.no,
    required this.at,
    required this.lines,
    this.channel = 'Walk-in',
    this.customerId,
    this.vehicleId,
    this.customerName = '',
    this.customerPhone = '',
    this.vehicleName = '',
    this.vehiclePlate = '',
    this.vehicleType = '',
    this.overallDiscount = 0,
    this.due = 0,
    this.payments = const [],
    this.draft = false,
    this.notes = '',
    this.nullified,
  });

  final int id;
  final String no;
  final DateTime at;
  final String channel;
  final int? customerId;
  final int? vehicleId;
  final String customerName;
  final String customerPhone;
  final String vehicleName;
  final String vehiclePlate;
  final String vehicleType;
  final List<BillLine> lines;
  final double overallDiscount;

  /// Left on the customer's account.
  final double due;
  final List<BillPayment> payments;
  final bool draft;
  final String notes;

  /// Set once nullified: kept on file, read-only, owing nothing.
  final BillNullified? nullified;

  /// This bill with [extra] paid on it; what is paid beyond the amount to
  /// pay comes off the part left as due.
  GarageBill withPayments(List<BillPayment> extra, {BillNullified? nullified}) {
    final more = extra.fold(0.0, (a, p) => a + p.amount);
    final toPay = math.max(0, _r2(grand - due - paid));
    return GarageBill(
      id: id,
      no: no,
      at: at,
      lines: lines,
      channel: channel,
      customerId: customerId,
      vehicleId: vehicleId,
      customerName: customerName,
      customerPhone: customerPhone,
      vehicleName: vehicleName,
      vehiclePlate: vehiclePlate,
      vehicleType: vehicleType,
      overallDiscount: overallDiscount,
      due: math.max(0, _r2(due - math.max(0, more - toPay))),
      payments: [...payments, ...extra],
      draft: draft,
      notes: notes,
      nullified: nullified ?? this.nullified,
    );
  }

  double get subtotal => _r2(lines.fold(0.0, (a, l) => a + l.total));
  double get grand => math.max(0, _r2(subtotal - overallDiscount));
  double get paid => _r2(payments.fold(0.0, (a, p) => a + p.amount));
  double get balance =>
      draft || nullified != null ? 0 : math.max(0, _r2(grand - paid));

  String get status => draft
      ? 'Draft'
      : nullified != null
      ? 'Nullified'
      : balance > 0.5
      ? (paid > 0 ? 'Partially Paid' : 'Due')
      : 'Paid';

  /// The discount and due split over the ledgers by their totals, and the
  /// payments put on theirs (older ones fill the ledgers in order).
  List<LedgerShare> get shares {
    final ids = _ledgerIds.values.toList();
    final totals = {
      for (final id in ids)
        id: _r2(
          lines.where((l) => l.ledger == id).fold(0.0, (a, l) => a + l.total),
        ),
    };
    final sum = subtotal;
    double part(double amount, double of, double base) =>
        base <= 0 ? 0 : _r2(amount * of / base);
    final discount = {
      for (final id in ids) id: part(overallDiscount, totals[id]!, sum),
    };
    final after = {for (final id in ids) id: totals[id]! - discount[id]!};
    final afterSum = after.values.fold(0.0, (a, b) => a + b);
    final dues = {for (final id in ids) id: part(due, after[id]!, afterSum)};
    final paid = {for (final id in ids) id: 0.0};
    for (final p in payments.where((p) => p.ledger != null)) {
      paid[p.ledger!] = _r2((paid[p.ledger!] ?? 0) + p.amount);
    }
    var loose = payments
        .where((p) => p.ledger == null)
        .fold(0.0, (a, p) => a + p.amount);
    for (final id in ids) {
      final take = math.min(
        loose,
        math.max(0.0, after[id]! - dues[id]! - paid[id]!),
      );
      paid[id] = _r2(paid[id]! + take);
      loose = _r2(loose - take);
    }
    if (loose > 0) paid[ids.first] = _r2(paid[ids.first]! + loose);
    return [
      for (final id in ids)
        LedgerShare(
          id: id,
          total: totals[id]!,
          discount: discount[id]!,
          due: dues[id]!,
          paid: paid[id]!,
        ),
    ];
  }
}

/// The sample checkouts, read once from the dashboard data.
List<GarageBill> _sampleBills(GarageData data, CustomersState people) {
  final raw = (data.raw['checkout'] as Map?)?['CHECKOUTS'] as List? ?? const [];
  double d(Object? x) => (x as num?)?.toDouble() ?? 0;
  return [
    for (final c in raw.cast<Map>())
      () {
        final customer = people.customer(
          (c['customerId'] as num?)?.toInt() ?? -1,
        );
        final vehicle = people.vehicles
            .where((v) => v.id == (c['vehicleId'] as num?)?.toInt())
            .firstOrNull;
        final lines = [
          for (final l in (c['lines'] as List? ?? const []).cast<Map>())
            if ('${l['itemId'] ?? ''}'.isNotEmpty)
              () {
                final g = 1 + d(l['gst']) / 100;
                final pct = l['discountType'] == 'pct';
                return BillLine(
                  name: '${l['name']}',
                  product: l['kind'] == 'part',
                  ledger: _ledgerIds['${l['ledger']}'] ?? 1,
                  qty: d(l['qty']),
                  rate: _r2(d(l['rate']) * g),
                  mrp: _r2(d(l['mrp']) * g),
                  discount: pct ? d(l['discount']) : _r2(d(l['discount']) * g),
                  pct: pct,
                  gst: d(l['gst']),
                  mechanic: '${l['mechanic'] ?? ''}',
                  lineId: '${l['id'] ?? ''}',
                  itemId: '${l['itemId'] ?? ''}',
                  batches: [
                    for (final b
                        in (l['batches'] as List? ?? const []).cast<Map>())
                      BillBatch(
                        '${b['batchId']}',
                        '${b['batchNo']}',
                        d(b['qty']),
                      ),
                  ],
                );
              }(),
        ];
        final subtotal = lines.fold(0.0, (a, l) => a + l.total);
        final discount = c['overallDiscountType'] == 'pct'
            ? _r2(subtotal * d(c['overallDiscount']) / 100)
            : d(c['overallDiscount']);
        final day = DateTime.tryParse('${c['date']}T${c['time'] ?? '10:00'}');
        return GarageBill(
          id: (c['id'] as num).toInt(),
          no: '${c['no']}',
          at: day ?? DateTime.now(),
          channel: '${c['channel'] ?? 'Walk-in'}',
          customerId: customer?.id,
          vehicleId: vehicle?.id,
          customerName: customer?.name ?? '${c['customerName'] ?? ''}',
          customerPhone: customer?.phone ?? '',
          vehicleName: vehicle?.name ?? '${c['vehicleLabel'] ?? ''}',
          vehiclePlate: vehicle == null ? '' : formatPlate(vehicle.plate),
          vehicleType: vehicle?.type ?? '',
          lines: lines,
          overallDiscount: discount,
          due: d(c['due']),
          payments: [
            for (final p in (c['payments'] as List? ?? const []).cast<Map>())
              if (d(p['amount']) > 0)
                BillPayment(
                  '${p['mode']}',
                  d(p['amount']),
                  ledger: _ledgerIds['${p['ledger']}'],
                ),
          ],
          draft: c['draft'] == true,
        );
      }(),
  ];
}

/// Bills made on the phone, newest first.
class GarageBillsStore extends Notifier<List<GarageBill>> {
  @override
  List<GarageBill> build() => const [];

  /// `CO-<n>` after the highest number on file.
  int get nextId {
    final sample =
        (ref.read(garageDataProvider).raw['checkout'] as Map?)?['CHECKOUTS']
            as List? ??
        const [];
    final ids = [
      for (final c in sample.cast<Map>()) (c['id'] as num?)?.toInt() ?? 0,
      for (final b in state) b.id,
    ];
    return ids.isEmpty ? 1001 : ids.reduce(math.max) + 1;
  }

  /// Saves a bill generated (or saved as a draft) in Checkout on the
  /// server, for the job card it was opened from; its number.
  Future<String> recordOnServer(CheckoutState s, {required bool draft}) => ref
      .read(billsServer)
      .createBill(
        billFrom(s, draft: draft, id: 0, no: '', stock: false),
        draft: draft,
        jobCard: ref.read(checkoutJobCard),
      );

  /// The server's billing records in a real session; null on sample data.
  ServerBilling? get _server => ref.read(garageApiProvider) == null
      ? null
      : ref.read(serverBillingProvider).value;

  /// Keeps a bill generated (or saved as a draft) in Checkout; its number.
  String record(CheckoutState s, {required bool draft}) {
    final id = nextId;
    final bill = billFrom(s, draft: draft, id: id, no: 'CO-$id');
    state = [bill, ...state];
    return bill.no;
  }

  /// The bill checkout form [s] makes. A generated bill (or workshop use)
  /// takes its parts out of stock now, and each line keeps the batches
  /// they came off. Drafts take nothing.
  GarageBill billFrom(
    CheckoutState s, {
    required bool draft,
    required int id,
    required String no,
    DateTime? at,
    // False when the server takes the stock (a real session)
    bool stock = true,
  }) {
    final people = ref.read(customersStore);
    final customer = people.customer(int.tryParse(s.customer?.id ?? '') ?? -1);
    final vehicle = s.petId == null
        ? null
        : people.vehicles.where((v) => v.id == s.petId).firstOrNull;
    final modes = {for (final m in s.paymentModes) m.id: m.label};
    final calcs = s.isClinic ? const [] : s.calcs;
    final taken = draft || !stock ? const <List<BillBatch>>[] : takeStock(s);
    at ??= DateTime.now();
    return GarageBill(
      id: id,
      no: no,
      at: at,
      channel: s.isClinic ? 'Workshop Use' : s.channel,
      customerId: customer?.id,
      vehicleId: vehicle?.id,
      customerName: customer?.name ?? '',
      customerPhone: customer?.phone ?? '',
      vehicleName: vehicle?.name ?? '',
      vehiclePlate: vehicle == null ? '' : formatPlate(vehicle.plate),
      vehicleType: vehicle?.type ?? '',
      notes: s.notes,
      draft: draft,
      lines: linesOf(s, taken),
      overallDiscount: _r2(calcs.fold(0.0, (a, c) => a + c.discountShare)),
      due: _r2(calcs.fold(0.0, (a, c) => a + c.due)),
      payments: draft
          ? const []
          : [
              for (final c in calcs) ...[
                if (c.advance > 0)
                  BillPayment('Advance', c.advance, ledger: c.ledger.id),
                if (c.total - c.due - c.advance > 0.004)
                  // Several modes: each its own amount; one: all of it.
                  if (s.sharesOf(c) case final shares when shares.length > 1)
                    for (final e in shares.entries)
                      if (e.value > 0.004)
                        BillPayment(
                          modes[e.key] ?? 'Cash',
                          _r2(e.value),
                          ledger: c.ledger.id,
                        )
                      else
                        BillPayment(
                          modes[s.paymentModeByLedger[c.ledger.id]] ?? 'Cash',
                          _r2(c.total - c.due - c.advance),
                          ledger: c.ledger.id,
                        ),
              ],
            ],
    );
  }

  /// The checkout form's items as bill lines; [taken] are the batches
  /// each part line came off.
  List<BillLine> linesOf(CheckoutState s, List<List<BillBatch>> taken) {
    final staff = {for (final x in s.staff) x.id: x.name};
    return [
      for (final (n, i) in s.items.indexed)
        BillLine(
          lineId: 'ln-${n + 1}',
          itemId: _itemKey(i),
          batches: taken.elementAtOrNull(n) ?? const [],
          name: i.name,
          product: i.type == ItemType.product,
          ledger: i.ledgerId,
          // Parts sold by the pack are kept in pieces, as stock is.
          qty: _units(i),
          rate: _units(i) == 0 ? i.rate : i.gross / _units(i),
          mrp: i.mrp,
          discount: i.discount,
          pct: i.discountType == DiscountType.percentage,
          gst: i.gst,
          hsn: i.hsn,
          mechanic: staff[i.staffId] ?? '',
        ),
    ];
  }

  /// The bill as kept (a phone bill, else the sample), without payments
  /// recorded later from Payments.
  GarageBill? saved(int id) =>
      _server?.bills.where((b) => b.id == id).firstOrNull ??
      state.where((b) => b.id == id).firstOrNull ??
      _sampleBills(
        ref.read(garageDataProvider),
        ref.read(customersStore),
      ).where((b) => b.id == id).firstOrNull;

  /// Puts [bill] in place of the one with its id; a sample bill is kept on
  /// the phone from now on.
  void replace(GarageBill bill) {
    if (state.any((b) => b.id == bill.id)) {
      state = [for (final b in state) b.id == bill.id ? bill : b];
    } else {
      ref.read(_discardedSamples.notifier).add(bill.id);
      state = [bill, ...state];
    }
  }

  /// The catalog id a checkout line came from: the product (`P-07`) or
  /// the labour item (`L-02`).
  String _itemKey(CartItem i) {
    if (_server case final server?) {
      return server.catalogIdOf(i.itemId) ?? '';
    }
    if (i.type == ItemType.product) {
      return ref.read(inventoryStore).productOfItem(i.itemId)?.id ?? '';
    }
    final raw = ref.read(servicesStore);
    final at = (i.itemId ?? 0) - labourItemBase;
    return at >= 0 && at < raw.length ? '${raw[at]['id']}' : '';
  }

  static double _units(CartItem i) =>
      i.byPack ? _r2(i.qty * i.unitsPerPack) : i.qty;

  /// Takes each part line out of stock: the batch picked in checkout
  /// first, then earliest expiry first. What came off where, per line.
  List<List<BillBatch>> takeStock(CheckoutState s) {
    final inv = ref.read(inventoryStore.notifier);
    return [
      for (final i in s.items)
        () {
          final now = ref.read(inventoryStore);
          final p = i.type == ItemType.product
              ? now.productOfItem(i.itemId)
              : null;
          if (p == null || _units(i) <= 0) return const <BillBatch>[];
          return [
            for (final t in inv.take(
              p.id,
              _units(i),
              from: now.batchOfKey(i.batchId)?.id,
            ))
              BillBatch(t.batch.id, t.batch.batchNo, t.qty),
          ];
        }(),
    ];
  }

  /// "Discard Draft" on a bill made here.
  void discard(int id) => state = [
    for (final b in state)
      if (b.id != id) b,
  ];
}

final garageBillsStore = NotifierProvider<GarageBillsStore, List<GarageBill>>(
  GarageBillsStore.new,
);

/// Discarded sample drafts (the samples themselves never change).
final _discardedSamples = NotifierProvider<_Discarded, Set<int>>(
  _Discarded.new,
);

class _Discarded extends Notifier<Set<int>> {
  @override
  Set<int> build() => const {};
  void add(int id) => state = {...state, id};
}

/// Why and when a bill was nullified, and the refund made for it.
class BillNullified {
  const BillNullified(this.reason, this.at, {this.refundNo});
  final String reason;
  final DateTime at;
  final String? refundNo;
}

/// Nullified bills, by id (samples and bills made here alike).
final garageNullifiedStore =
    NotifierProvider<_NullifiedBills, Map<int, BillNullified>>(
      _NullifiedBills.new,
    );

class _NullifiedBills extends Notifier<Map<int, BillNullified>> {
  @override
  Map<int, BillNullified> build() => const {};
  void add(int id, BillNullified n) => state = {...state, id: n};
}

/// Every invoice on file, newest first.
final garageBillsProvider = Provider<List<GarageBill>>((ref) {
  // A real session: the server's bills (none while they load)
  if (ref.watch(garageApiProvider) != null) {
    return ref.watch(serverBillingProvider).value?.bills ?? const [];
  }
  final gone = ref.watch(_discardedSamples);
  final voided = ref.watch(garageNullifiedStore);
  // Money received after a bill was saved (Payments → Record Payment).
  final later = ref.watch(laterBillPayments);
  final all = [
    for (final b in [
      ...ref.watch(garageBillsStore),
      for (final b in _sampleBills(
        ref.watch(garageDataProvider),
        ref.watch(customersStore),
      ))
        if (!gone.contains(b.id)) b,
    ])
      b.withPayments(later[b.id] ?? const [], nullified: voided[b.id]),
  ]..sort((a, b) => b.at.compareTo(a.at));
  return all;
});

// ── For the Invoices screens ─────────────────────────────

InvoiceRow invoiceRowOf(GarageBill b, {bool canEdit = false}) => InvoiceRow(
  id: b.id,
  number: b.no,
  status: b.status,
  rawStatus: b.draft
      ? 'Draft'
      : b.nullified != null
      ? 'Nullified'
      : 'Generated',
  amount: b.grand,
  customerName: b.customerName,
  customerPhone: b.customerPhone,
  petName: b.vehicleName,
  petBreed: b.vehiclePlate,
  petType: b.vehicleType,
  appointmentDate: b.at,
  createdAt: b.at,
  paymentModes: {for (final p in b.payments) p.mode}.join(', '),
  paid: b.paid,
  due: b.balance,
  canEdit: canEdit,
  canDelete: b.draft,
  canNullify: !b.draft && b.nullified == null,
  // Money can be taken against a customer's bill that still owes.
  canReceivePayment: !b.draft && b.customerId != null && b.balance > 0.5,
);

/// One receipt per payment on a bill, newest first.
List<ReceiptRow> receiptRowsOf(List<GarageBill> bills) {
  var n = 5000;
  final rows = <ReceiptRow>[];
  final oldest = [...bills.where((b) => !b.draft)]
    ..sort((a, b) => a.at.compareTo(b.at));
  for (final b in oldest) {
    for (final (i, p) in b.payments.indexed) {
      // Money given back on an edited bill isn't a receipt.
      if (p.amount <= 0) continue;
      rows.add(
        ReceiptRow(
          id: ++n,
          number: billReceiptNo(b, i),
          amount: p.amount,
          kind: 'Invoice',
          date: p.at ?? b.at,
          clientName: b.customerName,
          invoices: '#${b.no}',
          method: p.fromAdvance.isNotEmpty ? 'Advance' : p.mode,
          voided: b.nullified != null,
          receivedIn: switch (p.fromAdvance.isNotEmpty ? 'Advance' : p.mode) {
            'UPI' => 'UPI · HDFC Bank',
            'Cash' => 'Cash drawer',
            'Card' => 'Card POS',
            'Advance' => 'Customer advance',
            _ => 'HDFC Bank',
          },
        ),
      );
    }
  }
  rows.sort((a, b) => b.date!.compareTo(a.date!));
  return rows;
}

/// A bill payment's receipt number: its own, else `RC-1045` (`-2` and on
/// when the bill was paid in parts), as the dashboard numbers them.
String billReceiptNo(GarageBill b, int index) =>
    b.payments[index].receiptNo ??
    'RC-${b.id}${b.payments.length > 1 ? '-${index + 1}' : ''}';

InvoiceView invoiceViewOf(
  GarageBill b,
  Map<int, (String, bool)> ledgers, {
  String email = '',
  String? blocked,
  bool edited = false,
}) {
  final shares = b.shares;
  return InvoiceView(
    id: b.id,
    number: b.no,
    status: b.draft
        ? 'Draft'
        : b.nullified != null
        ? 'Nullified'
        : 'Generated',
    statusLabel: b.status,
    nullified: b.nullified != null,
    readOnly: b.nullified != null,
    nullifyReason: b.nullified?.reason ?? '',
    clientName: b.customerName,
    clientPhone: b.customerPhone,
    petName: b.vehicleName,
    petBreed: b.vehiclePlate,
    petSpecies: b.vehicleType,
    channel: b.channel,
    issueDate: b.at,
    createdAt: b.at,
    notes: b.notes,
    flowCanEdit: blocked == null && b.nullified == null,
    editNote: blocked ?? '',
    hasEditHistory: edited,
    clientEmail: email,
    // Made on the phone (see garage_pdf.dart); Share to Client opens.
    pdf: garageInvoicePdfUrl(b.id),
    entityPdfs: {
      for (final s in shares)
        if (s.total > 0) s.id: garageInvoicePdfUrl(b.id, s.id),
    },
    shareable: !b.draft && b.customerId != null,
    entities: [
      for (final s in shares)
        if (s.total > 0)
          InvoiceEntity(
            id: s.id,
            invoiceId: s.id,
            name: ledgers[s.id]?.$1 ?? 'Ledger ${s.id}',
            isGst: ledgers[s.id]?.$2 ?? s.id == 1,
            number: b.no,
            balanceDue: b.draft ? 0 : s.balance,
            discountTotal: _r2(
              s.discount +
                  b.lines
                      .where((l) => l.ledger == s.id)
                      .fold(0.0, (a, l) => a + l.discountAmount),
            ),
          ),
    ],
    lines: [
      for (final l in b.lines)
        InvoiceLine(
          name: l.name,
          isProduct: l.product,
          entityId: l.ledger,
          qty: l.qty,
          rate: l.rate,
          mrp: l.mrp,
          discount: l.discount,
          discountType: l.pct ? DiscountType.percentage : DiscountType.fixed,
          gst: l.gst,
          hsn: l.hsn,
          unit: l.product ? 'pc' : 'job',
        ),
    ],
    payments: [
      for (final (i, p) in b.payments.indexed)
        InvoicePayment(
          id: b.id * 10 + i,
          label: p.mode,
          amount: p.amount,
          entityIds: {p.ledger ?? shares.first.id},
          date: b.at,
        ),
    ],
  );
}

/// The Invoices screens' seed: the list, receipts and each invoice.
final garageInvoicesSeed = Provider<InvoicesSeed>((ref) {
  final bills = ref.watch(garageBillsProvider);
  final returns = ref.watch(garageReturnsStore);
  return InvoicesSeed(
    invoices: [
      for (final b in bills)
        invoiceRowOf(b, canEdit: editBlockOf(b, returns) == null),
    ],
    receipts: receiptRowsOf(bills),
    discard: (id) {
      if (ref.read(garageApiProvider) != null) {
        final b = ref.read(garageBillsProvider).where((b) => b.id == id);
        if (b.isNotEmpty) ref.read(billsServer).discardDraft(b.first.no);
        return;
      }
      if (ref.read(garageBillsStore).any((b) => b.id == id)) {
        ref.read(garageBillsStore.notifier).discard(id);
      } else {
        ref.read(_discardedSamples.notifier).add(id);
      }
    },
    nullifyPreview: (id) => nullifyPreviewOf(
      ref.read(garageBillsProvider).firstWhere((b) => b.id == id),
      names: _ledgerNames(ref),
    ),
    nullify:
        (id, {required remarks, disposition, refund, reference = ''}) async {
          if (ref.read(garageApiProvider) != null) {
            final b = ref.read(garageBillsProvider).where((b) => b.id == id);
            if (b.isEmpty) return 'Invoice not found.';
            try {
              await ref
                  .read(billsServer)
                  .nullify(
                    b.first.no,
                    reason: remarks,
                    refundMode: disposition == 'CASH_REFUND'
                        ? payModeOf(refund?.split(':').last ?? 'Cash')
                        : null,
                    reference: reference,
                  );
              return null;
            } on Object catch (e) {
              return apiError(e);
            }
          }
          final b = ref
              .read(garageBillsProvider)
              .where((b) => b.id == id)
              .firstOrNull;
          if (b == null) return 'Invoice not found.';
          if (b.nullified != null) return 'This invoice is already nullified.';
          final p = nullifyPreviewOf(b);
          final pay = ref.read(paymentsStore.notifier);
          for (final x in b.payments.where((x) => x.fromAdvance.isNotEmpty)) {
            pay.restoreAdvance(x.fromAdvance, x.amount);
          }
          String? refundNo;
          if (disposition == 'CASH_REFUND' && p.paymentsToSettle > 0) {
            refundNo = pay
                .recordRefund(
                  customerId: b.customerId,
                  amount: p.paymentsToSettle,
                  reason: 'Invoice ${b.no} nullified: $remarks',
                  mode: refund?.split(':').last ?? 'Cash',
                  ledger: b.payments.firstOrNull?.ledger ?? 1,
                  against: b.no,
                )
                .no;
          }
          ref
              .read(garageNullifiedStore.notifier)
              .add(
                id,
                BillNullified(remarks, DateTime.now(), refundNo: refundNo),
              );
          return null;
        },
  );
});

final garageInvoiceViewSeed = Provider<InvoiceView? Function(int id)>((ref) {
  final bills = ref.watch(garageBillsProvider);
  final raw =
      (ref.watch(garageDataProvider).raw['checkout'] as Map?)?['LEDGERS']
          as List? ??
      const [];
  final ledgers = {
    for (final l in raw.cast<Map>())
      ?_ledgerIds['${l['id']}']: ('${l['name']}', l['gst'] == true),
  };
  final people = ref.watch(customersStore);
  final returns = ref.watch(garageReturnsStore);
  final history = ref.watch(billHistoryStore);
  return (id) {
    final b = bills.where((b) => b.id == id).firstOrNull;
    if (b == null) return null;
    final c = b.customerId == null ? null : people.customer(b.customerId!);
    return invoiceViewOf(
      b,
      ledgers,
      email: c?.email ?? '',
      blocked: editBlockOf(b, returns),
      edited: history[id]?.isNotEmpty ?? false,
    );
  };
});

/// Each receipt, by its key: who paid, how, and the invoice it settled.
final garageReceiptViewSeed = Provider<ReceiptView? Function(ReceiptKey)>((
  ref,
) {
  final bills = ref.watch(garageBillsProvider);
  final people = ref.watch(customersStore);
  final rows = receiptRowsOf(bills);
  final raw =
      (ref.watch(garageDataProvider).raw['checkout'] as Map?)?['LEDGERS']
          as List? ??
      const [];
  final names = {
    for (final l in raw.cast<Map>()) ?_ledgerIds['${l['id']}']: '${l['name']}',
  };
  return (key) {
    final row = rows.where((r) => r.id == key.id).firstOrNull;
    if (row == null) return null;
    final bill = bills.where((b) => '#${b.no}' == row.invoices).firstOrNull;
    final pay = bill?.payments
        .where(
          (p) => p.mode == row.method && (p.amount - row.amount).abs() < 0.01,
        )
        .firstOrNull;
    final customer = bill?.customerId == null
        ? null
        : people.customer(bill!.customerId!);
    ShareOption reach(String to, String missing) => to.isEmpty
        ? ShareOption(available: false, reason: missing)
        : ShareOption(available: true, recipient: to);
    final phone = bill?.customerPhone ?? '';
    return ReceiptView(
      row: row,
      pdf: garageReceiptPdfUrl(row.id),
      sharing: {
        ShareChannel.sms: reach(phone, 'No phone number'),
        ShareChannel.whatsApp: reach(phone, 'No phone number'),
        ShareChannel.email: reach(customer?.email ?? '', 'No email address'),
      },
      // The bill's vehicle, in the visit card's pet place.
      showPets: bill?.vehicleId != null,
      pets: [
        if (bill?.vehicleId case final id?)
          ReceiptPet(
            id: id,
            name: bill!.vehicleName,
            species: bill.vehicleType,
            breed: bill.vehiclePlate,
          ),
      ],
      clientId: bill?.customerId,
      clientPhone: phone,
      invoiceId: bill?.id,
      generatedOn: row.date,
      allocations: [
        ReceiptAllocation(
          number: bill?.no ?? row.invoices.replaceAll('#', ''),
          amount: row.amount,
          invoiceId: bill?.id,
          entity: names[pay?.ledger ?? 1] ?? '',
        ),
      ],
    );
  };
});

/// What nullifying [b] settles: the money paid on it (not from an advance),
/// the due it clears, the advance used on it, and its share per ledger.
NullifyPreview nullifyPreviewOf(
  GarageBill b, {
  Map<int, String> names = const {},
}) {
  double sum(Iterable<BillPayment> ps) =>
      _r2(ps.fold(0.0, (a, p) => a + math.max(0, p.amount)));
  return NullifyPreview(
    invoiceNumber: b.no,
    paymentsToSettle: sum(b.payments.where((p) => p.fromAdvance.isEmpty)),
    dueToClear: b.balance,
    advanceToRestore: sum(b.payments.where((p) => p.fromAdvance.isNotEmpty)),
    entities: [
      for (final s in b.shares)
        if (s.total > 0)
          (
            '${b.no} · ${names[s.id] ?? 'Ledger ${s.id}'}',
            _r2(s.total - s.discount),
          ),
    ],
    receipts: [
      for (final (i, p) in b.payments.indexed)
        if (p.amount > 0) billReceiptNo(b, i),
    ],
    canCreateAdvance: false,
    refundOptions: const [
      ('mode:Cash', 'Cash'),
      ('mode:UPI', 'UPI'),
      ('mode:Card', 'Card'),
      ('mode:Bank Transfer', 'Bank'),
    ],
    fingerprint: '',
  );
}

Map<int, String> _ledgerNames(Ref ref) {
  final raw =
      (ref.read(garageDataProvider).raw['checkout'] as Map?)?['LEDGERS']
          as List? ??
      const [];
  return {
    for (final l in raw.cast<Map>()) ?_ledgerIds['${l['id']}']: '${l['name']}',
  };
}
