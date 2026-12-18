import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/api/api_client.dart' show ApiException;
import '../../features/returns/returns_api.dart';
import '../data/garage_api.dart' show garageApiProvider;
import '../data/garage_data.dart';
import '../inventory/inventory_data.dart' show Batch, Product, inventoryStore;
import '../inventory/procurement_data.dart' show procurementStore;
import '../invoices/bills_api.dart';
import '../invoices/garage_invoices.dart';
import '../services/services_data.dart';

/// Returns on the workshop's own records (`returns.ts` on the dashboard),
/// behind the Furcrew returns screens: sales returns against the bills,
/// and returns to suppliers against GRNs. New returns are kept on the
/// phone until the GarageRunner backend is in.

/// One return as the dashboard keeps it.
typedef ReturnRecord = Map<String, dynamic>;

double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
double _r2(num x) => (x * 100).roundToDouble() / 100;
DateTime? _day(Object? v) => v == null ? null : DateTime.tryParse('$v');
String _ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
List<ReturnRecord> _maps(Object? v) => [
  for (final e in (v is List ? v : const []))
    if (e is Map) Map<String, dynamic>.from(e),
];

/// Every return: the sample's, then the ones made on the phone (newest
/// first).
class GarageReturns {
  const GarageReturns({required this.client, required this.supplier});
  final List<ReturnRecord> client;
  final List<ReturnRecord> supplier;
}

class GarageReturnsStore extends Notifier<GarageReturns> {
  @override
  GarageReturns build() {
    final raw = (ref.read(garageDataProvider).raw['returns'] as Map?) ?? {};
    // A real session: the server's sales returns. Returns to suppliers come
    // with inventory, so they stay the sample's for now.
    final real = ref.watch(garageApiProvider) != null;
    return GarageReturns(
      client: real
          ? ref.watch(serverBillingProvider).value?.returns ?? const []
          : _maps(raw['CLIENT_RETURNS']),
      supplier: _maps(raw['SUPPLIER_RETURNS']),
    );
  }

  void addClient(ReturnRecord r) => state = GarageReturns(
    client: [r, ...state.client],
    supplier: state.supplier,
  );

  void replaceClient(ReturnRecord r) => state = GarageReturns(
    client: [for (final x in state.client) x['id'] == r['id'] ? r : x],
    supplier: state.supplier,
  );

  void addSupplier(ReturnRecord r) => state = GarageReturns(
    client: state.client,
    supplier: [r, ...state.supplier],
  );
}

final garageReturnsStore = NotifierProvider<GarageReturnsStore, GarageReturns>(
  GarageReturnsStore.new,
);

/// [returnsApiProvider] for GarageRunner.
final garageReturnsApi = Provider<ReturnsApi>(GarageReturnsApi.new);

class GarageReturnsApi implements ReturnsApi {
  GarageReturnsApi(this.ref);

  final Ref ref;

  @override
  bool get local => true;

  // ── The records ─────────────────────────────────────────────────────

  ReturnRecord get _data =>
      (ref.read(garageDataProvider).raw['returns'] as Map?)
          ?.cast<String, dynamic>() ??
      const {};
  List<GarageBill> get _bills => ref.read(garageBillsProvider);
  GarageReturns get _returns => ref.read(garageReturnsStore);

  /// Posted GRNs, the ones made on the phone included, with each batch's
  /// stock on hand now.
  List<ReturnRecord> get _grns {
    final inv = ref.read(inventoryStore);
    return [
      for (final g in ref.read(procurementStore).grns)
        if (!g.draft)
          {
            'id': g.id,
            'no': g.no,
            'supplier': g.supplier,
            'batches': [
              for (final b in g.batches)
                {
                  'batchId': b.batchId,
                  'itemId': b.itemId,
                  'name': b.name,
                  'batchNo': b.batchNo,
                  'expiry': b.expiry,
                  'cost': b.cost,
                  'onHand':
                      inv.batches
                          .where((x) => x.id == 'B-${b.batchId}')
                          .firstOrNull
                          ?.current ??
                      b.onHand,
                },
            ],
          },
    ];
  }

  bool get _real => ref.read(garageApiProvider) != null;

