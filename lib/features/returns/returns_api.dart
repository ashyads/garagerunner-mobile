import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_time.dart';
import '../../core/names.dart';

/// Returns (`lib/returnsApi.ts`): client returns into the clinic and
/// returns to suppliers (RTV), with what each new return needs.

// ── Lists and details ───────────────────────────────────────────────────

class ReturnPage<T> {
  const ReturnPage(this.rows, this.total, this.lastPage);
  final List<T> rows;
  final int total;
  final int lastPage;
}

class ClientReturnItem {
  const ClientReturnItem({
    required this.id,
    required this.name,
    required this.service,
    required this.batchNumber,
    required this.quantity,
    required this.unitRefund,
    required this.total,
  });
  final int id;
  final String name;
  final bool service;
  final String batchNumber;
  final double quantity;
  final double unitRefund;
  final double total;
}

/// A refund receipt issued by a cash refund (one per payment mode).
class RefundReceipt {
  const RefundReceipt({
    required this.method,
    required this.entity,
    required this.amount,
    required this.reference,
    required this.receiptId,
    required this.receiptNumber,
    required this.receiptType,
  });
  final String method;
  final String entity;
  final double amount;
  final String reference;
  final int? receiptId;
  final String receiptNumber;
  final String receiptType;
}

class ClientReturn {
  const ClientReturn({
    required this.id,
    required this.number,
    required this.invoiceId,
    required this.invoiceNumber,
    required this.clientName,
    required this.date,
    required this.action,
    required this.status,
    required this.reason,
    required this.notes,
    required this.stockLabel,
    required this.amount,
    required this.itemCount,
    this.refundMode = '',
    this.reference = '',
    this.advanceRefund = 0,
    this.regularRefund = 0,
    this.items = const [],
    this.receipts = const [],
  });

  final int id;
  final String number;

  /// The invoice to open (the parent invoice when there is one).
  final int? invoiceId;
  final String invoiceNumber;
  final String clientName;
  final DateTime? date;

  /// CREDIT_NOTE, CASH_REFUND, NO_REFUND (anything else: revised invoice).
  final String action;
  final String status;
  final String reason;
  final String notes;
  final String stockLabel;

  /// What the client got back (`settlementAmount ?? totalAmount`).
  final double amount;
  final int itemCount;
  final String refundMode;
  final String reference;
  final double advanceRefund;
  final double regularRefund;
  final List<ClientReturnItem> items;
  final List<RefundReceipt> receipts;

  String get actionLabel => switch (action) {
    'CREDIT_NOTE' => 'Credit Note',
    'CASH_REFUND' => 'Cash Refund',
    'NO_REFUND' => 'No Refund',
    _ => 'Revised Invoice',
  };
}

class RtvItem {
  const RtvItem({
    required this.id,
    required this.product,
    required this.batchNumber,
    required this.quantity,
    required this.unitCost,
    required this.total,
  });
  final int id;
  final String product;
  final String batchNumber;
  final double quantity;
  final double unitCost;
  final double total;
}

/// A return to vendor (stock sent back against a GRN).
class SupplierReturn {
  const SupplierReturn({
    required this.id,
    required this.number,
    required this.grnId,
    required this.invoiceNo,
    required this.vendorName,
    required this.date,
    required this.settlement,
    required this.status,
    required this.reason,
    required this.notes,
    required this.pickupDate,
    required this.amount,
    required this.itemCount,
    this.items = const [],
  });
  final int id;
  final String number;
  final int grnId;
  final String invoiceNo;
  final String vendorName;
  final DateTime? date;
  final String settlement;
  final String status;
  final String reason;
  final String notes;
  final DateTime? pickupDate;
  final double amount;
  final int itemCount;
  final List<RtvItem> items;

  String get settlementLabel =>
      settlementLabels[settlement] ?? _words(settlement);
}

const settlementLabels = {
  'DEBIT_NOTE': 'Debit Note',
  'REPLACEMENT': 'Replacement',
  'CASH_REFUND': 'Cash Refund',
};

/// "PENDING_PICKUP" → "Pending Pickup".
String _words(String v) => titleName(v.replaceAll('_', ' ').toLowerCase());
String statusWords(String v) => _words(v);

