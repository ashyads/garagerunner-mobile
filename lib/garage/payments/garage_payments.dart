import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/garage_api.dart' show garageApiProvider;
import '../data/garage_data.dart';
import '../data/garage_stores.dart';
import '../invoices/bills_api.dart' show serverBillingProvider;
import '../invoices/garage_invoices.dart';
import '../returns/garage_returns.dart';

/// Payments (`payments.ts` on the dashboard): every rupee received, at
/// checkout or later against an unpaid bill; advances held for customers;
/// refunds paid out; customer dues by age; and the day's cash closing.
/// Kept on the phone until the GarageRunner backend is in.

double _r2(num x) => (x * 100).roundToDouble() / 100;
double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
DateTime _at(Object? date, [Object? time]) =>
    DateTime.tryParse('$date${time == null ? '' : 'T$time'}') ?? DateTime.now();
DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
List<Map> _maps(Object? v) => [
  for (final e in (v is List ? v : const []))
    if (e is Map) e,
];

/// UPI, Cash, Card, Bank (`PAY_MODES`).
const payModes = ['UPI', 'Cash', 'Card', 'Bank'];

/// A bill's mode as Payments groups it ("Bank Transfer" is "Bank").
String payModeOf(String mode) => mode == 'Bank Transfer' ? 'Bank' : mode;

/// Money paid before the work, held for the customer's next bills.
class Advance {
  const Advance({
    required this.id,
    required this.no,
    required this.at,
    required this.customerId,
    required this.mode,
    required this.amount,
    this.ledger = 1,
    this.used = 0,
    this.refunded = 0,
    this.reference = '',
    this.note = '',
  });

  final int id;
  final String no;
  final DateTime at;
  final int customerId;
  final String mode;
  final int ledger;
  final double amount;

  /// Already set against bills.
  final double used;

  /// Paid back to the customer.
  final double refunded;
  final String reference;
  final String note;

  double get left => _r2(amount - used - refunded);

  Advance copyWith({double? used, double? refunded}) => Advance(
    id: id,
    no: no,
    at: at,
    customerId: customerId,
    mode: mode,
    ledger: ledger,
    amount: amount,
    used: used ?? this.used,
    refunded: refunded ?? this.refunded,
    reference: reference,
    note: note,
  );
}

/// Money paid back from Payments (an advance, an overcharge). Refunds on
/// sales returns come from Returns.
class Refund {
  const Refund({
    required this.id,
    required this.no,
    required this.at,
    required this.customerId,
    required this.mode,
    required this.amount,
    required this.reason,
    this.ledger = 1,
    this.against = '',
    this.reference = '',
  });

  final int id;
  final String no;
  final DateTime at;
  final int? customerId;
  final String mode;
  final int ledger;
  final double amount;
  final String reason;
  final String against;
  final String reference;
}

/// Cash taken from the drawer for small expenses.
class CashOut {
  const CashOut({
    required this.id,
    required this.at,
    required this.amount,
    required this.purpose,
  });

  final int id;
  final DateTime at;
  final double amount;
  final String purpose;
}

/// A counted and closed day.
class DayClosing {
  const DayClosing({
    required this.day,
    required this.opening,
    required this.cashIn,
    required this.cashOut,
    required this.expected,
    required this.counted,
    required this.deposited,
    required this.closedBy,
    required this.closedAt,
    this.note = '',
  });

  final DateTime day;
  final double opening;
  final double cashIn;
  final double cashOut;
  final double expected;
  final double counted;

  /// Taken to the bank or the owner; the rest opens the next day.
  final double deposited;
  final String closedBy;
  final DateTime closedAt;
  final String note;

  double get difference => _r2(counted - expected);
}

/// Everything Payments keeps besides the bills.
class PaymentsBook {
  const PaymentsBook({
    this.later = const {},
    this.advances = const [],
    this.refunds = const [],
    this.cashOuts = const [],
    this.closings = const [],
    this.receiptSeq = 41,
  });

  /// Payments made after a bill was saved, by bill id.
  final Map<int, List<BillPayment>> later;
  final List<Advance> advances;
  final List<Refund> refunds;
  final List<CashOut> cashOuts;
  final List<DayClosing> closings;
  final int receiptSeq;

