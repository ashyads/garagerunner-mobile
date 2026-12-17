import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_config.dart';
import '../../core/api/api_client.dart';
import '../../core/api/api_time.dart';
import '../../core/names.dart';

/// One row of the Invoices list (`InvoiceListItem`).
class InvoiceRow {
  const InvoiceRow({
    required this.id,
    required this.number,
    required this.status,
    required this.amount,
    this.customerName = '',
    this.customerPhone = '',
    this.petName = '',
    this.petBreed = '',
    this.bookingId = '',
    this.appointmentDate,
    this.createdAt,
    this.paymentModes = '',
    this.generatedBy = '',
    this.rawStatus = '',
    this.countryCode = '',
    this.petType = '',
    this.paid = 0,
    this.due = 0,
    this.credit = 0,
    this.canEdit = false,
    this.canNullify = false,
    this.canDelete = false,
    this.canRefund = false,
    this.canReceivePayment = false,
    this.parentId,
  });

  final int id;
  final String number;

  /// The API's `statusLabel` ("Paid", "Partially Paid", "Due", "Draft"...).
  final String status;
  final double amount;
  final String customerName;
  final String customerPhone;
  final String petName;
  final String petBreed;
  final String bookingId;
  final DateTime? appointmentDate;
  final DateTime? createdAt;

  /// How it was paid (`invoicePaymentModeLabel`).
  final String paymentModes;
  final String generatedBy;

  /// `status` as the API keeps it ("Draft", "Generated", "Nullified"...).
  final String rawStatus;
  final String countryCode;
  final String petType;

  /// `paymentBreakup`: paid now, left due, client credit used.
  final double paid;
  final double due;
  final double credit;

  /// `flowStatus`: what the server allows for this invoice.
  final bool canEdit;
  final bool canNullify;
  final bool canDelete;
  final bool canRefund;
  final bool canReceivePayment;
  final int? parentId;

  bool get isDraft => rawStatus.toLowerCase() == 'draft';

  /// Nullified invoices are read-only (`invoiceIsReadOnly`).
  bool get readOnly =>
      rawStatus.toLowerCase() == 'nullified' ||
      status.toLowerCase() == 'nullified';

  bool get anonymous =>
      customerName.isEmpty || customerName.toLowerCase() == 'anonymous';
}

/// One row of the Receipts tab (`ManagedReceipt`).
class ReceiptRow {
  const ReceiptRow({
    required this.id,
    required this.number,
    required this.amount,
    required this.kind,
    this.date,
    this.clientName = '',
    this.invoices = '',
    this.method = '',
    this.receivedIn = '',
    this.voided = false,
    this.recordType = '',
  });

  final int id;
  final String number;
  final double amount;

  /// The server's `receiptType` (PAYMENT, REFUND, ...); empty on old rows.
  final String recordType;

  /// `getReceiptTypeInfo`: Refund, Credit note, Dues or Invoice.
  final String kind;
  final DateTime? date;
  final String clientName;

  /// "#INV-1, #INV-2" or "—".
  final String invoices;
  final String method;
  final String receivedIn;
  final bool voided;

  bool get isRefund => kind == 'Refund';
}

/// `GET /invoices/{id}/nullify/preview`.
class NullifyPreview {
  const NullifyPreview({
    required this.invoiceNumber,
    required this.paymentsToSettle,
    required this.dueToClear,
    required this.advanceToRestore,
    required this.entities,
    required this.receipts,
    required this.canCreateAdvance,
    required this.refundOptions,
    required this.fingerprint,
  });

  final String invoiceNumber;
  final double paymentsToSettle;
  final double dueToClear;
  final double advanceToRestore;
  final List<(String, double)> entities;
  final List<String> receipts;
  final bool canCreateAdvance;

  /// "source:ID" / "mode:ID" → label, as the web's refund select.
  final List<(String, String)> refundOptions;
  final String fingerprint;
}

class InvoicePage {
  const InvoicePage(
    this.rows, {
    required this.page,
    required this.lastPage,
    required this.total,
  });
  final List<InvoiceRow> rows;