// ── New client return ───────────────────────────────────────────────────

/// A billing invoice that can be returned against, with what it allows.
class EligibleInvoice {
  const EligibleInvoice({
    required this.id,
    required this.number,
    required this.clientName,
    required this.issueDate,
    required this.total,
    required this.bookingId,
    required this.petName,
    required this.refundable,
    required this.advanceRefundable,
    required this.totalRefundable,
    required this.creditNoteAvailable,
    required this.canRefund,
    required this.canRefundIncludingAdvance,
    required this.canRefundAdvanceOnly,
    required this.canCreditNote,
    required this.canNoRefund,
    required this.paymentModes,
    required this.paidAmount,
    required this.creditApplied,
  });
  final int id;
  final String number;
  final String clientName;
  final DateTime? issueDate;
  final double? total;
  final String bookingId;
  final String petName;
  final double refundable;
  final double advanceRefundable;
  final double totalRefundable;
  final double creditNoteAvailable;
  final bool canRefund;
  final bool canRefundIncludingAdvance;
  final bool canRefundAdvanceOnly;
  final bool canCreditNote;
  final bool canNoRefund;
  final List<String> paymentModes;
  final double? paidAmount;
  final double creditApplied;
}

class ReturnBatch {
  const ReturnBatch({
    required this.id,
    required this.number,
    required this.restorable,
  });
  final int id;
  final String number;
  final double restorable;
}

class ReturnInvoiceItem {
  const ReturnInvoiceItem({
    required this.detailId,
    required this.name,
    required this.service,
    required this.restockApplicable,
    required this.billed,
    required this.unitRefund,
    required this.remaining,
    required this.batchRequired,
    required this.batches,
  });
  final int detailId;
  final String name;
  final bool service;
  final bool restockApplicable;
  final double billed;
  final double unitRefund;
  final double remaining;
  final bool batchRequired;
  final List<ReturnBatch> batches;

  List<ReturnBatch> get restorableBatches =>
      batches.where((b) => b.restorable > 0).toList();

  /// Still returnable (`availableItem`).
  bool get available =>
      remaining > 0 &&
      (service || !batchRequired || batches.any((b) => b.restorable > 0));

  /// Can go back on the shelf (`canRestock`).
  bool get restockable => !service && restockApplicable;

  /// Most that can be returned from [batch] (`maximum`).
  double maxFor(int? batchId) {
    final b = batches.where((x) => x.id == batchId).firstOrNull;
    return [
      billed,
      remaining,
      b?.restorable ?? remaining,
    ].reduce((a, c) => a < c ? a : c);
  }
}

class ReturnInvoice {
  const ReturnInvoice({
    required this.id,
    required this.number,
    required this.clientName,
    required this.issueDate,
    required this.items,
  });
  final int id;
  final String number;
  final String clientName;
  final DateTime? issueDate;
  final List<ReturnInvoiceItem> items;
}

/// Extra invoice facts shown while returning (`getInvoiceById`): pet,
/// billing entity, how it was paid and each line's rate and GST.
class InvoiceFacts {
  const InvoiceFacts({
    required this.petName,
    required this.entity,
    required this.payments,
    required this.advanceApplied,
    required this.gst,
    required this.lines,
    required this.bookingId,
    this.clientId,
  });
  final String petName;

  /// The invoice's client, to open their profile.
  final int? clientId;
  final String entity;
  final List<({String method, double? amount})> payments;
  final double advanceApplied;
  final bool? gst;
  final Map<
    int,
    ({double? rate, double? tax, double? taxRate, double? total, String sku})
  >
  lines;
  final String bookingId;
}

class RefundSource {
  const RefundSource(this.id, this.label, this.entityName);
  final int id;
  final String label;
  final String entityName;
}

class RefundOptions {
  const RefundOptions({
    required this.hasConfiguredSources,
    required this.sources,
    required this.modes,
  });
  final bool hasConfiguredSources;
  final List<RefundSource> sources;
  final List<({int id, String name})> modes;

  /// No payout sources set up: refund by payment mode instead.
  bool get byMode => !hasConfiguredSources && sources.isEmpty;
}

