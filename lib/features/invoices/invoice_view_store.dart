import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_time.dart';
import '../../core/names.dart';
import '../appointments/appointments_api.dart' show AppointmentChannel;
import '../auth/auth_store.dart';
import '../checkout/checkout_api.dart';
import '../checkout/checkout_store.dart' show DiscountType, PaymentSource;
import 'invoices_api.dart';
import 'invoices_store.dart';
import 'receipt_view_store.dart' show ShareChannel;

/// One line of a saved invoice (`details[]`), with checkout's math:
/// totals are tax inclusive, discounts fixed or a percentage of the gross.
class InvoiceLine {
  const InvoiceLine({
    required this.name,
    required this.isProduct,
    required this.entityId,
    this.qty = 1,
    this.rate = 0,
    this.discount = 0,
    this.discountType = DiscountType.percentage,
    this.gst = 0,
    this.hsn = '',
    this.staffId,
    this.prepaid = false,
    this.mrp,
    this.unit = '',
    this.batch = '',
  });

  final String name;
  final bool isProduct;
  final int? entityId;
  final double qty;
  final double rate;
  final double discount;
  final DiscountType discountType;
  final double gst;
  final String hsn;
  final int? staffId;
  final bool prepaid;

  /// MRP of one unit, when the invoice kept it (services: the rate).
  final double? mrp;
  final String unit;
  final String batch;

  double get gross => math.max(0, qty * rate);

  /// Prepaid lines were paid in the app; no discount applies to them.
  double get discountAmount {
    if (prepaid) return 0;
    final d = discountType == DiscountType.fixed
        ? discount
        : gross * discount / 100;
    return d.clamp(0, gross).toDouble();
  }

  double get total => gross - discountAmount;

  double gstAmount(bool isGst) => isGst ? total * gst / (100 + gst) : 0;

  /// Total less the GST in it.
  double net(bool isGst) => math.max(0, total - gstAmount(isGst));
}

/// A billing entity's part of the invoice (`childInvoices[]`).
class InvoiceEntity {
  const InvoiceEntity({
    required this.id,
    required this.name,
    required this.isGst,
    this.number = '',
    this.balanceDue = 0,
    this.nullified = false,
    this.advanceApplied = 0,
    this.discountTotal = 0,
    this.invoiceId,
  });

  final int id;

  /// This entity's own (child) invoice.
  final int? invoiceId;
  final String name;
  final bool isGst;
  final String number;
  final double balanceDue;
  final bool nullified;
  final double advanceApplied;

  /// Line discounts plus this entity's share of the overall discount.
  final double discountTotal;
}

/// A recorded payment, labelled as the web's view mode does.
class InvoicePayment {
  const InvoicePayment({
    required this.id,
    required this.label,
    required this.amount,
    this.status = 'completed',
    this.sourceId,
    this.entityIds = const {},
    this.combined = false,
    this.multiSource = false,
    this.reference = '',
    this.date,
  });

  final int id;
  final String label;

  /// Signed as shown: refunds negative.
  final double amount;
  final String status;
  final int? sourceId;

  /// The entities this payment went to (its allocations when combined).
  final Set<int> entityIds;
  final bool combined;
  final bool multiSource;
  final String reference;
  final DateTime? date;

  bool get voided => status == 'voided';
  bool get refunded => status == 'refunded';
  bool get completed => status == 'completed';
}

class InvoiceView {
  const InvoiceView({
    required this.id,
    this.number = '',
    this.status = '',
    this.statusLabel = '',
    this.clientName = '',
    this.clientPhone = '',
    this.petName = '',
    this.petBreed = '',
    this.petSpecies = '',
    this.channel = '',
    this.issueDate,
    this.issueHasTime = true,
    this.createdAt,
    this.notes = '',
    this.entities = const [],
    this.lines = const [],
    this.payments = const [],
    this.nullified = false,
    this.readOnly = false,
    this.nullifyReason = '',
    this.flowCanEdit = false,
    this.hasEditHistory = false,
    this.editNote = '',
    this.clientEmail = '',
    this.pdf = '',
    this.entityPdfs = const {},
    this.hasRx = false,
    this.shareable = false,
  });