  PaymentsBook copyWith({
    Map<int, List<BillPayment>>? later,
    List<Advance>? advances,
    List<Refund>? refunds,
    List<CashOut>? cashOuts,
    List<DayClosing>? closings,
    int? receiptSeq,
  }) => PaymentsBook(
    later: later ?? this.later,
    advances: advances ?? this.advances,
    refunds: refunds ?? this.refunds,
    cashOuts: cashOuts ?? this.cashOuts,
    closings: closings ?? this.closings,
    receiptSeq: receiptSeq ?? this.receiptSeq,
  );

  /// What a customer has left on their advances.
  double advanceOf(int customerId) => _r2(
    advances
        .where((a) => a.customerId == customerId)
        .fold(0.0, (s, a) => s + a.left),
  );
}

final paymentsStore = NotifierProvider<PaymentsStore, PaymentsBook>(
  PaymentsStore.new,
);

/// Payments made after the bills were saved, for [garageBillsProvider].
final laterBillPayments = Provider<Map<int, List<BillPayment>>>(
  (ref) => ref.watch(paymentsStore.select((b) => b.later)),
);

/// What is paid where: payments on the bills, advances, refunds.
class PaymentsStore extends Notifier<PaymentsBook> {
  @override
  PaymentsBook build() {
    // A real session: the server's advances, credit notes and refunds.
    if (ref.watch(garageApiProvider) != null) {
      final server = ref.watch(serverBillingProvider).value;
      return PaymentsBook(
        advances: server?.advances ?? const [],
        refunds: server?.refunds ?? const [],
      );
    }
    final raw = (ref.read(garageDataProvider).raw['payments'] as Map?) ?? {};
    return PaymentsBook(
      advances: [
        for (final a in _maps(raw['ADVANCES']))
          Advance(
            id: _i(a['id']),
            no: '${a['no']}',
            at: _at(a['date'], a['time']),
            customerId: _i(a['customerId']),
            mode: '${a['mode']}',
            ledger: a['ledger'] == 'exempt' ? 2 : 1,
            amount: _d(a['amount']),
            used: _d(a['used']),
            refunded: _d(a['refunded']),
            reference: '${a['reference'] ?? ''}',
            note: '${a['note'] ?? ''}',
          ),
      ],
      refunds: [
        for (final f in _maps(raw['REFUNDS']))
          Refund(
            id: _i(f['id']),
            no: '${f['no']}',
            at: _at(f['date'], f['time']),
            customerId: f['customerId'] == null ? null : _i(f['customerId']),
            mode: '${f['mode']}',
            ledger: f['ledger'] == 'exempt' ? 2 : 1,
            amount: _d(f['amount']),
            reason: '${f['reason'] ?? ''}',
            against: '${f['against'] ?? ''}',
            reference: '${f['reference'] ?? ''}',
          ),
      ],
      cashOuts: [
        for (final o in _maps(raw['CASH_OUTS']))
          CashOut(
            id: _i(o['id']),
            at: _at(o['date'], o['time']),
            amount: _d(o['amount']),
            purpose: '${o['purpose']}',
          ),
      ],
      closings: [
        for (final c in _maps(raw['CLOSINGS']))
          DayClosing(
            day: _at(c['date']),
            opening: _d(c['opening']),
            cashIn: _d(c['cashIn']),
            cashOut: _d(c['cashOut']),
            expected: _d(c['expected']),
            counted: _d(c['counted']),
            deposited: _d(c['deposited']),
            note: '${c['note'] ?? ''}',
            closedBy: '${c['closedBy']}',
            closedAt: _at(c['date'], c['closedAt']),
          ),
      ],
    );
  }

  // The bills come from the caller: reading [garageBillsProvider] here
  // would loop, as the bills carry this store's later payments.

  String _nextReceiptNo() {
    final n = state.receiptSeq + 1;
    state = state.copyWith(receiptSeq: n);
    return 'RCT-${'$n'.padLeft(4, '0')}';
  }

  String _nextAdvanceNo() =>
      'ADV-${'${state.advances.fold(0, (a, x) => math.max(a, x.id)) + 1}'.padLeft(4, '0')}';

  /// Puts [amount] on bill [billId], split over what each ledger still owes
  /// (`payBill`).
  void _payBill(
    List<GarageBill> bills,
    int billId,
    double amount,
    BillPayment Function(double, int) of,
  ) {
    final bill = bills.where((b) => b.id == billId).firstOrNull;
    if (bill == null || amount <= 0) return;
    final owed = [
      for (final s in bill.shares)
        if (s.balance > 0) s,
    ];
    final added = <BillPayment>[];
    var rest = amount;
    for (final (i, s) in owed.indexed) {
      final take = i == owed.length - 1 ? rest : math.min(rest, s.balance);
      if (take <= 0) continue;
      added.add(of(_r2(take), s.id));
      rest = _r2(rest - take);
    }
    if (rest > 0) added.add(of(rest, owed.firstOrNull?.id ?? 1));
    state = state.copyWith(
      later: {
        ...state.later,
        billId: [...?state.later[billId], ...added],
      },
    );
  }