  /// Where refunds are paid from: the garage's pay modes in a real session.
  List<ReturnRecord> get _sources {
    if (!_real) return _maps(_data['REFUND_SOURCES']);
    final server = ref.read(serverBillingProvider).value;
    final entity = '${server?.ledgers.firstOrNull?['name'] ?? ''}';
    return [
      for (final m in server?.modes ?? const <String>[])
        {'id': refundSourceOf(m), 'mode': m, 'label': m, 'entity': entity},
    ];
  }

  List<ReturnRecord> get _catalog => _maps(ref.read(servicesStore));

  GarageBill? _bill(int id) => _bills.where((b) => b.id == id).firstOrNull;

  /// The part behind a bill line in Master Inventory (by id, else name).
  Product? _product(BillLine l) {
    if (!l.product) return null;
    final inv = ref.read(inventoryStore);
    return inv.product(l.itemId) ??
        inv.products.where((p) => p.name == l.name).firstOrNull;
  }

  /// The catalog item behind a bill line (by id, else by name).
  ReturnRecord? _item(BillLine l) =>
      _catalog.where((c) => c['id'] == l.itemId).firstOrNull ??
      _catalog.where((c) => c['name'] == l.name).firstOrNull;

  /// The stock batch a returned part goes back to (`batchFor`).
  Batch? _batchOf(BillLine l) => switch (_product(l)) {
    final p? => ref.read(inventoryStore).restockBatch(p.id),
    null => null,
  };

  /// A unit's refund: its share of the bill after every discount, GST in
  /// (`unitRefundOf`).
  double _unitRefund(GarageBill b, BillLine l) {
    final share = b.subtotal > 0 ? b.grand / b.subtotal : 1;
    return _r2(l.total * share / (l.qty == 0 ? 1 : l.qty));
  }

  List<ReturnRecord> _returnsOf(int invoiceId) => [
    for (final r in _returns.client)
      if (_i(r['invoiceId']) == invoiceId && r['status'] != 'CANCELLED') r,
  ];

  double _value(ReturnRecord r) => _r2(
    _maps(
      r['items'],
    ).fold(0.0, (a, i) => a + _d(i['qty']) * _d(i['unitRefund'])),
  );

  /// Units of [l] already returned onto stock batch [batchId].
  double _returnedFrom(GarageBill b, BillLine l, String batchId) => [
    for (final r in _returnsOf(b.id))
      for (final i in _maps(r['items']))
        if (i['lineId'] == l.lineId && i['batchId'] == batchId) _d(i['qty']),
  ].fold(0.0, (a, q) => a + q);

  double _returnedQty(GarageBill b, BillLine l) => [
    for (final r in _returnsOf(b.id))
      for (final i in _maps(r['items']))
        if (i['lineId'] == l.lineId) _d(i['qty']),
  ].fold(0.0, (a, q) => a + q);

  /// What can still go back as money and as credit (`returnEligibility`).
  ({double refundable, double creditable}) _eligibility(GarageBill b) {
    final earlier = _returnsOf(b.id);
    final refunded = earlier
        .where((r) => r['action'] == 'CASH_REFUND')
        .fold(0.0, (a, r) => a + _value(r));
    final settled = earlier
        .where((r) => r['action'] != 'NO_REFUND')
        .fold(0.0, (a, r) => a + _value(r));
    return (
      refundable: math.max(
        0,
        _r2(math.min(b.paid - refunded, b.grand - settled)),
      ),
      creditable: math.max(0, _r2(b.grand - settled)),
    );
  }

  // ── Mapping ─────────────────────────────────────────────────────────