  final String clientEmail;

  /// Public link to the invoice PDF (`downloadUrl`).
  final String pdf;

  /// Each child invoice's PDF, by its invoice id (`CHILD_INVOICE`).
  final Map<int, String> entityPdfs;

  /// A prescription can be sent along with it.
  final bool hasRx;

  /// `canShareInvoice`: not nullified, with an active ledger invoice.
  final bool shareable;

  /// The PDF for [e]: its own invoice, else the whole invoice.
  String pdfOf(InvoiceEntity e) => entityPdfs[e.invoiceId] ?? pdf;

  final int id;
  final String number;
  final String status;
  final String statusLabel;
  final String clientName;
  final String clientPhone;
  final String petName;
  final String petBreed;
  final String petSpecies;
  final String channel;
  final DateTime? issueDate;

  /// False when the server sent the issue date without a time.
  final bool issueHasTime;
  final DateTime? createdAt;
  final String notes;

  /// The visit's day: the issue date, else when the invoice was made.
  DateTime? get visitDate => issueDate ?? createdAt;

  /// The visit's time; a date-only issue date takes the creation time.
  DateTime? get visitTime =>
      issueDate != null && issueHasTime ? issueDate : createdAt;
  final List<InvoiceEntity> entities;
  final List<InvoiceLine> lines;
  final List<InvoicePayment> payments;
  final bool nullified;
  final bool readOnly;
  final String nullifyReason;
  final bool flowCanEdit;
  final bool hasEditHistory;

  /// Why it can't be edited, when there's a reason to show.
  final String editNote;

  /// "Nullified", or the saved status label.
  String get displayStatus => nullified
      ? 'Nullified'
      : [
          statusLabel,
          status,
        ].firstWhere((s) => s.isNotEmpty, orElse: () => 'Generated');

  /// Lines billed to [e]. With a single entity every line belongs to it.
  List<InvoiceLine> linesOf(InvoiceEntity e) =>
      !entities.any((x) => x.id == e.id) && entities.isNotEmpty
      ? const []
      : entities.length <= 1
      ? lines
      : [
          for (final l in lines)
            if (l.entityId == e.id) l,
        ];

  /// The ledger's lines after their own discounts (web: subtotal,
  /// `payableBeforeOverallDiscount`).
  double subtotalOf(InvoiceEntity e) =>
      linesOf(e).fold(0, (a, l) => a + l.total);

  /// The ledger's share of the overall discount: its saved discount total
  /// less the line discounts (`deriveInvoiceDiscountState`).
  double discountOf(InvoiceEntity e) {
    final lineDiscounts = linesOf(e).fold(0.0, (a, l) => a + l.discountAmount);
    final share = e.discountTotal - lineDiscounts;
    return share > 0.005 ? (share * 100).roundToDouble() / 100 : 0;
  }

  double totalOf(InvoiceEntity e) => math.max(0, subtotalOf(e) - discountOf(e));

  double get overallDiscount => entities.fold(0, (a, e) => a + discountOf(e));

  /// Where the overall discount went, as the web's target picker reads.
  String get discountTarget {
    final shared = [
      for (final e in entities)
        if (discountOf(e) > 0) e,
    ];
    if (entities.length <= 1 || shared.isEmpty) return '';
    if (shared.length == 1) return 'Apply to ${shared.single.name}';
    final first = discountOf(shared.first);
    final equal = shared.every((e) => (discountOf(e) - first).abs() < 0.01);
    return equal ? 'Apply to $_both' : 'Set discount on $_both';
  }

  /// Where the due was left.
  String get dueTarget {
    final owing = [
      for (final e in entities)
        if (e.balanceDue > 0.004) e,
    ];
    if (entities.length <= 1) return '';
    return owing.length == 1
        ? 'Apply to ${owing.single.name}'
        : 'Set Due on $_both';
  }