// ── New supplier return ─────────────────────────────────────────────────

class GrnOption {
  const GrnOption(this.id, this.vendorName);
  final int id;
  final String vendorName;
}

class GrnBatch {
  const GrnBatch({
    required this.grnItemId,
    required this.batchId,
    required this.product,
    required this.batchNumber,
    required this.expiry,
    required this.rate,
    required this.returnable,
  });
  final int grnItemId;
  final int batchId;
  final String product;
  final String batchNumber;
  final DateTime? expiry;
  final double rate;
  final double returnable;
}

// ── API ─────────────────────────────────────────────────────────────────

class ReturnsApi {
  const ReturnsApi(this._api);
  final ApiClient _api;

  /// Answers from records kept on the phone (no workspace or plan needed).
  bool get local => false;

  static String _base(String ws) => '/api/workspaces/$ws/inventory/returns';

  Future<ReturnPage<ClientReturn>> clientReturns(
    String ws, {
    String search = '',
    int page = 0,
    int size = 20,
  }) async {
    final res = await _api.get(
      '${_base(ws)}/client',
      query: {
        'page': page,
        'size': size,
        if (search.isNotEmpty) 'search': search,
      },
    );
    return _page(res, clientReturnFromJson, 'Failed to load client returns');
  }

  Future<ReturnPage<SupplierReturn>> supplierReturns(
    String ws, {
    String search = '',
    int page = 0,
    int size = 20,
  }) async {
    final res = await _api.get(
      '${_base(ws)}/rtv',
      query: {
        'page': page,
        'size': size,
        if (search.isNotEmpty) 'search': search,
      },
    );
    return _page(res, supplierReturnFromJson, 'Failed to load returns');
  }

  Future<ClientReturn> clientReturn(String ws, int id) async =>
      clientReturnFromJson(
        _one(
          await _api.get('${_base(ws)}/client/$id'),
          'Failed to load return',
        ),
      );

  Future<SupplierReturn> supplierReturn(String ws, int id) async =>
      supplierReturnFromJson(
        _one(await _api.get('${_base(ws)}/rtv/$id'), 'Failed to load return'),
      );

  Future<ReturnPage<EligibleInvoice>> eligibleInvoices(
    String ws, {
    String search = '',
    int page = 0,
  }) async {
    final res = await _api.get(
      '${_base(ws)}/client/eligible-invoices',
      query: {
        'page': page,
        'size': 20,
        'sort': 'issueDate,desc',
        if (search.isNotEmpty) 'search': search,
      },
    );
    if (res is! Map || res['success'] != true || res['data'] is! List) {
      throw ApiException(_msg(res, 'Could not load return-eligible invoices.'));
    }
    return _page(res, _eligible, '');
  }

  Future<ReturnInvoice> returnInvoice(String ws, int id) async {
    final d = _one(
      await _api.get('${_base(ws)}/client/invoices/$id'),
      'Failed to load invoice details',
    );
    return ReturnInvoice(
      id: _int(d['id']) ?? id,
      number: _str(d['invoiceNumber']),
      clientName: titleName(_str(d['clientName'])),
      issueDate: parseApiTime(d['issueDate']),
      items: [
        for (final i in _maps(d['items']))
          ReturnInvoiceItem(
            detailId: _int(i['invoiceDetailId']) ?? 0,
            name: _itemName(i),
            service: i['itemType'] == 'SERVICE',
            restockApplicable: i['restockApplicable'] != false,
            billed: _num(i['billedQuantity']),
            unitRefund: _num(i['unitRefund']),
            remaining: _num(i['remainingReturnableQuantity']),
            batchRequired: i['batchRequired'] == true,
            batches: [
              for (final b in _maps(i['returnableBatches']))
                ReturnBatch(
                  id: _int(b['batchId']) ?? 0,
                  number: _str(b['batchNumber']),
                  restorable: _num(b['restorableQuantity']),
                ),
            ],
          ),
      ],
    );
  }