  ClientReturn _client(ReturnRecord r) {
    final bill = _bill(_i(r['invoiceId']));
    final items = _maps(r['items']);
    final parts = items.any((i) => i['kind'] == 'part');
    final value = _value(r);
    final source = {for (final s in _sources) '${s['id']}': s};
    final receipts = _maps(r['receipts']);
    return ClientReturn(
      id: _i(r['id']),
      number: '${r['no']}',
      invoiceId: _i(r['invoiceId']),
      invoiceNumber: bill?.no ?? '',
      clientName: bill?.customerName ?? '',
      date: _day(r['date']),
      action: '${r['action']}',
      status: '${r['status']}',
      reason: '${r['reason'] ?? ''}',
      notes: '${r['notes'] ?? ''}',
      stockLabel: !parts
          ? 'Not Applicable'
          : r['restock'] == true
          ? 'Restocked'
          : 'Damaged',
      amount: r['action'] == 'NO_REFUND' ? 0 : value,
      itemCount: items.length,
      refundMode: {
        for (final p in receipts)
          '${source['${p['sourceId']}']?['mode'] ?? ''}',
      }.where((m) => m.isNotEmpty).join(', '),
      reference: receipts
          .map((p) => '${p['reference'] ?? ''}')
          .firstWhere((x) => x.isNotEmpty, orElse: () => ''),
      regularRefund: r['action'] == 'CASH_REFUND' ? value : 0,
      items: [
        for (final (n, i) in items.indexed)
          ClientReturnItem(
            id: n + 1,
            name: '${i['name']}',
            service: i['kind'] != 'part',
            batchNumber: '${i['batchNo'] ?? ''}',
            quantity: _d(i['qty']),
            unitRefund: _d(i['unitRefund']),
            total: _r2(_d(i['qty']) * _d(i['unitRefund'])),
          ),
      ],
      receipts: [
        for (final p in receipts)
          RefundReceipt(
            method: '${source['${p['sourceId']}']?['label'] ?? 'Refund'}',
            entity: '${source['${p['sourceId']}']?['entity'] ?? ''}',
            amount: _d(p['amount']),
            reference: '${p['reference'] ?? ''}',
            receiptId: null,
            receiptNumber: '${p['no'] ?? ''}',
            receiptType: 'REFUND',
          ),
      ],
    );
  }

  SupplierReturn _supplier(ReturnRecord r) {
    final grn = _grns.where((g) => _i(g['id']) == _i(r['grnId'])).firstOrNull;
    final items = _maps(r['items']);
    return SupplierReturn(
      id: _i(r['id']),
      number: '${r['no']}',
      grnId: _i(r['grnId']),
      invoiceNo: '${grn?['invoiceNo'] ?? ''}',
      vendorName: '${grn?['supplier'] ?? ''}',
      date: _day(r['date']),
      settlement: '${r['settlement']}',
      status: '${r['status']}',
      reason: '${r['reason'] ?? ''}',
      notes: '${r['notes'] ?? ''}',
      pickupDate: _day(r['pickupDate']),
      amount: _r2(
        items.fold(0.0, (a, i) => a + _d(i['qty']) * _d(i['unitCost'])),
      ),
      itemCount: items.length,
      items: [
        for (final (n, i) in items.indexed)
          RtvItem(
            id: n + 1,
            product: '${i['name']}',
            batchNumber: '${i['batchNo'] ?? ''}',
            quantity: _d(i['qty']),
            unitCost: _d(i['unitCost']),
            total: _r2(_d(i['qty']) * _d(i['unitCost'])),
          ),
      ],
    );
  }

  static bool _has(String q, List<String> fields) {
    final s = q.trim().toLowerCase();
    return s.isEmpty || fields.any((f) => f.toLowerCase().contains(s));
  }

  static ReturnPage<T> _all<T>(List<T> rows) =>
      ReturnPage(rows, rows.length, 1);

  // ── Lists and details ───────────────────────────────────────────────

  @override
  Future<ReturnPage<ClientReturn>> clientReturns(
    String ws, {
    String search = '',
    int page = 0,
    int size = 20,
  }) async {
    final rows = [
      for (final r in _returns.client)
        if (_client(r) case final c
            when _has(search, [
              c.number,
              c.invoiceNumber,
              c.clientName,
              _bill(c.invoiceId ?? 0)?.customerPhone ?? '',
            ]))
          c,
    ];
    return _all(rows);
  }

  @override
  Future<ReturnPage<SupplierReturn>> supplierReturns(
    String ws, {
    String search = '',
    int page = 0,
    int size = 20,
  }) async => _all([
    for (final r in _returns.supplier)
      if (_supplier(r) case final s
          when _has(search, [
            s.number,
            'GRN-${s.grnId}',
            s.vendorName,
            s.invoiceNo,
          ]))
        s,
  ]);

  @override
  Future<ClientReturn> clientReturn(String ws, int id) async {
    final r = _returns.client.where((r) => _i(r['id']) == id).firstOrNull;
    if (r == null) throw const ApiException('Return not found');
    return _client(r);
  }