  String get _both => entities.length == 2 ? 'Both' : 'All';

  double get total => entities.isEmpty
      ? lines.fold(0, (a, l) => a + l.total)
      : entities.fold(0, (a, e) => a + totalOf(e));
  double get advanceApplied => entities.fold(0, (a, e) => a + e.advanceApplied);
  double get grandTotal => math.max(0, total - advanceApplied);
  double get due => entities.fold(0, (a, e) => a + e.balanceDue);
}

/// Parses `GET /invoices/{id}` (`getInvoiceById`).
InvoiceView invoiceViewFromJson(Map<String, dynamic> d) {
  final customer = _map(d['customer']);
  final pet = _map(d['pet']);
  final meta = _map(d['meta']);
  final children = _maps(d['childInvoices']);
  final advances = _maps(d['advanceApplications']);

  final entities = <InvoiceEntity>[];
  final seen = <int>{};
  for (final c
      in children.isEmpty && d['billingEntity'] is Map ? [d] : children) {
    final be = _map(c['billingEntity']);
    final id = _int(be['id']);
    if (id == null || !seen.add(id)) continue;
    entities.add(
      InvoiceEntity(
        id: id,
        name: [
          be['displayName'],
          be['tradeName'],
          be['legalName'],
        ].map(_str).firstWhere((s) => s.isNotEmpty, orElse: () => 'Ledger $id'),
        isGst: be['isGst'] == true,
        number: _str(c['invoiceNumber']),
        invoiceId: _int(c['id']),
        balanceDue: _num(c['balanceDue']) ?? 0,
        nullified: c['deletedAt'] != null || _nullified(c['status']),
        discountTotal: _num(c['discountTotal']) ?? 0,
        advanceApplied: advances
            .where((a) => _int(a['billingEntityId']) == id)
            .fold(0, (s, a) => s + (_num(a['amount']) ?? 0)),
      ),
    );
  }

  final lines = [
    for (final l in _maps(d['details']))
      InvoiceLine(
        name: titleName(
          _str(l['name']).isEmpty
              ? (l['modelType'] == 'Product'
                    ? 'Unknown Product'
                    : 'Unknown Service')
              : _str(l['name']),
        ),
        isProduct: l['modelType'] == 'Product',
        entityId:
            _int(l['prepaidBillingEntityId']) ??
            _int(_map(l['billingEntity'])['id']) ??
            _int(l['billingEntityId']),
        qty: _num(l['quantity']) ?? 1,
        rate: _num(l['unitPrice']) ?? 0,
        discount: _num(l['appliedDiscountScale']) ?? 0,
        discountType: _str(l['discountType']).toLowerCase() == 'fixed'
            ? DiscountType.fixed
            : DiscountType.percentage,
        gst: _num(l['taxRatePercent']) ?? 0,
        hsn: l['modelType'] == 'Product'
            ? _str(_map(l['meta'])['hsnCode'])
            : _str(_map(l['meta'])['sacCode']),
        staffId: _int(_map(l['meta'])['teamMemberId']),
        prepaid: l['isPrepaid'] == true,
        mrp: l['modelType'] == 'Product'
            ? _num(l['mrp'] ?? _map(l['meta'])['mrp'])
            : _num(l['unitPrice']),
        unit: _str(_map(l['meta'])['unit'] ?? l['unit']),
        batch: _str(_map(l['meta'])['batchNumber']),
      ),
  ];

  final payments = [
    for (final p in _maps(d['payments']))
      if (_int(p['id']) case final id?) _payment(id, p),
  ];

  final nullified =
      _nullified(d['status']) ||
      _nullified(d['statusLabel']) ||
      _nullified(_map(d['parent'])['status']) ||
      (children.isEmpty && _maps(d['nullifiedChildInvoices']).isNotEmpty);
  final allChildrenGone =
      children.isNotEmpty &&
      children.every((c) => c['deletedAt'] != null || _nullified(c['status']));

  final channel = _str(d['channel']);
  final documents = _maps(d['documents']);
  String link(Map<String, dynamic> doc) => _str(doc['downloadUrl']);
  final mainDoc = documents
      .where((x) => x['documentType'] == 'INVOICE')
      .firstOrNull;
  return InvoiceView(
    id: _int(d['id']) ?? 0,
    number: invoiceDisplayNumber(d),
    status: _str(d['status']),
    statusLabel: _str(d['statusLabel']),
    clientName: titleName(_str(customer['name'])),
    clientPhone: _str(customer['phone'] ?? customer['phoneNumber']),
    petName: titleName(_str(pet['name'])),
    petBreed: titleName(_named(pet['breed'])),
    petSpecies: titleName(_named(pet['species'])),
    channel: AppointmentChannel.fromLabel(channel)?.label ?? channel,
    issueDate: parseApiTime(d['issueDate']),
    issueHasTime: _str(d['issueDate']).length > 10,
    createdAt: parseApiTime(d['createdAt']),
    notes: _str(d['notes']),
    entities: entities,
    lines: lines,
    payments: payments,
    nullified: nullified,
    readOnly: nullified || allChildrenGone,
    nullifyReason: _str(meta['nullifyRemarks']),
    flowCanEdit: _map(d['flowStatus'])['canEdit'] == true,
    clientEmail: _str(customer['email']),
    pdf: [
      if (mainDoc != null) link(mainDoc),
      _str(d['downloadUrl']),
    ].firstWhere((s) => s.isNotEmpty, orElse: () => ''),
    entityPdfs: {
      for (final x in documents)
        if (x['documentType'] == 'CHILD_INVOICE' &&
            _int(x['invoiceId']) != null &&
            link(x).isNotEmpty)
          _int(x['invoiceId'])!: link(x),
    },
    hasRx:
        documents.any((x) => x['documentType'] == 'PRESCRIPTION') ||
        _str(d['rxDownloadUrl']).isNotEmpty,
    shareable:
        !nullified &&
        (children.isEmpty ||
            children.any(
              (c) => c['deletedAt'] == null && !_nullified(c['status']),
            )),
    hasEditHistory:
        d['editWorkflowAvailable'] == true ||
        meta['lastInvoiceEditId'] != null ||
        (meta['relatedReceiptEditIds'] is List &&
            (meta['relatedReceiptEditIds'] as List).isNotEmpty),
  );
}