  /// Best effort: null when the invoice can't be read.
  Future<InvoiceFacts?> invoiceFacts(String ws, int id) async {
    try {
      final d = _one(await _api.get('/api/workspaces/$ws/invoices/$id'), '');
      if (_int(d['id']) != id) return null;
      final appt = _map(d['appointment']);
      final pet = _map(d['pet']) ?? _map(appt?['pet']);
      final entity = _map(d['billingEntity']);
      return InvoiceFacts(
        petName: titleName(_str(pet?['name'])),
        clientId: _int(_map(d['customer'])?['id']) ?? _int(d['customerId']),
        entity: [
          entity?['displayName'],
          entity?['tradeName'],
          entity?['legalName'],
        ].map(_str).firstWhere((x) => x.isNotEmpty, orElse: () => ''),
        payments: [
          for (final p in _maps(d['payments']))
            if (p['voidedAt'] == null &&
                (p['status'] == null ||
                    const [
                      'COMPLETED',
                      'POSTED',
                      'SUCCESS',
                    ].contains(_str(p['status']).toUpperCase())))
              (
                method:
                    [
                          p['paymentMode'],
                          p['paymentMethod'],
                          p['paymentSourceNickname'],
                        ]
                        .map(_str)
                        .firstWhere(
                          (x) => x.isNotEmpty,
                          orElse: () => 'Payment',
                        ),
                amount: p['amountPaid'] == null ? null : _num(p['amountPaid']),
              ),
        ],
        advanceApplied: _num(d['advanceApplied']),
        gst: d['isGst'] is bool ? d['isGst'] as bool : null,
        bookingId: _str(d['appointmentBookingId']).isNotEmpty
            ? _str(d['appointmentBookingId'])
            : _str(appt?['bookingNumber']),
        lines: {
          for (final l in _maps(d['details']))
            ?_int(l['id']): (
              rate: l['unitPrice'] == null ? null : _num(l['unitPrice']),
              tax: l['tax'] == null ? null : _num(l['tax']),
              taxRate: l['taxRatePercent'] == null
                  ? null
                  : _num(l['taxRatePercent']),
              total: l['total'] == null ? null : _num(l['total']),
              sku: _str(_map(l['meta'])?['sku']),
            ),
        },
      );
    } on ApiException {
      return null;
    }
  }

  Future<RefundOptions> refundOptions(String ws) async {
    final res = await _api.get('${_base(ws)}/client/payment-options');
    final d = res is Map ? res['data'] : null;
    if (res is! Map ||
        res['success'] != true ||
        d is! Map ||
        d['hasConfiguredSources'] is! bool ||
        d['groups'] is! List ||
        d['paymentModes'] is! List) {
      throw ApiException(_msg(res, 'Refund payment options are unavailable.'));
    }
    return RefundOptions(
      hasConfiguredSources: d['hasConfiguredSources'] as bool,
      sources: [
        for (final g in _maps(d['groups']))
          for (final s in _maps(g['sources']))
            RefundSource(
              _int(s['id']) ?? 0,
              _sourceLabel(s),
              _str(g['billingEntityName']),
            ),
      ],
      modes: [
        for (final m in _maps(d['paymentModes']))
          (id: _int(m['id']) ?? 0, name: _str(m['name'])),
      ],
    );
  }

  Future<ClientReturn> createClientReturn(
    String ws,
    Map<String, Object?> body,
  ) async => clientReturnFromJson(
    _one(
      await _api.post('${_base(ws)}/client', data: body),
      'Failed to create client return',
    ),
  );

  /// Whether a sales return can be cancelled here (refund kept back, stock
  /// taken out again).
  bool get canCancel => false;

  Future<ClientReturn> cancelClientReturn(String ws, int id) async =>
      throw const ApiException('Cancelling a return is not available.');

  Future<List<GrnOption>> grns(String ws) async {
    final res = await _api.get(
      '/api/workspaces/$ws/grns',
      query: {'page': 0, 'size': 100},
    );
    if (res is! Map || res['success'] == false) {
      throw ApiException(_msg(res, 'Failed to load GRNs'));
    }
    return [
      for (final g in _maps(res['data']))
        GrnOption(_int(g['id']) ?? 0, _str(g['vendorName'])),
    ];
  }