  /// Money received from [customerId]: set against [allocations] (bill id
  /// → ₹); anything left over is kept as an advance. The receipt number
  /// and the advance, if one was made (`recordPayment`).
  ({String receiptNo, Advance? advance}) recordPayment({
    required List<GarageBill> bills,
    required int customerId,
    required double amount,
    required String mode,
    required DateTime at,
    Map<int, double> allocations = const {},
    String reference = '',
    String note = '',
  }) {
    final no = _nextReceiptNo();
    var used = 0.0;
    for (final MapEntry(key: id, value: a) in allocations.entries) {
      if (a <= 0) continue;
      _payBill(
        bills,
        id,
        a,
        (amt, ledger) => BillPayment(
          mode,
          amt,
          ledger: ledger,
          at: at,
          receiptNo: no,
          reference: reference,
          note: note,
        ),
      );
      used = _r2(used + a);
    }
    final extra = _r2(amount - used);
    Advance? advance;
    if (extra > 0.5) {
      advance = takeAdvance(
        customerId: customerId,
        amount: extra,
        mode: mode,
        at: at,
        reference: reference,
        note: used > 0 ? 'Extra paid with $no' : note,
        no: used > 0 ? null : no,
      );
    }
    return (receiptNo: no, advance: advance);
  }

  Advance takeAdvance({
    required int customerId,
    required double amount,
    required String mode,
    DateTime? at,
    int ledger = 1,
    String reference = '',
    String note = '',
    String? no,
  }) {
    final a = Advance(
      id: state.advances.fold(0, (m, x) => math.max(m, x.id)) + 1,
      no: no ?? _nextAdvanceNo(),
      at: at ?? DateTime.now(),
      customerId: customerId,
      mode: mode,
      ledger: ledger,
      amount: _r2(amount),
      reference: reference,
      note: note,
    );
    state = state.copyWith(advances: [a, ...state.advances]);
    return a;
  }

  /// Sets a customer's advances against their oldest bills; what was used
  /// (`applyAdvances`).
  double applyAdvances(List<GarageBill> bills, int customerId, {DateTime? at}) {
    var total = 0.0;
    final when = at ?? DateTime.now();
    final advances = [
      for (final a in state.advances)
        if (a.customerId == customerId && a.left > 0) a,
    ]..sort((a, b) => a.at.compareTo(b.at));
    for (final a in advances) {
      var left = a.left;
      for (final b in openBills(bills, customerId: customerId)) {
        if (left <= 0) break;
        final take = math.min(left, b.outstanding);
        if (take <= 0.5) continue;
        _payBill(
          bills,
          b.bill.id,
          take,
          (amt, ledger) => BillPayment(
            a.mode,
            amt,
            ledger: ledger,
            at: when,
            receiptNo: a.no,
            fromAdvance: a.no,
          ),
        );
        left = _r2(left - take);
        total = _r2(total + take);
      }
      _replaceAdvance(a.copyWith(used: _r2(a.amount - a.refunded - left)));
    }
    return total;
  }

  /// Gives back [amount] of advance [no] that was set against a bill (the
  /// bill was nullified).
  void restoreAdvance(String no, double amount) {
    final a = state.advances.where((x) => x.no == no).firstOrNull;
    if (a == null) return;
    _replaceAdvance(a.copyWith(used: math.max(0, _r2(a.used - amount))));
  }

  void _replaceAdvance(Advance a) => state = state.copyWith(
    advances: [for (final x in state.advances) x.id == a.id ? a : x],
  );

  Refund refundAdvance(
    Advance a,
    double amount,
    String mode,
    String reason, {
    String reference = '',
  }) {
    _replaceAdvance(a.copyWith(refunded: _r2(a.refunded + amount)));
    final f = Refund(
      id: state.refunds.length + 1,
      no: 'RFD-${'${state.refunds.length + 1}'.padLeft(4, '0')}',
      at: DateTime.now(),
      customerId: a.customerId,
      mode: mode,
      ledger: a.ledger,
      amount: _r2(amount),
      reason: reason,
      against: a.no,
      reference: reference,
    );
    state = state.copyWith(refunds: [f, ...state.refunds]);
    return f;
  }