  /// 1-based.
  final int page;
  final int lastPage;
  final int total;
}

class InvoicesApi {
  const InvoicesApi(this._api);
  final ApiClient _api;

  /// `fetchReceipts`: the Invoices page's list. [page] is 1-based; the API
  /// takes it 0-based.
  Future<InvoicePage> list(
    String ws, {
    int page = 1,
    int size = 20,
    String search = '',
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _api.get(
      Endpoints.invoiceReceipts(ws),
      query: {
        'page': '${page > 0 ? page - 1 : 0}',
        'size': '$size',
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (from != null) 'startDate': apiDate(from),
        if (to != null) 'endDate': apiDate(to),
      },
    );
    final m = _map(res);
    if (m['success'] == false) {
      throw ApiException(
        _str(m['message']).isEmpty
            ? 'Could not load invoices.'
            : _str(m['message']),
      );
    }
    return InvoicePage(
      [for (final r in _maps(m['data'])) ?invoiceRowFromJson(r)],
      page: _int(m['currentPage']) ?? page,
      lastPage: _int(m['lastPage']) ?? page,
      total: _int(m['total']) ?? 0,
    );
  }
}

extension InvoiceActionsApi on InvoicesApi {
  /// `fetchManagedReceipts` (the Receipts tab). [page] is 1-based.
  Future<({List<ReceiptRow> rows, int page, int lastPage, int total})> receipts(
    String ws, {
    int page = 1,
    int size = 20,
    String search = '',
    DateTime? from,
    DateTime? to,
  }) async {
    final m = _map(
      await _api.get(
        Endpoints.posReceipts(ws),
        query: {
          'page': '${page > 0 ? page - 1 : 0}',
          'size': '$size',
          'sort': 'generatedOn,desc',
          if (search.trim().isNotEmpty) 'search': search.trim(),
          if (from != null) 'startDate': apiDate(from),
          if (to != null) 'endDate': apiDate(to),
        },
      ),
    );
    if (m['success'] == false || m['data'] is! List) {
      throw ApiException(
        _str(m['message']).isEmpty
            ? 'The receipts request could not be completed.'
            : _str(m['message']),
      );
    }
    return (
      rows: [for (final r in _maps(m['data'])) ?receiptRowFromJson(r)],
      page: _int(m['currentPage']) ?? page,
      lastPage: _int(m['lastPage']) ?? page,
      total: _int(m['total']) ?? 0,
    );
  }

  /// Discards a draft invoice (`deleteInvoice`).
  Future<void> deleteInvoice(String ws, int id) async {
    _check(
      await _api.delete(Endpoints.invoice(ws, id)),
      'Failed to discard draft',
    );
  }

  /// The full invoice (`getInvoiceById`), raw.
  Future<Map<String, dynamic>> invoice(String ws, int id) async {
    final m = _check(
      await _api.get(Endpoints.invoice(ws, id)),
      'Failed to load invoice details',
    );
    return _map(m['data']);
  }

  Future<NullifyPreview> nullifyPreview(String ws, int id) async {
    final m = _check(
      await _api.get(Endpoints.invoiceNullifyPreview(ws, id)),
      'Could not load nullification details',
    );
    final d = m['data'] is Map ? _map(m['data']) : m;
    return NullifyPreview(
      invoiceNumber: _str(d['invoiceNumber']),
      paymentsToSettle: _num(d['paymentsToSettle']) ?? 0,
      dueToClear: _num(d['dueToClear']) ?? 0,
      advanceToRestore: _num(d['advanceToRestore']) ?? 0,
      entities: [
        for (final e in _maps(d['entities']))
          (_str(e['invoiceNumber']), _num(e['amount']) ?? 0),
      ],
      receipts: [for (final r in _list(d['receipts'])) _str(r)],
      canCreateAdvance: d['canCreateAdvance'] == true,
      refundOptions: [
        for (final x in _maps(d['refundSources']))
          ('source:${_str(x['id'])}', _str(x['label'])),
        for (final x in _maps(d['refundModes']))
          ('mode:${_str(x['id'])}', _str(x['label'])),
      ],
      fingerprint: _str(d['fingerprint']),
    );
  }