  @override
  Future<SupplierReturn> supplierReturn(String ws, int id) async {
    final r = _returns.supplier.where((r) => _i(r['id']) == id).firstOrNull;
    if (r == null) throw const ApiException('Return not found');
    return _supplier(r);
  }

  // ── New sales return ────────────────────────────────────────────────

  @override
  Future<ReturnPage<EligibleInvoice>> eligibleInvoices(
    String ws, {
    String search = '',
    int page = 0,
  }) async {
    final rows = <EligibleInvoice>[];
    for (final b in _bills) {
      if (b.draft || b.lines.isEmpty) continue;
      if (!_has(search, [b.no, b.customerName, b.customerPhone])) continue;
      final e = _eligibility(b);
      final left = b.lines.any((l) => l.qty - _returnedQty(b, l) > 0);
      rows.add(
        EligibleInvoice(
          id: b.id,
          number: b.no,
          clientName: b.customerName,
          issueDate: b.at,
          total: b.grand,
          bookingId: '',
          petName: b.vehicleName,
          refundable: e.refundable,
          advanceRefundable: 0,
          totalRefundable: e.refundable,
          creditNoteAvailable: e.creditable,
          canRefund: left && e.refundable > 0,
          canRefundIncludingAdvance: false,
          canRefundAdvanceOnly: false,
          canCreditNote: left && e.creditable > 0,
          canNoRefund: left,
          paymentModes: [for (final p in b.payments) p.mode],
          paidAmount: b.paid,
          creditApplied: 0,
        ),
      );
    }
    return _all(rows);
  }

  @override
  Future<ReturnInvoice> returnInvoice(String ws, int id) async {
    final b = _bill(id);
    if (b == null) throw const ApiException('Invoice not found');
    return ReturnInvoice(
      id: b.id,
      number: b.no,
      clientName: b.customerName,
      issueDate: b.at,
      items: [
        for (final (n, l) in b.lines.indexed)
          () {
            final left = math.max(0.0, l.qty - _returnedQty(b, l));
            final inv = ref.read(inventoryStore);
            // The batches the bill recorded, with what can still come back
            // to each; an older bill without them gets the likeliest one.
            final recorded = [
              for (final x in l.batches)
                if (inv.batch(x.batchId) case final batch?)
                  ReturnBatch(
                    id: inv.keyOf(batch),
                    number: x.batchNo,
                    restorable: math.max(
                      0.0,
                      math.min(left, x.qty - _returnedFrom(b, l, x.batchId)),
                    ),
                  ),
            ];
            final batch = recorded.isEmpty ? _batchOf(l) : null;
            return ReturnInvoiceItem(
              detailId: n + 1,
              name: l.name,
              service: !l.product,
              restockApplicable: l.product,
              billed: l.qty,
              unitRefund: _unitRefund(b, l),
              remaining: left,
              batchRequired: recorded.isNotEmpty || batch != null,
              batches: [
                ...recorded,
                if (batch != null)
                  ReturnBatch(
                    id: inv.keyOf(batch),
                    number: batch.batchNo,
                    restorable: left,
                  ),
              ],
            );
          }(),
      ],
    );
  }

  @override
  Future<InvoiceFacts?> invoiceFacts(String ws, int id) async {
    final b = _bill(id);
    if (b == null) return null;
    final ledgers = {
      for (final l in _maps(
        (ref.read(garageDataProvider).raw['checkout'] as Map?)?['LEDGERS'],
      ))
        l['gst'] == true ? 1 : 2: '${l['name']}',
    };
    final used = {for (final l in b.lines) l.ledger};
    return InvoiceFacts(
      petName: b.vehicleName,
      clientId: b.customerId,
      entity: [for (final id in used) ledgers[id] ?? ''].join(' · '),
      payments: [
        for (final p in b.payments) (method: p.mode, amount: p.amount),
      ],
      advanceApplied: 0,
      gst: used.contains(1),
      bookingId: '',
      lines: {
        for (final (n, l) in b.lines.indexed)
          n + 1: (
            rate: l.rate,
            tax: l.gst > 0 ? _r2(l.total - l.total / (1 + l.gst / 100)) : 0,
            taxRate: l.gst,
            total: l.total,
            sku: '${_item(l)?['code'] ?? ''}',
          ),
      },
    );
  }