  /// Money paid back for an overcharge (an invoice edited down).
  Refund recordRefund({
    required int? customerId,
    required double amount,
    required String reason,
    String mode = 'Cash',
    int ledger = 1,
    String against = '',
  }) {
    final f = Refund(
      id: state.refunds.length + 1,
      no: 'RFD-${'${state.refunds.length + 1}'.padLeft(4, '0')}',
      at: DateTime.now(),
      customerId: customerId,
      mode: mode,
      ledger: ledger,
      amount: _r2(amount),
      reason: reason,
      against: against,
    );
    state = state.copyWith(refunds: [f, ...state.refunds]);
    return f;
  }

  CashOut addCashOut(DateTime day, double amount, String purpose) {
    final now = DateTime.now();
    final o = CashOut(
      id: state.cashOuts.fold(0, (m, x) => math.max(m, x.id)) + 1,
      at: DateTime(day.year, day.month, day.day, now.hour, now.minute),
      amount: _r2(amount),
      purpose: purpose,
    );
    state = state.copyWith(cashOuts: [o, ...state.cashOuts]);
    return o;
  }

  void removeCashOut(int id) => state = state.copyWith(
    cashOuts: [
      for (final o in state.cashOuts)
        if (o.id != id) o,
    ],
  );

  void closeDay(DayClosing c) =>
      state = state.copyWith(closings: [...state.closings, c]);
}

// ── Reading the money ───────────────────────────────────────────────────

enum MoneyKind {
  payment('Payment'),
  advance('Advance'),
  refund('Refund'),
  adjusted('Adjusted');

  const MoneyKind(this.label);
  final String label;
}

/// One money movement (`ReceiptRow`): a payment on a bill, an advance, a
/// refund, or an advance set against a bill.
class MoneyRow {
  const MoneyRow({
    required this.key,
    required this.no,
    required this.kind,
    required this.at,
    required this.customer,
    required this.against,
    required this.mode,
    required this.amount,
    required this.value,
    this.customerId,
    this.phone = '',
    this.vehicle = '',
    this.plate = '',
    this.billId,
    this.ledger = 1,
    this.reference = '',
    this.note = '',
  });

  final String key;
  final String no;
  final MoneyKind kind;
  final DateTime at;
  final int? customerId;
  final String customer;
  final String phone;
  final String vehicle;
  final String plate;

  /// The bill number, advance number, or what a refund was for.
  final String against;
  final int? billId;
  final String mode;
  final int ledger;

  /// Money in is positive, out negative; 0 when an advance is set against
  /// a bill.
  final double amount;

  /// The face value (shown on adjusted rows, where [amount] is 0).
  final double value;
  final String reference;
  final String note;
}