  Future<List<GrnBatch>> grnBatches(String ws, int grnId) async {
    final res = await _api.get(
      '${_base(ws)}/rtv/returnable-batches',
      query: {'grnId': grnId},
    );
    final list = res is Map ? res['data'] : res;
    if (list is! List) {
      throw ApiException(_msg(res, 'Failed to load returnable batches'));
    }
    return [
      for (final b in _maps(list))
        GrnBatch(
          grnItemId: _int(b['grnItemId']) ?? 0,
          batchId: _int(b['batchId']) ?? 0,
          product: _str(b['productName']),
          batchNumber: _str(b['batchNumber']),
          expiry: parseApiTime(b['expiryDate']),
          rate: _num(b['purchaseRate']),
          returnable: _num(b['returnableQuantity']),
        ),
    ];
  }

  Future<SupplierReturn> createSupplierReturn(
    String ws,
    Map<String, Object?> body,
  ) async => supplierReturnFromJson(
    _one(
      await _api.post('${_base(ws)}/rtv', data: body),
      'Failed to create return',
    ),
  );

  static ReturnPage<T> _page<T>(
    Object? res,
    T Function(Map<String, dynamic>) parse,
    String fallback,
  ) {
    if (res is! Map || res['success'] == false || res['data'] is! List) {
      throw ApiException(_msg(res, fallback));
    }
    final rows = [for (final m in _maps(res['data'])) parse(m)];
    return ReturnPage(
      rows,
      _int(res['total']) ?? rows.length,
      _int(res['lastPage']) ?? 1,
    );
  }

  /// `res.data || res` for a single record.
  static Map<String, dynamic> _one(Object? res, String fallback) {
    if (res is Map && res['success'] == false) {
      throw ApiException(_msg(res, fallback));
    }
    final d = res is Map && res['data'] is Map ? res['data'] : res;
    if (d is! Map) throw ApiException(_msg(res, fallback));
    return Map<String, dynamic>.from(d);
  }

  static String _msg(Object? res, String fallback) {
    final m = res is Map ? _str(res['message']) : '';
    return m.isEmpty ? fallback : m;
  }
}

ClientReturn clientReturnFromJson(Map<String, dynamic> j) {
  final stock = _str(j['stockHandling']);
  return ClientReturn(
    id: _int(j['id']) ?? 0,
    number: _str(j['returnNumber']),
    invoiceId: _int(j['parentInvoiceId']) ?? _int(j['invoiceId']),
    invoiceNumber: _str(j['invoiceNumber']),
    clientName: titleName(_str(j['clientName'])),
    date: parseApiTime(j['returnDate']),
    action: _str(j['action']),
    status: _str(j['status']),
    reason: _str(j['reason']),
    notes: _str(j['notes']),
    stockLabel: stock == 'NOT_APPLICABLE'
        ? 'Not Applicable'
        : stock == 'NOT_RESTOCKED'
        ? 'Not Restocked'
        : j['restockSellable'] == true
        ? 'Restocked'
        : 'Damaged',
    amount: _num(j['settlementAmount'] ?? j['totalAmount']),
    itemCount: _int(j['itemCount']) ?? 0,
    refundMode: _words(_str(j['refundMode'])),
    reference: _str(j['referenceId']),
    advanceRefund: _num(j['advanceRefundAmount']),
    regularRefund: _num(j['regularRefundAmount']),
    items: [
      for (final i in _maps(j['items']))
        ClientReturnItem(
          id: _int(i['id']) ?? 0,
          name: _itemName(i),
          service: i['itemType'] == 'SERVICE',
          batchNumber: _str(i['batchNumber']),
          quantity: _num(i['quantity']),
          unitRefund: _num(i['unitRefund']),
          total: _num(i['totalAmount']),
        ),
    ],
    receipts: [
      for (final p in _maps(j['refundPayments']))
        RefundReceipt(
          method: () {
            final parts = <String>[];
            for (final v in [p['paymentSourceName'], p['paymentModeName']]) {
              final s = _str(v);
              if (s.isNotEmpty && !parts.contains(s)) parts.add(s);
            }
            return parts.isNotEmpty
                ? parts.join(' · ')
                : _words(_str(p['refundMode']));
          }(),
          entity: _str(p['billingEntityName']),
          amount: _num(p['amount']),
          reference: _str(p['referenceId']),
          receiptId: _int(p['receiptId']),
          receiptNumber: _str(p['receiptNumber']),
          receiptType: _str(p['receiptType']),
        ),
    ],
  );
}