  /// `confirmInvoiceNullification`.
  Future<void> nullify(String ws, int id, Map<String, dynamic> body) async {
    _check(
      await _api.put(Endpoints.invoiceNullify(ws, id), data: body),
      'Could not nullify invoice',
    );
  }

  /// `voidAndReplaceInvoicePayment`: voids a receipt and records the same
  /// payment against another source.
  Future<void> voidAndReplacePayment(
    String ws,
    int invoiceId,
    int paymentId, {
    required int paymentSourceId,
    required String reason,
    String reference = '',
  }) async {
    _check(
      await _api.post(
        Endpoints.voidAndReplacePayment(ws, invoiceId, paymentId),
        data: {
          'paymentSourceId': paymentSourceId,
          'reason': reason,
          if (reference.isNotEmpty) 'transactionReference': reference,
        },
      ),
      'Unable to correct the payment receipt.',
    );
  }

  /// `fetchReceiptDocument` / `fetchReceiptDocumentByNumber`, raw. Loads
  /// by id when the row has a record type, else by receipt number.
  Future<Map<String, dynamic>> receiptDetail(
    String ws, {
    int? id,
    String recordType = '',
    String number = '',
  }) async {
    final byId = id != null && receiptRecordTypes.contains(recordType);
    final m = _check(
      byId
          ? await _api.get(
              Endpoints.receipt(ws, id),
              query: {'receiptType': recordType},
            )
          : await _api.get(
              Endpoints.receiptByNumber(ws, number.replaceFirst('#', '')),
            ),
      'The receipts request could not be completed.',
    );
    if (m['data'] is! Map) {
      throw const ApiException('The receipts request could not be completed.');
    }
    return _map(m['data']);
  }

  /// `shareReceipt`: sends the receipt on one channel.
  Future<void> shareReceipt(
    String ws,
    String number, {
    bool sms = false,
    bool email = false,
    bool whatsApp = false,
    bool push = false,
  }) async {
    _check(
      await _api.post(
        Endpoints.shareReceipt(ws, number.replaceFirst('#', '')),
        data: {
          'sendOnSMS': sms,
          'sendOnEmail': email,
          'sendOnWhatsApp': whatsApp,
          'sendOnPush': push,
        },
      ),
      'Share failed.',
    );
  }

  /// `shareInvoice`: sends the invoice (and/or prescription) on one
  /// channel.
  Future<void> shareInvoice(
    String ws,
    int id, {
    bool sms = false,
    bool email = false,
    bool whatsApp = false,
    bool push = false,
    bool invoice = true,
    bool rx = false,
  }) async {
    _check(
      await _api.put(
        Endpoints.shareInvoice(ws, id),
        data: {
          'sendOnSMS': sms,
          'sendOnEmail': email,
          'sendOnWhatsApp': whatsApp,
          'sendOnPush': push,
          'shareInvoice': invoice,
          'shareRx': rx,
        },
      ),
      'Share failed.',
    );
  }

  /// `previewInvoiceEdit`: what saving [request] would change.
  Future<InvoiceEditPreview> editPreview(
    String ws,
    int id,
    Map<String, dynamic> request,
  ) async {
    final m = _check(
      await _api.post(Endpoints.invoiceEditPreview(ws, id), data: request),
      'Could not review the invoice edit',
    );
    if (m['data'] is! Map) {
      throw const ApiException('Could not review the invoice edit');
    }
    return invoiceEditPreviewFromJson(_map(m['data']));
  }

  /// `confirmInvoiceEdit`: saves a reviewed edit. Returns the invoice id.
  Future<int?> editConfirm(
    String ws,
    int id,
    Map<String, dynamic> request,
  ) async {
    final m = _check(
      await _api.post(Endpoints.invoiceEditConfirm(ws, id), data: request),
      'Could not confirm the invoice edit',
    );
    return _int(_map(m['data'])['id']);
  }