InvoicePayment _payment(int id, Map<String, dynamic> p) {
  final status = _str(p['status']).toLowerCase().ifEmpty('completed');
  final method = _str(p['paymentMethod']);
  final amount = _num(p['amountPaid']) ?? 0;
  final strategy = _str(p['collectionStrategy']).toUpperCase();
  final combined = strategy == 'COMBINED';
  final label = status == 'refunded'
      ? method.ifEmpty('Refund')
      : '${[p['paymentSourceNickname'], p['paymentMode'], p['paymentMethod']].map(_str).firstWhere((s) => s.isNotEmpty, orElse: () => 'Received')} payment';
  return InvoicePayment(
    id: id,
    label: label,
    amount: method == 'Credit Note'
        ? amount.abs()
        : (status == 'refunded' ? -amount : amount),
    status: status,
    sourceId: _int(p['paymentSourceId']),
    combined: combined,
    multiSource: strategy == 'MULTI_SOURCE',
    entityIds: combined
        ? {for (final a in _maps(p['allocations'])) ?_int(a['billingEntityId'])}
        : {
            ?(_int(p['billingEntityId']) ??
                _int(_map(p['receivingEntity'])['id'])),
          },
    reference: _str(p['transactionReference']),
    date: parseApiTime(p['paymentDate'] ?? p['createdAt']),
  );
}

// ── Store ────────────────────────────────────────────────

/// Invoices the app keeps itself, by id (see `InvoicesSeed`).
final invoiceViewSeedProvider = Provider<InvoiceView? Function(int id)?>(
  (_) => null,
);