SupplierReturn supplierReturnFromJson(Map<String, dynamic> j) => SupplierReturn(
  id: _int(j['id']) ?? 0,
  number: _str(j['returnNumber']),
  grnId: _int(j['grnId']) ?? 0,
  invoiceNo: _str(j['invoiceNo']),
  vendorName: _str(j['vendorName']),
  date: parseApiTime(j['returnDate']),
  settlement: _str(j['settlement']),
  status: _str(j['status']),
  reason: _str(j['reason']),
  notes: _str(j['notes']),
  pickupDate: parseApiTime(j['expectedPickupDate']),
  amount: _num(j['totalAmount']),
  itemCount: _int(j['itemCount']) ?? 0,
  items: [
    for (final i in _maps(j['items']))
      RtvItem(
        id: _int(i['id']) ?? 0,
        product: _str(i['productName']),
        batchNumber: _str(i['batchNumber']),
        quantity: _num(i['quantity']),
        unitCost: _num(i['unitCost']),
        total: _num(i['totalAmount']),
      ),
  ],
);

EligibleInvoice _eligible(Map<String, dynamic> j) {
  final breakup = _map(j['paymentBreakup']);
  final mode = j['paymentMode'];
  final refundable = _num(j['availableRefundAmount']);
  final advance = _num(j['availableAdvanceRefundAmount']);
  return EligibleInvoice(
    id: _int(j['id']) ?? 0,
    number: _str(j['invoiceNumber']),
    clientName: titleName(_str(_map(j['customer'])?['name'])),
    issueDate: parseApiTime(j['issueDate']),
    total: j['salePrice'] == null ? null : _num(j['salePrice']),
    bookingId: _str(j['appointmentBookingId']),
    petName: titleName(_str(_map(j['pet'])?['name'])),
    refundable: refundable,
    advanceRefundable: advance,
    totalRefundable: j['totalRefundableAmount'] == null
        ? refundable + advance
        : _num(j['totalRefundableAmount']),
    creditNoteAvailable: _num(j['availableCreditNoteAmount']),
    canRefund: j['canRefund'] == true,
    canRefundIncludingAdvance: j['canRefundIncludingAdvance'] == true,
    canRefundAdvanceOnly: j['canRefundAdvanceOnly'] == true,
    canCreditNote: j['canIssueCreditNote'] == true,
    canNoRefund: j['canReturnWithoutRefund'] == true,
    paymentModes: j['paymentModes'] is List
        ? [for (final m in j['paymentModes'] as List) '$m']
        : [
            if (mode is String && mode.isNotEmpty) mode,
            if (mode is Map && _str(mode['Name']).isNotEmpty)
              _str(mode['Name']),
          ],
    paidAmount: breakup?['paidAmount'] == null
        ? null
        : _num(breakup!['paidAmount']),
    creditApplied: _num(breakup?['creditApplied']),
  );
}

String _sourceLabel(Map<String, dynamic> s) {
  final details = _map(s['details']);
  return [
    s['nickname'],
    s['paymentModeName'],
    details?['upiId'] ?? details?['upiVpa'] ?? details?['vpa'],
  ].map(_str).where((x) => x.isNotEmpty).join(' · ');
}

String _itemName(Map<String, dynamic> i) {
  final n = _str(i['itemName']);
  if (n.isNotEmpty) return titleName(n);
  final p = _str(i['productName']);
  return p.isNotEmpty ? titleName(p) : 'Item';
}

List<Map<String, dynamic>> _maps(Object? v) => [
  for (final e in (v is List ? v : const []))
    if (e is Map) Map<String, dynamic>.from(e),
];
Map<String, dynamic>? _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : null;
int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
String _str(Object? v) => v == null ? '' : '$v';

final returnsApiProvider = Provider<ReturnsApi?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : ReturnsApi(api);
});