  /// `fetchInvoiceEditHistory`: every edit saved through review.
  Future<List<InvoiceEditRecord>> editHistory(String ws, int id) async {
    final m = _check(
      await _api.get(Endpoints.invoiceEditHistory(ws, id)),
      'Could not load invoice edit history',
    );
    if (m['data'] is! List) {
      throw const ApiException('Could not load invoice edit history');
    }
    return [for (final e in _maps(m['data'])) invoiceEditRecordFromJson(e)];
  }

  /// `updateInvoice`: saves an invoice without the edit workflow (drafts
  /// and older invoices).
  Future<void> updateInvoice(
    String ws,
    int id,
    Map<String, dynamic> body,
  ) async {
    _check(
      await _api.put(Endpoints.invoice(ws, id), data: body),
      'Failed to update invoice',
    );
  }

  static Map<String, dynamic> _check(Object? res, String fallback) {
    final m = _map(res);
    if (m['success'] == false) {
      throw ApiException(
        _str(m['message']).isEmpty ? fallback : _str(m['message']),
      );
    }
    return m;
  }
}

/// `invoiceHasRestockProducts`: an active product line on the invoice.
bool invoiceHasProducts(Map<String, dynamic> inv) {
  bool nullified(Object? s) => _str(s).toLowerCase() == 'nullified';
  if (inv['deletedAt'] != null || nullified(inv['status'])) return false;
  final active = {
    for (final c in _maps(inv['childInvoices']))
      if (c['deletedAt'] == null && !nullified(c['status'])) _str(c['id']),
  };
  bool belongs(Map<String, dynamic> row) =>
      row['billingInvoiceId'] == null ||
      _str(row['billingInvoiceId']) == _str(inv['id']) ||
      active.contains(_str(row['billingInvoiceId']));
  final rows = [
    ..._maps(inv['details']),
    ..._maps(inv['products']),
    for (final c in _maps(inv['childInvoices']))
      if (active.contains(_str(c['id']))) ..._maps(c['details']),
  ];
  return rows.any((r) {
    if (r['deletedAt'] != null || !belongs(r)) return false;
    final q = _num(r['quantity']);
    if (q != null && q <= 0) return false;
    final kind = _str(r['type']).toLowerCase();
    final model = _str(r['modelType']).toLowerCase();
    if (kind == 'service' ||
        model == 'service' ||
        model == 'appointmentservice') {
      return false;
    }
    return kind == 'product' ||
        model.contains('product') ||
        r['product'] is Map;
  });
}

ReceiptRow? receiptRowFromJson(Map<String, dynamic> r) {
  final id = _int(r['id']);
  if (id == null) return null;
  final kind = _str(r['receiptKind']);
  final type = _str(r['receiptType']);
  final label = _str(r['receiptLabel']).toLowerCase();
  final String typeLabel;
  if (kind == 'REFUND' || type == 'REFUND' || label.contains('refund')) {
    typeLabel = 'Refund';
  } else if (kind == 'ADVANCE' ||
      type == 'ADVANCE' ||
      label.contains('advance') ||
      label.contains('credit')) {
    typeLabel = 'Credit note';
  } else {
    final invoice =
        label == 'invoice' ||
        (label.isEmpty && (type == 'PAYMENT' || type == 'PAYMENT_GROUP'));
    typeLabel = invoice ? 'Invoice' : 'Dues';
  }
  final numbers = _list(r['invoiceNumbers']).isNotEmpty
      ? [for (final n in _list(r['invoiceNumbers'])) _str(n)]
      : [_str(r['invoiceNumber'])];
  final refs = numbers.where((n) => n.isNotEmpty).map((n) => '#$n').join(', ');
  return ReceiptRow(
    id: id,
    number: _str(r['receiptNumber']),
    amount: _num(r['amount']) ?? 0,
    kind: typeLabel,
    date: parseApiTime(r['reissuedAt'] ?? r['generatedOn']),
    clientName: titleName(_str(_map(r['client'])['name'])),
    invoices: refs.isEmpty ? '—' : refs,
    method: _str(r['method']),
    receivedIn: _str(r['receivedIn']),
    voided: _str(r['documentStatus']) == 'Voided',
    recordType: type,
  );
}

/// `receiptRecordTypes`: types a receipt can be loaded by id with.
const receiptRecordTypes = {
  'PAYMENT',
  'PAYMENT_GROUP',
  'ADVANCE',
  'RECEIVE_PAYMENT',
  'REFUND',
  'CLIENT_RETURN_REFUND',
  'RECEIPT_REVISION',
};

final invoicesApiProvider = Provider<InvoicesApi?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : InvoicesApi(api);
});