  @override
  Future<RefundOptions> refundOptions(String ws) async => RefundOptions(
    hasConfiguredSources: true,
    sources: [
      for (final (n, s) in _sources.indexed)
        RefundSource(n + 1, '${s['label']}', '${s['entity']}'),
    ],
    modes: const [],
  );

  @override
  Future<ClientReturn> createClientReturn(String ws, ReturnRecord body) async {
    final b = _bill(_i(body['invoiceId']));
    if (b == null) throw const ApiException('Invoice not found');
    if (_real) return _client(await _createOnServer(b, body));
    final all = _returns.client;
    final id = all.fold(0, (a, r) => math.max(a, _i(r['id']))) + 1;
    final day = _day(body['returnDate']) ?? DateTime.now();
    final inv = ref.read(inventoryStore);
    final restock = body['restockSellable'] == true;
    final items = [
      for (final i in _maps(body['items']))
        if (b.lines.elementAtOrNull(_i(i['invoiceDetailId']) - 1) case final l?)
          () {
            // The batch picked on the form (one the bill recorded), else
            // the likeliest one.
            final batch = l.product
                ? inv.batchOfKey(_i(i['batchId'])) ?? _batchOf(l)
                : null;
            return <String, dynamic>{
              'lineId': l.lineId,
              'name': l.name,
              'kind': l.product ? 'part' : 'labour',
              'code': _product(l)?.code ?? '${_item(l)?['code'] ?? ''}',
              if (batch != null) 'batchId': batch.id,
              if (batch != null) 'batchNo': batch.batchNo,
              'qty': _d(i['quantity']),
              'unitRefund': _d(i['unitRefund']),
              // Back on the shelf unless written off, or its batch has
              // expired (then it can't be sold again).
              if (batch != null) 'restocked': restock && !inv.expired(batch),
            };
          }(),
    ];
    var receiptNo = [
      for (final r in all)
        for (final p in _maps(r['receipts']))
          int.tryParse('${p['no']}'.replaceAll(RegExp(r'\D'), '')) ?? 0,
    ].fold(0, math.max);
    final r = <String, dynamic>{
      'id': id,
      'no': 'SR-${day.year}-${'$id'.padLeft(4, '0')}',
      'invoiceId': b.id,
      'date': _ymd(day),
      'action': body['action'],
      'status': 'COMPLETED',
      'reason': body['reason'] ?? '',
      'notes': body['notes'] ?? '',
      'restock': body['restockSellable'] == true,
      'items': items,
      'receipts': [
        for (final p in _maps(body['refundPayments']))
          if (_sources.elementAtOrNull(_i(p['paymentSourceId']) - 1)
              case final s?)
            {
              'no': 'RF-${'${++receiptNo}'.padLeft(4, '0')}',
              'sourceId': s['id'],
              'amount': _d(p['amount']),
            },
      ],
    };
    // Restocked parts go back on their own batch.
    for (final i in items) {
      if (i['restocked'] == true && _d(i['qty']) > 0) {
        ref
            .read(inventoryStore.notifier)
            .adjustBatch('${i['batchId']}', _d(i['qty']));
      }
    }
    ref.read(garageReturnsStore.notifier).addClient(r);
    return _client(r);
  }

  Future<ReturnRecord> _createOnServer(GarageBill b, ReturnRecord body) async {
    final pays = _maps(body['refundPayments']);
    if (body['action'] == 'CASH_REFUND' && pays.length > 1) {
      throw const ApiException('Refund the money in one payment mode.');
    }
    final items = <String, double>{};
    for (final i in _maps(body['items'])) {
      final l = b.lines.elementAtOrNull(_i(i['invoiceDetailId']) - 1);
      if (l == null || _d(i['quantity']) <= 0) continue;
      items[l.lineId] = (items[l.lineId] ?? 0) + _d(i['quantity']);
    }
    final source = pays.isEmpty
        ? null
        : _sources.elementAtOrNull(_i(pays.first['paymentSourceId']) - 1);
    try {
      return await ref
          .read(billsServer)
          .recordReturn(
            invoiceNo: b.no,
            action: '${body['action']}',
            reason: '${body['reason'] ?? ''}',
            notes: '${body['notes'] ?? ''}',
            restock: body['restockSellable'] == true,
            items: items,
            refundMode: source?['mode'] as String?,
          );
    } on ApiException {
      rethrow;
    } on Object catch (e) {
      throw ApiException(apiError(e));
    }
  }