/// The edit history of invoices the app keeps itself, by id.
final invoiceEditHistorySeedProvider =
    Provider<List<InvoiceEditRecord> Function(int id)?>((_) => null);

class InvoiceViewState {
  const InvoiceViewState({
    this.loading = true,
    this.error,
    this.invoice,
    this.sources = const {},
    this.ledgers = const [],
  });

  final bool loading;
  final String? error;
  final InvoiceView? invoice;

  /// The workspace's active ledgers, in its order.
  final List<InvoiceEntity> ledgers;

  /// Every ledger, as the web lists them: the invoice's, and the
  /// workspace's other active ledgers with nothing billed to them.
  List<InvoiceEntity> get allEntities {
    final inv = invoice;
    if (inv == null) return const [];
    final billed = {for (final e in inv.entities) e.id: e};
    return [
      for (final l in ledgers) billed[l.id] ?? l,
      for (final e in inv.entities)
        if (!ledgers.any((l) => l.id == e.id)) e,
    ];
  }

  /// Active payment sources of each billing entity (for Correct source).
  final Map<int, List<PaymentSource>> sources;

  /// Sources a payment can be moved to: those of the entities it went to.
  List<PaymentSource> sourcesFor(InvoicePayment p) => [
    for (final id in p.entityIds) ...?sources[id],
  ];
}

/// One open invoice, apart from checkout so viewing never touches a cart.
class InvoiceViewStore extends Notifier<InvoiceViewState> {
  InvoiceViewStore(this.invoiceId);

  final int invoiceId;
  int _request = 0;

  @override
  InvoiceViewState build() {
    Future.microtask(load);
    return const InvoiceViewState();
  }

  ({InvoicesApi api, String ws})? get _remote {
    final api = ref.read(invoicesApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    return api == null || ws == null ? null : (api: api, ws: ws);
  }

  Future<void>? _loading;

  /// Loads the invoice; a call while one is running waits for that one.
  Future<void> load() =>
      _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    if (ref.read(invoiceViewSeedProvider) case final seed?) {
      final inv = seed(invoiceId);
      state = InvoiceViewState(
        loading: false,
        invoice: inv,
        ledgers: inv?.entities ?? const [],
        error: inv == null ? 'This invoice is no longer on file.' : null,
      );
      return;
    }
    final r = _remote;
    if (r == null) {
      state = const InvoiceViewState(
        loading: false,
        error: 'Connect to the internet to view this invoice.',
      );
      return;
    }
    final request = ++_request;
    bool current() => ref.mounted && request == _request;
    state = InvoiceViewState(
      invoice: state.invoice,
      sources: state.sources,
      ledgers: state.ledgers,
    );
    try {
      final raw = await r.api.invoice(r.ws, invoiceId);
      final invoice = invoiceViewFromJson(raw);
      if (!current()) return;
      state = InvoiceViewState(
        loading: false,
        invoice: invoice,
        sources: state.sources,
        ledgers: state.ledgers,
      );
    } on ApiException catch (e) {
      if (!current()) return;
      state = InvoiceViewState(loading: false, error: e.message);
      return;
    } catch (_) {
      if (!current()) return;
      state = const InvoiceViewState(
        loading: false,
        error: 'Failed to load invoice details',
      );
      return;
    }
    // Payment sources only feed Correct source; a failure leaves it hidden.
    final checkout = ref.read(checkoutApiProvider);
    if (checkout == null) return;
    try {
      final ledgers = await checkout.ledgers(r.ws);
      if (!current()) return;
      state = InvoiceViewState(
        loading: false,
        invoice: state.invoice,
        sources: {for (final l in ledgers) l.id: l.sources},
        ledgers: [
          for (final l in ledgers)
            InvoiceEntity(id: l.id, name: l.name, isGst: l.isGst),
        ],
      );
    } catch (_) {}
  }