InvoiceRow? invoiceRowFromJson(Map<String, dynamic> r) {
  final id = _int(r['id']);
  if (id == null) return null;
  final customer = _map(r['customer']);
  final pet = _map(r['pet']);
  final breed = pet['breed'];
  return InvoiceRow(
    id: id,
    number: _str(r['invoiceNumber']).isEmpty ? '$id' : _str(r['invoiceNumber']),
    status: _str(r['statusLabel']).isNotEmpty
        ? _str(r['statusLabel'])
        : _str(r['status']),
    amount: _num(r['salePrice']) ?? 0,
    customerName: titleName(_str(customer['name'])),
    customerPhone: _str(customer['phone']),
    petName: titleName(_str(pet['name'])),
    petBreed: titleName(breed is Map ? _str(breed['name']) : _str(breed)),
    bookingId: _str(r['appointmentBookingId']),
    appointmentDate: parseApiTime(r['appointmentDate']),
    createdAt: parseApiTime(r['createdAt'] ?? r['issueDate']),
    paymentModes: paymentModesLabel(r),
    generatedBy: titleName(_str(r['generatedBy'])),
    rawStatus: _str(r['status']),
    countryCode: _str(customer['countryCode']),
    petType: titleName(_str(pet['type'])),
    paid: _num(_map(r['paymentBreakup'])['paidAmount']) ?? 0,
    due: _num(_map(r['paymentBreakup'])['dueAmount']) ?? 0,
    credit: _num(_map(r['paymentBreakup'])['creditApplied']) ?? 0,
    canEdit: _map(r['flowStatus'])['canEdit'] == true,
    canNullify: _map(r['flowStatus'])['canNullify'] == true,
    canDelete: _map(r['flowStatus'])['canDelete'] == true,
    canRefund: _map(r['flowStatus'])['canRefund'] == true,
    canReceivePayment: _map(r['flowStatus'])['canReceivePayment'] == true,
    parentId: _int(r['parentId']),
  );
}

/// `invoicePaymentModeLabel`: the methods, with "Advance Amount" first
/// when client credit paid part of it.
String paymentModesLabel(Map<String, dynamic> r) {
  final mode = r['paymentMode'];
  final methods = _list(r['paymentModes']).isNotEmpty
      ? [for (final x in _list(r['paymentModes'])) _str(x)]
      : _str(r['paymentModeName']).isNotEmpty
      ? [_str(r['paymentModeName'])]
      : mode is String && mode.isNotEmpty
      ? [mode]
      : mode is Map && _str(mode['Name']).isNotEmpty
      ? [_str(mode['Name'])]
      : <String>[];
  final breakup = _map(r['paymentBreakup']);
  if (!((_num(breakup['creditApplied']) ?? 0) > 0)) {
    return methods.isEmpty ? '-' : methods.join(', ');
  }
  final paid = _num(breakup['paidAmount']);
  if (paid != null && paid <= 0) return 'Advance Amount';
  const advance = {
    'advance amount',
    'advance',
    'advance payment',
    'client advance',
    'credit note',
    'credit',
    'advance / credit',
  };
  final recorded = {
    for (final x in methods)
      if (x.trim().isNotEmpty &&
          x.trim() != '-' &&
          !advance.contains(x.trim().toLowerCase()))
        x.trim(),
  };
  return ['Advance Amount', ...recorded].join(', ');
}