/// Every money movement, newest first (`allReceipts`).
List<MoneyRow> moneyRows(
  List<GarageBill> bills,
  PaymentsBook book,
  CustomersState people,
  GarageReturns returns,
  List<Map> refundSources,
) {
  ({String customer, String phone, String vehicle, String plate}) party(
    int? customerId, [
    GarageBill? b,
  ]) {
    final c = customerId == null ? null : people.customer(customerId);
    return (
      customer: b?.customerName.isNotEmpty == true
          ? b!.customerName
          : c?.name ?? 'Walk-in customer',
      phone: c?.phone ?? b?.customerPhone ?? '',
      vehicle: b?.vehicleName ?? '',
      plate: b?.vehiclePlate ?? '',
    );
  }

  final rows = <MoneyRow>[];
  for (final b in bills.where((b) => !b.draft)) {
    final p = party(b.customerId, b);
    for (final (i, pay) in b.payments.indexed) {
      if (pay.amount <= 0) continue;
      final adjusted = pay.fromAdvance.isNotEmpty || pay.mode == 'Advance';
      rows.add(
        MoneyRow(
          key: 'p-${b.id}-$i',
          no: billReceiptNo(b, i),
          kind: adjusted ? MoneyKind.adjusted : MoneyKind.payment,
          at: pay.at ?? b.at,
          customerId: b.customerId,
          customer: p.customer,
          phone: p.phone,
          vehicle: p.vehicle,
          plate: p.plate,
          against: b.no,
          billId: b.id,
          mode: adjusted && pay.mode == 'Advance'
              ? 'Cash'
              : payModeOf(pay.mode),
          ledger: pay.ledger ?? 1,
          amount: adjusted ? 0 : pay.amount,
          value: pay.amount,
          reference: pay.fromAdvance.isNotEmpty
              ? 'From ${pay.fromAdvance}'
              : pay.mode == 'Advance'
              ? 'From advance'
              : pay.reference,
          note: pay.note,
        ),
      );
    }
  }
  // A credit note (from a return) was never paid in, so it isn't a receipt.
  for (final a in book.advances.where((a) => a.mode != 'Credit Note')) {
    final p = party(a.customerId);
    rows.add(
      MoneyRow(
        key: 'a-${a.id}',
        no: a.no,
        kind: MoneyKind.advance,
        at: a.at,
        customerId: a.customerId,
        customer: p.customer,
        phone: p.phone,
        against: 'Advance',
        mode: a.mode,
        ledger: a.ledger,
        amount: a.amount,
        value: a.amount,
        reference: a.reference,
        note: a.note,
      ),
    );
  }
  for (final f in book.refunds) {
    final p = party(f.customerId);
    rows.add(
      MoneyRow(
        key: 'f-${f.id}',
        no: f.no,
        kind: MoneyKind.refund,
        at: f.at,
        customerId: f.customerId,
        customer: p.customer,
        phone: p.phone,
        against: f.against.isEmpty ? 'Refund' : f.against,
        mode: f.mode,
        ledger: f.ledger,
        amount: -f.amount,
        value: f.amount,
        reference: f.reference,
        note: f.reason,
      ),
    );
  }
  // Refunds on sales returns.
  final sources = {for (final s in refundSources) '${s['id']}': s};
  for (final r in returns.client) {
    if (r['status'] == 'CANCELLED') continue;
    final b = bills.where((b) => b.id == _i(r['invoiceId'])).firstOrNull;
    final p = party(b?.customerId, b);
    final value = _r2(
      _maps(
        r['items'],
      ).fold(0.0, (a, i) => a + _d(i['qty']) * _d(i['unitRefund'])),
    );
    for (final rc in _maps(r['receipts'])) {
      final amount = _d(rc['amount']) > 0 ? _d(rc['amount']) : value;
      rows.add(
        MoneyRow(
          key: 'r-${r['id']}-${rc['no']}',
          no: '${rc['no']}',
          kind: MoneyKind.refund,
          at: _at(r['date'], '18:00'),
          customerId: b?.customerId,
          customer: p.customer,
          phone: p.phone,
          vehicle: p.vehicle,
          plate: p.plate,
          against: '${r['no']} · ${b?.no ?? ''}',
          billId: b?.id,
          mode: '${sources['${rc['sourceId']}']?['mode'] ?? 'Cash'}',
          amount: -amount,
          value: amount,
          reference: '${rc['reference'] ?? ''}',
          note: '${r['reason'] ?? ''}',
        ),
      );
    }
  }
  rows.sort((a, b) => b.at.compareTo(a.at));
  return rows;
}

/// Every money movement on file.
final moneyRowsProvider = Provider<List<MoneyRow>>((ref) {
  final returns = ref.watch(garageReturnsStore);
  final raw = ref.watch(garageDataProvider).raw['returns'] as Map?;
  return moneyRows(
    ref.watch(garageBillsProvider),
    ref.watch(paymentsStore),
    ref.watch(customersStore),
    returns,
    _maps(raw?['REFUND_SOURCES']),
  );
});

/// Money in by mode, and the net, for [rows] (`totalsByMode`).
({Map<String, double> byMode, double net}) totalsByMode(
  Iterable<MoneyRow> rows,
) {
  final by = {for (final m in payModes) m: 0.0};
  var net = 0.0;
  for (final r in rows) {
    by[r.mode] = _r2((by[r.mode] ?? 0) + r.amount);
    net = _r2(net + r.amount);
  }
  return (byMode: by, net: net);
}

// ── Dues ────────────────────────────────────────────────────────────────

int daysSince(DateTime d, [DateTime? now]) =>
    math.max(0, _dayOf(now ?? DateTime.now()).difference(_dayOf(d)).inDays);

/// A bill with money still owed.
class OpenBill {
  const OpenBill(this.bill, this.outstanding, this.age);
  final GarageBill bill;
  final double outstanding;
  final int age;
}