  /// `shareInvoice` on one channel. Returns an error or null.
  Future<String?> share(
    ShareChannel channel, {
    bool invoice = true,
    bool rx = false,
  }) async {
    // Kept on the phone: recorded as sent until the backend sends it.
    if (ref.read(invoiceViewSeedProvider) != null) {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      return null;
    }
    final r = _remote;
    if (r == null) return 'Connect to the internet to share this invoice.';
    try {
      await r.api.shareInvoice(
        r.ws,
        invoiceId,
        sms: channel == ShareChannel.sms,
        email: channel == ShareChannel.email,
        whatsApp: channel == ShareChannel.whatsApp,
        push: channel == ShareChannel.push,
        invoice: invoice,
        rx: rx,
      );
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Failed to share. Please try again.';
    }
  }

  /// Void and replace receipt: moves [payment] to another payment source.
  /// The voided receipt stays in the audit trail. Returns an error or null.
  Future<String?> correctSource(
    InvoicePayment payment, {
    required int sourceId,
    required String reason,
    String reference = '',
  }) async {
    final r = _remote;
    if (r == null) return 'Connect to the internet to correct this receipt.';
    if (reason.trim().isEmpty) {
      return 'Select a replacement source and enter the correction reason.';
    }
    try {
      await r.api.voidAndReplacePayment(
        r.ws,
        invoiceId,
        payment.id,
        paymentSourceId: sourceId,
        reason: reason.trim(),
        reference: reference.trim(),
      );
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Unable to correct the payment receipt.';
    }
    await load();
    // The receipts list shows the replacement receipt.
    ref.read(invoicesStore.notifier).reloadAll();
    return null;
  }
}

final invoiceViewStore = NotifierProvider.autoDispose
    .family<InvoiceViewStore, InvoiceViewState, int>(InvoiceViewStore.new);

bool _nullified(Object? v) => _str(v).toLowerCase() == 'nullified';

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

List<Map<String, dynamic>> _maps(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is Map) Map<String, dynamic>.from(x),
];

String _str(Object? v) => v == null ? '' : '$v'.trim();

String _named(Object? v) => v is Map ? _str(v['name']) : _str(v);

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

double? _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

// ── Edit history ──────────────────────────────────────────

class InvoiceEditHistoryState {
  const InvoiceEditHistoryState({
    this.loading = true,
    this.error,
    this.entries = const [],
  });

  final bool loading;
  final String? error;

  /// Newest first, as the server sends them.
  final List<InvoiceEditRecord> entries;
}

/// The edits saved through invoice review (the web's edit history dialog).
class InvoiceEditHistoryStore extends Notifier<InvoiceEditHistoryState> {
  InvoiceEditHistoryStore(this.invoiceId);

  final int invoiceId;
  Future<void>? _loading;

  @override
  InvoiceEditHistoryState build() {
    Future.microtask(load);
    return const InvoiceEditHistoryState();
  }

  /// Loads the history; a call while one is running waits for that one.
  Future<void> load() =>
      _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    if (ref.read(invoiceEditHistorySeedProvider) case final seed?) {
      state = InvoiceEditHistoryState(loading: false, entries: seed(invoiceId));
      return;
    }
    final api = ref.read(invoicesApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    if (api == null || ws == null) {
      state = const InvoiceEditHistoryState(
        loading: false,
        error: 'Connect to the internet to view the edit history.',
      );
      return;
    }
    state = InvoiceEditHistoryState(entries: state.entries);
    try {
      final entries = await api.editHistory(ws, invoiceId);
      if (!ref.mounted) return;
      state = InvoiceEditHistoryState(loading: false, entries: entries);
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      state = InvoiceEditHistoryState(loading: false, error: e.message);
    } catch (_) {
      if (!ref.mounted) return;
      state = const InvoiceEditHistoryState(
        loading: false,
        error: 'Could not load invoice edit history',
      );
    }
  }
}

final invoiceEditHistoryStore = NotifierProvider.autoDispose
    .family<InvoiceEditHistoryStore, InvoiceEditHistoryState, int>(
      InvoiceEditHistoryStore.new,
    );