// ── Invoice edit review (`InvoiceEditPreview`) ───────────

/// One billing entity in an edit preview.
class InvoiceEditEntity {
  const InvoiceEditEntity({
    required this.id,
    required this.name,
    this.previousTotal = 0,
    this.total = 0,
    this.advanceApplied = 0,
    this.advanceRestored = 0,
    this.paymentsKept = 0,
    this.newPayment = 0,
    this.due = 0,
    this.excess = 0,
    this.disposition,
  });

  final int id;
  final String name;
  final double previousTotal;
  final double total;
  final double advanceApplied;
  final double advanceRestored;
  final double paymentsKept;
  final double newPayment;
  final double due;

  /// Paid earlier beyond the new total; needs a refund or client advance.
  final double excess;

  /// `CLIENT_ADVANCE` or `CASH_REFUND` once chosen.
  final String? disposition;
}

/// One before/after line of an edit preview.
typedef InvoiceEditChange = ({String label, String before, String after});

class InvoiceEditPreview {
  const InvoiceEditPreview({
    required this.version,
    required this.fingerprint,
    this.changeCategory = 'REVIEW_REQUIRED',
    this.readyToConfirm = false,
    this.validationMessages = const [],
    this.entities = const [],
    this.changes = const [],
  });

  final String version;
  final String fingerprint;

  /// `NONE`, `NOTES_ONLY` or `REVIEW_REQUIRED`.
  final String changeCategory;
  final bool readyToConfirm;
  final List<String> validationMessages;
  final List<InvoiceEditEntity> entities;
  final List<InvoiceEditChange> changes;

  bool get unchanged => changeCategory == 'NONE';
}

InvoiceEditPreview invoiceEditPreviewFromJson(Map<String, dynamic> d) =>
    InvoiceEditPreview(
      version: _str(d['version']),
      fingerprint: _str(d['fingerprint']),
      changeCategory: _or(_str(d['changeCategory']), 'REVIEW_REQUIRED'),
      readyToConfirm: d['readyToConfirm'] == true,
      validationMessages: [
        for (final m
            in d['validationMessages'] is List
                ? d['validationMessages'] as List
                : const [])
          if (_str(m).isNotEmpty) _str(m),
      ],
      entities: [
        for (final e in _maps(d['entities']))
          InvoiceEditEntity(
            id: _int(e['billingEntityId']) ?? 0,
            name: _or(_str(e['name']), 'Billing entity'),
            previousTotal: _num(e['previousTotal']) ?? 0,
            total: _num(e['total']) ?? 0,
            advanceApplied: _num(e['advanceApplied']) ?? 0,
            advanceRestored: _num(e['advanceRestored']) ?? 0,
            paymentsKept: _num(e['paymentsKept']) ?? 0,
            newPayment: _num(e['newPayment']) ?? 0,
            due: _num(e['due']) ?? 0,
            excess: _num(e['excess']) ?? 0,
            disposition: _str(e['disposition']).isEmpty
                ? null
                : _str(e['disposition']),
          ),
      ],
      changes: [
        for (final c in _maps(d['changes']))
          (
            label: _str(c['label']),
            before: _str(c['before']),
            after: _str(c['after']),
          ),
      ],
    );

/// The number people know an invoice by. A saved invoice is a parent
/// grouping one child invoice per billing entity; the list shows the
/// children's numbers, while the parent carries an internal number of its
/// own (`formatDueInvoiceNumbers` on the web). Several children read
/// "A, #B", so a leading `#` gives "#A, #B". Nullified children only count
/// when nothing else is left.
String invoiceDisplayNumber(Map<String, dynamic> d) {
  final parent = _str(d['invoiceNumber']);
  final children = [
    for (final c in _maps(d['childInvoices']))
      if (_str(c['id']) != _str(d['id']) && _str(c['invoiceNumber']).isNotEmpty)
        c,
  ];
  bool live(Map<String, dynamic> c) =>
      c['deletedAt'] == null && _str(c['status']).toLowerCase() != 'nullified';
  final shown = children.any(live) ? children.where(live) : children;
  final numbers = {for (final c in shown) _str(c['invoiceNumber'])};
  return numbers.isEmpty ? parent : numbers.join(', #');
}