/// Unpaid bills, oldest first (`openBills`).
List<OpenBill> openBills(
  List<GarageBill> bills, {
  int? customerId,
  DateTime? now,
}) => [
  for (final b in bills)
    if (!b.draft &&
        (customerId == null || b.customerId == customerId) &&
        b.balance > 0.5)
      OpenBill(b, b.balance, daysSince(b.at, now)),
]..sort((a, b) => a.bill.at.compareTo(b.bill.at));

enum AgeBucket {
  upTo30('0-30'),
  upTo60('31-60'),
  upTo90('61-90'),
  over90('90+');

  const AgeBucket(this.label);
  final String label;

  static AgeBucket of(int days) => days <= 30
      ? upTo30
      : days <= 60
      ? upTo60
      : days <= 90
      ? upTo90
      : over90;
}

/// What one customer owes (`CustomerDue`).
class CustomerDue {
  const CustomerDue({
    required this.customerId,
    required this.customer,
    required this.phone,
    required this.bills,
    required this.total,
    required this.oldest,
    required this.byBucket,
    required this.advance,
  });

  final int? customerId;
  final String customer;
  final String phone;
  final List<OpenBill> bills;
  final double total;
  final int oldest;
  final Map<AgeBucket, double> byBucket;
  final double advance;

  AgeBucket get bucket => AgeBucket.of(oldest);
}

/// Who owes what, longest waiting first (`customerDues`).
List<CustomerDue> customerDues(
  List<GarageBill> bills,
  PaymentsBook book,
  CustomersState people, {
  DateTime? now,
}) {
  final groups = <String, List<OpenBill>>{};
  for (final b in openBills(bills, now: now)) {
    groups
        .putIfAbsent('${b.bill.customerId ?? 'walkin-${b.bill.id}'}', () => [])
        .add(b);
  }
  return [
    for (final list in groups.values)
      () {
        final b = list.first.bill;
        final c = b.customerId == null ? null : people.customer(b.customerId!);
        final by = {for (final k in AgeBucket.values) k: 0.0};
        for (final o in list) {
          final k = AgeBucket.of(o.age);
          by[k] = _r2(by[k]! + o.outstanding);
        }
        return CustomerDue(
          customerId: b.customerId,
          customer: b.customerName.isNotEmpty
              ? b.customerName
              : c?.name ?? 'Walk-in customer',
          phone: c?.phone ?? b.customerPhone,
          bills: list,
          total: _r2(list.fold(0.0, (a, o) => a + o.outstanding)),
          oldest: list.map((o) => o.age).reduce(math.max),
          byBucket: by,
          advance: b.customerId == null ? 0 : book.advanceOf(b.customerId!),
        );
      }(),
  ]..sort((a, b) => b.oldest.compareTo(a.oldest));
}

// ── Cash closing ────────────────────────────────────────────────────────

/// The drawer on [day]: opening + cash in − cash refunds − cash spent
/// (`cashDay`).
class CashDay {
  const CashDay({
    required this.day,
    required this.opening,
    required this.rows,
    required this.cashIn,
    required this.refunds,
    required this.outs,
    required this.spent,
    required this.closing,
  });

  final DateTime day;
  final double opening;

  /// Cash moved on the day, in and out.
  final List<MoneyRow> rows;
  final double cashIn;
  final double refunds;
  final List<CashOut> outs;
  final double spent;
  final DayClosing? closing;

  double get cashOut => _r2(refunds + spent);
  double get expected => _r2(opening + cashIn - refunds - spent);
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

CashDay cashDay(DateTime day, List<MoneyRow> all, PaymentsBook book) {
  final d = _dayOf(day);
  final before = [
    for (final c in book.closings)
      if (c.day.isBefore(d)) c,
  ]..sort((a, b) => b.day.compareTo(a.day));
  final rows = [
    for (final r in all)
      if (sameDay(r.at, d) && r.mode == 'Cash' && r.amount != 0) r,
  ];
  final outs = [
    for (final o in book.cashOuts)
      if (sameDay(o.at, d)) o,
  ];
  return CashDay(
    day: d,
    opening: before.isEmpty
        ? 5000
        : _r2(before.first.counted - before.first.deposited),
    rows: rows,
    cashIn: _r2(
      rows.where((r) => r.amount > 0).fold(0.0, (a, r) => a + r.amount),
    ),
    refunds: _r2(
      -rows.where((r) => r.amount < 0).fold(0.0, (a, r) => a + r.amount),
    ),
    outs: outs,
    spent: _r2(outs.fold(0.0, (a, o) => a + o.amount)),
    closing: book.closings.where((c) => sameDay(c.day, d)).firstOrNull,
  );
}