  @override
  bool get canCancel => true;

  @override
  Future<ClientReturn> cancelClientReturn(String ws, int id) async {
    final r = _returns.client.where((r) => _i(r['id']) == id).firstOrNull;
    if (r == null) throw const ApiException('Return not found');
    if (_real) {
      try {
        await ref.read(billsServer).cancelReturn('${r['no']}');
      } on ApiException {
        rethrow;
      } on Object catch (e) {
        throw ApiException(apiError(e));
      }
      return clientReturn(ws, id);
    }
    if (r['action'] == 'CASH_REFUND') {
      throw const ApiException(
        "A cash refund has been paid out and can't be cancelled",
      );
    }
    // Restocked parts leave stock again.
    for (final i in _maps(r['items'])) {
      if (i['restocked'] == true && i['batchId'] != null) {
        ref
            .read(inventoryStore.notifier)
            .adjustBatch('${i['batchId']}', -_d(i['qty']));
      }
    }
    final done = {...r, 'status': 'CANCELLED'};
    ref.read(garageReturnsStore.notifier).replaceClient(done);
    return _client(done);
  }

  // ── New return to supplier ──────────────────────────────────────────

  /// Units of a GRN batch that can still go back (`batchReturnable`): its
  /// stock on hand, less the sample's returns (those made here already
  /// took theirs out of stock).
  double _returnable(ReturnRecord batch, int grnId) {
    final out = [
      for (final r in _returns.supplier)
        if (_i(r['grnId']) == grnId &&
            r['status'] != 'CANCELLED' &&
            r['local'] != true)
          for (final i in _maps(r['items']))
            if (_i(i['batchId']) == _i(batch['batchId'])) _d(i['qty']),
    ].fold(0.0, (a, q) => a + q);
    return math.max(0, _d(batch['onHand']) - out);
  }

  @override
  Future<List<GrnOption>> grns(String ws) async => [
    for (final g in _grns) GrnOption(_i(g['id']), '${g['supplier']}'),
  ];

  @override
  Future<List<GrnBatch>> grnBatches(String ws, int grnId) async {
    final g = _grns.where((g) => _i(g['id']) == grnId).firstOrNull;
    return [
      for (final b in _maps(g?['batches']))
        GrnBatch(
          grnItemId: _i(b['batchId']),
          batchId: _i(b['batchId']),
          product: '${b['name']}',
          batchNumber: '${b['batchNo']}',
          expiry: _day(b['expiry']),
          rate: _d(b['cost']),
          returnable: _returnable(b, grnId),
        ),
    ];
  }

  @override
  Future<SupplierReturn> createSupplierReturn(
    String ws,
    ReturnRecord body,
  ) async {
    final grnId = _i(body['grnId']);
    final g = _grns.where((g) => _i(g['id']) == grnId).firstOrNull;
    if (g == null) throw const ApiException('GRN not found');
    final batches = {for (final b in _maps(g['batches'])) _i(b['batchId']): b};
    final id =
        _returns.supplier.fold(0, (a, r) => math.max(a, _i(r['id']))) + 1;
    final day = _day(body['returnDate']) ?? DateTime.now();
    final r = <String, dynamic>{
      'id': id,
      'no': 'RTV-${day.year}-${'$id'.padLeft(4, '0')}',
      'grnId': grnId,
      'date': _ymd(day),
      'settlement': body['settlement'],
      // Stock is out; the supplier still has to collect it.
      'status': 'PENDING_PICKUP',
      'reason': body['reason'] ?? '',
      'notes': body['notes'] ?? '',
      'pickupDate': ?body['expectedPickupDate'],
      'local': true,
      'items': [
        for (final i in _maps(body['items']))
          if (batches[_i(i['batchId'])] case final b?)
            {
              'batchId': b['batchId'],
              'name': b['name'],
              'batchNo': b['batchNo'],
              'qty': _d(i['quantity']),
              'unitCost': _d(b['cost']),
            },
      ],
    };
    // The parts leave stock now, off the batch they came in on.
    for (final i in _maps(r['items'])) {
      ref
          .read(inventoryStore.notifier)
          .adjustBatch('B-${_i(i['batchId'])}', -_d(i['qty']));
    }
    ref.read(garageReturnsStore.notifier).addSupplier(r);
    return _supplier(r);
  }
}