// ── Invoice edit history (`InvoiceEditHistoryEntry`) ─────

/// A receipt an edit touched: kept as it was, or voided and replaced.
typedef EditReceipt = ({String number, bool replaced});

/// One saved edit of an invoice.
class InvoiceEditRecord {
  const InvoiceEditRecord({
    required this.id,
    this.method = '',
    this.reason = '',
    this.actorId,
    this.actorName = '',
    this.postedAt,
    this.changes = const [],
    this.entities = const [],
    this.receipts = const [],
    this.replacements = const [],
    this.adjustments = const [],
    this.resultingInvoices = const [],
  });

  final int id;

  /// `EDIT_IN_PLACE`, `CANCEL_AND_REISSUE` or `CREDIT_DEBIT_NOTE`.
  final String method;
  final String reason;
  final int? actorId;

  /// Who saved it, when known by name.
  final String actorName;
  final DateTime? postedAt;

  /// What changed, line by line (before → after).
  final List<InvoiceEditChange> changes;
  final List<InvoiceEditEntity> entities;
  final List<EditReceipt> receipts;

  /// Receipts issued in place of voided ones.
  final List<String> replacements;

  /// Credit / debit note numbers.
  final List<String> adjustments;
  final List<String> resultingInvoices;

  /// "Edit in Place", "Cancel and Reissue", "Credit Debit Note".
  String get methodLabel {
    const small = {'and', 'in', 'of', 'on', 'or', 'to'};
    final words = method.toLowerCase().split('_').where((w) => w.isNotEmpty);
    return [
      for (final (i, w) in words.indexed)
        i > 0 && small.contains(w) ? w : w[0].toUpperCase() + w.substring(1),
    ].join(' ');
  }
}

InvoiceEditRecord invoiceEditRecordFromJson(Map<String, dynamic> d) {
  final preview = _map(d['preview']);
  final result = _map(d['result']);
  List<String> strings(Object? v) => [
    if (v is List)
      for (final x in v)
        if (_str(x).isNotEmpty) _str(x),
  ];
  final resulting = strings(d['resultingInvoiceNumbers']);
  return InvoiceEditRecord(
    id: _int(d['id']) ?? 0,
    method: _str(d['method']),
    reason: _str(d['reason']),
    actorId: _int(d['actorId']),
    postedAt: parseApiTime(d['postedAt']),
    entities: invoiceEditPreviewFromJson(preview).entities,
    receipts: [
      for (final r in _maps(preview['receipts']))
        if (_str(r['receiptNumber']).isNotEmpty)
          (
            number: _str(r['receiptNumber']),
            replaced:
                _or(_str(r['documentAction']), _str(r['action'])) == 'REPLACE',
          ),
    ],
    replacements: [
      ...strings(result['replacedReceiptNumbers']),
      if (_str(result['receiptNumber']).isNotEmpty)
        _str(result['receiptNumber']),
    ],
    adjustments: strings(result['adjustmentNumbers']),
    resultingInvoices: resulting.isNotEmpty
        ? resulting
        : [
            if (_str(result['invoiceNumber']).isNotEmpty)
              _str(result['invoiceNumber']),
          ],
  );
}

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

List<Object?> _list(Object? v) => v is List ? v : const [];

List<Map<String, dynamic>> _maps(Object? v) => [
  for (final e in _list(v))
    if (e is Map) Map<String, dynamic>.from(e),
];

String _str(Object? v) => v == null ? '' : '$v'.trim();

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

double? _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

String _or(String s, String fallback) => s.isEmpty ? fallback : s;
