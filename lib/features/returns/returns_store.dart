import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_client.dart';
import '../auth/auth_store.dart';
import 'returns_api.dart';

/// Returns state (`useReturnsV2Store`): the two lists, a return's detail,
/// and the New Sales Return / New Return to Supplier forms.

String? _wsOf(Ref ref) => ref.read(returnsApiProvider)?.local == true
    ? 'local'
    : ref.read(authStore).user?.workspaceId;

String newRequestId() {
  final r = math.Random.secure();
  String hex(int n) =>
      List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
  return '${hex(8)}-${hex(4)}-4${hex(3)}-a${hex(3)}-${hex(12)}';
}

String apiDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

// ── Lists ───────────────────────────────────────────────────────────────

enum ReturnsTab { client, supplier }

class ReturnList<T> {
  const ReturnList({
    this.rows = const [],
    this.total = 0,
    this.pages = 0,
    this.lastPage = 1,
    this.loading = false,
    this.loadingMore = false,
    this.loaded = false,
    this.error,
  });
  final List<T> rows;
  final int total;

  /// Pages loaded so far (the next page's 0-based index).
  final int pages;
  final int lastPage;
  final bool loading;
  final bool loadingMore;
  final bool loaded;
  final String? error;

  bool get hasMore => pages < lastPage && rows.length < total;

  ReturnList<T> copyWith({
    List<T>? rows,
    int? total,
    int? pages,
    int? lastPage,
    bool? loading,
    bool? loadingMore,
    bool? loaded,
    String? Function()? error,
  }) => ReturnList(
    rows: rows ?? this.rows,
    total: total ?? this.total,
    pages: pages ?? this.pages,
    lastPage: lastPage ?? this.lastPage,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    loaded: loaded ?? this.loaded,
    error: error == null ? this.error : error(),
  );
}

class ReturnsState {
  const ReturnsState({
    this.tab = ReturnsTab.client,
    this.clientQuery = '',
    this.supplierQuery = '',
    this.client = const ReturnList(),
    this.supplier = const ReturnList(),
  });
  final ReturnsTab tab;
  final String clientQuery;
  final String supplierQuery;
  final ReturnList<ClientReturn> client;
  final ReturnList<SupplierReturn> supplier;

  bool get onSupplier => tab == ReturnsTab.supplier;

  ReturnsState copyWith({
    ReturnsTab? tab,
    String? clientQuery,
    String? supplierQuery,
    ReturnList<ClientReturn>? client,
    ReturnList<SupplierReturn>? supplier,
  }) => ReturnsState(
    tab: tab ?? this.tab,
    clientQuery: clientQuery ?? this.clientQuery,
    supplierQuery: supplierQuery ?? this.supplierQuery,
    client: client ?? this.client,
    supplier: supplier ?? this.supplier,
  );
}

class ReturnsStore extends Notifier<ReturnsState> {
  Timer? _debounce;
  int _clientReq = 0;
  int _supplierReq = 0;

  @override
  ReturnsState build() {
    ref.onDispose(() => _debounce?.cancel());
    Future.microtask(() => reload());
    return const ReturnsState();
  }

  /// Returns to suppliers need full inventory management (plan 2).
  bool get supplierEnabled =>
      _api?.local == true ||
      ref.read(authStore).user?.feature('inventoryManagement') == 2;

  ReturnsApi? get _api => ref.read(returnsApiProvider);

  void setTab(ReturnsTab t) {
    if (t == ReturnsTab.supplier && !supplierEnabled) return;
    state = state.copyWith(tab: t);
    final list = t == ReturnsTab.client ? state.client : state.supplier;
    if (!list.loaded && !list.loading) reload();
  }

  void setQuery(String q) {
    state = state.onSupplier
        ? state.copyWith(supplierQuery: q)
        : state.copyWith(clientQuery: q);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), reload);
  }

  /// The open tab from its first page.
  Future<void> reload() =>
      state.onSupplier ? _loadSupplier(more: false) : _loadClient(more: false);

  void loadMore() {
    if (state.onSupplier) {
      final l = state.supplier;
      if (l.hasMore && !l.loading && !l.loadingMore) _loadSupplier(more: true);
    } else {
      final l = state.client;
      if (l.hasMore && !l.loading && !l.loadingMore) _loadClient(more: true);
    }
  }

  Future<void> _loadClient({required bool more}) async {
    final api = _api, ws = _wsOf(ref);
    if (api == null || ws == null) {
      state = state.copyWith(
        client: state.client.copyWith(
          loaded: true,
          error: () => 'Sign in and connect to the internet to see returns.',
        ),
      );
      return;
    }
    final n = ++_clientReq;
    final l = state.client;
    state = state.copyWith(
      client: l.copyWith(loading: !more, loadingMore: more, error: () => null),
    );
    try {
      final page = await api.clientReturns(
        ws,
        search: state.clientQuery.trim(),
        page: more ? l.pages : 0,
      );
      if (!ref.mounted || n != _clientReq) return;
      state = state.copyWith(
        client: ReturnList(
          rows: more ? [...l.rows, ...page.rows] : page.rows,
          total: page.total,
          pages: (more ? l.pages : 0) + 1,
          lastPage: page.lastPage,
          loaded: true,
        ),
      );
    } on ApiException catch (e) {
      if (!ref.mounted || n != _clientReq) return;
      state = state.copyWith(
        client: state.client.copyWith(
          loading: false,
          loadingMore: false,
          loaded: true,
          error: () => e.message,
        ),
      );
    }
  }

  Future<void> _loadSupplier({required bool more}) async {
    final api = _api, ws = _wsOf(ref);
    if (api == null || ws == null) return;
    final n = ++_supplierReq;
    final l = state.supplier;
    state = state.copyWith(
      supplier: l.copyWith(
        loading: !more,
        loadingMore: more,
        error: () => null,
      ),
    );
    try {
      final page = await api.supplierReturns(
        ws,
        search: state.supplierQuery.trim(),
        page: more ? l.pages : 0,
      );
      if (!ref.mounted || n != _supplierReq) return;
      state = state.copyWith(
        supplier: ReturnList(
          rows: more ? [...l.rows, ...page.rows] : page.rows,
          total: page.total,
          pages: (more ? l.pages : 0) + 1,
          lastPage: page.lastPage,
          loaded: true,
        ),
      );
    } on ApiException catch (e) {
      if (!ref.mounted || n != _supplierReq) return;
      state = state.copyWith(
        supplier: state.supplier.copyWith(
          loading: false,
          loadingMore: false,
          loaded: true,
          error: () => e.message,
        ),
      );
    }
  }
}

final returnsStore = NotifierProvider.autoDispose<ReturnsStore, ReturnsState>(
  ReturnsStore.new,
);

// ── Details ─────────────────────────────────────────────────────────────

class DetailState<T> {
  const DetailState({this.loading = true, this.value, this.error});
  final bool loading;
  final T? value;
  final String? error;
}

class ClientReturnDetail extends Notifier<DetailState<ClientReturn>> {
  ClientReturnDetail(this.id);
  final int id;

  @override
  DetailState<ClientReturn> build() {
    Future.microtask(load);
    return const DetailState();
  }

  /// Cancels this return: stock goes back out and an unused credit note is
  /// voided. An error message, or null.
  Future<String?> cancel() async {
    final api = ref.read(returnsApiProvider), ws = _wsOf(ref);
    if (api == null || ws == null) return 'Connect to the internet.';
    try {
      final v = await api.cancelClientReturn(ws, id);
      if (ref.mounted) state = DetailState(loading: false, value: v);
      if (ref.exists(returnsStore)) {
        await ref.read(returnsStore.notifier).reload();
      }
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<void> load() async {
    final api = ref.read(returnsApiProvider), ws = _wsOf(ref);
    if (api == null || ws == null) {
      state = const DetailState(
        loading: false,
        error: 'Connect to the internet to view this return.',
      );
      return;
    }
    state = DetailState(value: state.value);
    try {
      final v = await api.clientReturn(ws, id);
      if (ref.mounted) state = DetailState(loading: false, value: v);
    } on ApiException catch (e) {
      if (ref.mounted) {
        state = DetailState(
          loading: false,
          value: state.value,
          error: e.message,
        );
      }
    }
  }
}

final clientReturnDetail = NotifierProvider.autoDispose
    .family<ClientReturnDetail, DetailState<ClientReturn>, int>(
      ClientReturnDetail.new,
    );

class SupplierReturnDetail extends Notifier<DetailState<SupplierReturn>> {
  SupplierReturnDetail(this.id);
  final int id;

  @override
  DetailState<SupplierReturn> build() {
    Future.microtask(load);
    return const DetailState();
  }

  Future<void> load() async {
    final api = ref.read(returnsApiProvider), ws = _wsOf(ref);
    if (api == null || ws == null) {
      state = const DetailState(
        loading: false,
        error: 'Connect to the internet to view this return.',
      );
      return;
    }
    state = DetailState(value: state.value);
    try {
      final v = await api.supplierReturn(ws, id);
      if (ref.mounted) state = DetailState(loading: false, value: v);
    } on ApiException catch (e) {
      if (ref.mounted) {
        state = DetailState(
          loading: false,
          value: state.value,
          error: e.message,
        );
      }
    }
  }
}

final supplierReturnDetail = NotifierProvider.autoDispose
    .family<SupplierReturnDetail, DetailState<SupplierReturn>, int>(
      SupplierReturnDetail.new,
    );

// ── New client return ───────────────────────────────────────────────────

enum ReturnAction {
  cashRefund('CASH_REFUND', 'Refund'),
  creditNote('CREDIT_NOTE', 'Credit Note'),
  noRefund('NO_REFUND', 'No Refund');

  const ReturnAction(this.api, this.label);
  final String api;
  final String label;
}

// The dashboard's reasons (`CUSTOMER_RETURN_REASONS`).
const clientReturnReasons = [
  'Defective part',
  'Wrong part fitted',
  'Part not compatible with vehicle',
  'Customer changed mind',
  'Service not delivered',
  'Customer requested service refund',
  'Incorrect quantity billed',
  'Duplicate billing',
  'Wrong service done',
  'Part or service no longer required',
  'Other',
];

/// One ticked invoice item.
class ReturnLine {
  const ReturnLine({
    required this.detailId,
    required this.batchId,
    required this.quantity,
    this.unitRefund,
  });
  final int detailId;
  final int? batchId;
  final String quantity;

  /// A service's edited refund price (null: its invoice rate).
  final String? unitRefund;

  ReturnLine copyWith({int? batchId, String? quantity, String? unitRefund}) =>
      ReturnLine(
        detailId: detailId,
        batchId: batchId ?? this.batchId,
        quantity: quantity ?? this.quantity,
        unitRefund: unitRefund ?? this.unitRefund,
      );
}

/// One "Pay refund through" row: a source (or payment mode) and amount.
class RefundRow {
  const RefundRow({
    required this.id,
    this.sourceId,
    this.amount = '',
    this.auto = true,
  });
  final int id;
  final int? sourceId;
  final String amount;

  /// Takes whatever the other rows leave.
  final bool auto;

  RefundRow copyWith({int? Function()? sourceId, String? amount, bool? auto}) =>
      RefundRow(
        id: id,
        sourceId: sourceId == null ? this.sourceId : sourceId(),
        amount: amount ?? this.amount,
        auto: auto ?? this.auto,
      );
}

final _money = RegExp(r'^(?:\d{1,8}(?:\.\d{0,2})?|\.\d{1,2})$');
final _qty = RegExp(r'^\d+(?:\.\d{1,3})?$');

class ClientReturnForm {
  const ClientReturnForm({
    required this.requestId,
    required this.returnDate,
    this.search = '',
    this.searching = false,
    this.searched = '',
    this.options = const [],
    this.optionPages = 0,
    this.optionLastPage = 1,
    this.loadingMore = false,
    this.searchError,
    this.invoice,
    this.loadingInvoice = false,
    this.eligibility,
    this.checking = false,
    this.eligibilityError,
    this.facts,
    this.action = ReturnAction.cashRefund,
    this.reason = '',
    this.notes = '',
    this.restockSellable = true,
    this.includeAdvance = false,
    this.lines = const [],
    this.refundOptions,
    this.sourcesLoading = false,
    this.sourcesError,
    this.rows = const [RefundRow(id: 1)],
    this.submitting = false,
    this.recoveryRequired = false,
    this.recovering = false,
    this.error,
  });

  final String requestId;
  final DateTime returnDate;
  final String search;
  final bool searching;

  /// The search the [options] are for.
  final String searched;
  final List<EligibleInvoice> options;
  final int optionPages;
  final int optionLastPage;
  final bool loadingMore;
  final String? searchError;
  final ReturnInvoice? invoice;
  final bool loadingInvoice;
  final EligibleInvoice? eligibility;
  final bool checking;
  final String? eligibilityError;
  final InvoiceFacts? facts;
  final ReturnAction action;
  final String reason;
  final String notes;
  final bool restockSellable;
  final bool includeAdvance;
  final List<ReturnLine> lines;
  final RefundOptions? refundOptions;
  final bool sourcesLoading;
  final String? sourcesError;
  final List<RefundRow> rows;
  final bool submitting;
  final bool recoveryRequired;
  final bool recovering;
  final String? error;

  bool get locked => submitting || recovering;
  bool get disabled => locked || recoveryRequired;
  bool get hasMoreOptions => optionPages < optionLastPage;

  List<ReturnInvoiceItem> get eligibleItems =>
      invoice?.items.where((i) => i.available).toList() ?? const [];

  /// Everything was returned; only the applied advance is left to refund.
  bool get advanceOnly =>
      invoice != null &&
      invoice!.items.isEmpty &&
      eligibility?.canRefundAdvanceOnly == true;

  ReturnInvoiceItem? itemOf(int detailId) =>
      invoice?.items.where((i) => i.detailId == detailId).firstOrNull;

  ReturnLine? lineOf(int detailId) =>
      lines.where((l) => l.detailId == detailId).firstOrNull;

  double unitPriceOf(ReturnLine l, ReturnInvoiceItem i) =>
      i.service && l.unitRefund != null
      ? double.tryParse(l.unitRefund!) ?? 0
      : i.unitRefund;

  int linePaise(ReturnLine l, ReturnInvoiceItem i) =>
      ((double.tryParse(l.quantity) ?? 0) * unitPriceOf(l, i) * 100).round();

  Iterable<(ReturnLine, ReturnInvoiceItem)> get _selected sync* {
    for (final l in lines) {
      final i = itemOf(l.detailId);
      if (i != null) yield (l, i);
    }
  }

  bool get hasProducts => _selected.any((e) => e.$2.restockable);

  int get productPaise => _selected
      .where((e) => !e.$2.service)
      .fold(0, (t, e) => t + linePaise(e.$1, e.$2));

  int get servicePaise => _selected
      .where((e) => e.$2.service)
      .fold(0, (t, e) => t + linePaise(e.$1, e.$2));

  int get advanceOnlyPaise =>
      advanceOnly && action == ReturnAction.cashRefund && includeAdvance
      ? math.max(0, ((eligibility?.advanceRefundable ?? 0) * 100).round())
      : 0;

  int get totalPaise => productPaise + servicePaise + advanceOnlyPaise;

  /// What the client gets back.
  double get settlement =>
      action == ReturnAction.noRefund ? 0 : totalPaise / 100;

  /// `clientReturnRefundFunding`.
  ({
    double advance,
    double regular,
    double limit,
    double totalAvailable,
    double advanceAvailable,
    String error,
  })
  get funding {
    int p(double v) => math.max(0, (v * 100).round());
    final e = eligibility;
    final paymentLimit = p(e?.refundable ?? 0);
    final advanceAvailable = p(e?.advanceRefundable ?? 0);
    final totalAvailable = p(e?.totalRefundable ?? 0);
    final amount = p(settlement);
    final advance = includeAdvance ? advanceAvailable : 0;
    final limit = includeAdvance ? totalAvailable : paymentLimit;
    final error = includeAdvance && advanceAvailable == 0
        ? 'No applied advance remains available for refund.'
        : includeAdvance && amount < advanceAvailable
        ? 'The return amount must cover the full applied advance.'
        : !includeAdvance && amount > paymentLimit && advanceAvailable > 0
        ? 'Select Include Applied Advance to refund the advance-funded portion.'
        : amount > limit
        ? 'The selected return exceeds the available refund amount.'
        : '';
    return (
      advance: advance / 100,
      regular: math.max(0, amount - advance) / 100,
      limit: limit / 100,
      totalAvailable: totalAvailable / 100,
      advanceAvailable: advanceAvailable / 100,
      error: error,
    );
  }

  bool actionAllowed(ReturnAction a) {
    final e = eligibility;
    if (e == null || checking) return false;
    return switch (a) {
      ReturnAction.cashRefund => e.canRefund || e.canRefundIncludingAdvance,
      ReturnAction.creditNote => e.canCreditNote,
      ReturnAction.noRefund => e.canNoRefund,
    };
  }

  /// A row's amount in paise ("auto" rows take what's left).
  int rowPaise(RefundRow r) => r.auto
      ? math.max(
          0,
          totalPaise -
              rows
                  .where((x) => x.id != r.id)
                  .fold(
                    0,
                    (t, x) =>
                        t + ((double.tryParse(x.amount) ?? 0) * 100).round(),
                  ),
        )
      : ((double.tryParse(r.amount) ?? 0) * 100).round();

  int get allocatedPaise => rows.fold(0, (t, r) => t + rowPaise(r));

  /// Sources (or modes) to pay a refund from.
  int get paymentSlots {
    final o = refundOptions;
    if (o == null) return 0;
    return o.byMode ? o.modes.length : o.sources.length;
  }

  String get payoutError {
    final o = refundOptions;
    if (o == null) return '';
    if (!o.byMode && o.sources.isEmpty) {
      return 'This workspace has no active payout sources.';
    }
    if (o.byMode && o.modes.isEmpty) {
      return 'This workspace has no active refund payment modes.';
    }
    final ids = o.byMode
        ? {for (final m in o.modes) m.id}
        : {for (final s in o.sources) s.id};
    final valid =
        rows.isNotEmpty &&
        rows.every(
          (r) =>
              r.sourceId != null &&
              ids.contains(r.sourceId) &&
              rowPaise(r) > 0 &&
              (r.auto || _money.hasMatch(r.amount)),
        );
    if (!valid) {
      return 'Select a payment mode and enter an amount for every row.';
    }
    if ({for (final r in rows) r.sourceId}.length != rows.length) {
      return 'Use each payment source only once.';
    }
    if (allocatedPaise != totalPaise) return 'Allocate the full refund amount.';
    return '';
  }

  String get servicePriceError {
    final bad = _selected.any((e) {
      final (l, i) = e;
      if (!i.service || l.unitRefund == null) return false;
      final price = unitPriceOf(l, i);
      return !_money.hasMatch(l.unitRefund!) ||
          price < 0 ||
          (i.unitRefund > 0 && price == 0 && action != ReturnAction.noRefund) ||
          (price * 100).round() > (i.unitRefund * 100).round();
    });
    return bad
        ? 'Enter a labour refund price within its original invoice rate.'
        : '';
  }

  String get returnDateError {
    final issued = invoice?.issueDate ?? eligibility?.issueDate;
    return issued != null && _day(returnDate).isBefore(_day(issued))
        ? 'Return date cannot be before the original invoice date.'
        : '';
  }

  String get quantityError {
    final bad = _selected.any((e) {
      final (l, i) = e;
      final q = double.tryParse(l.quantity) ?? 0;
      return !_qty.hasMatch(l.quantity) ||
          q <= 0 ||
          q > i.maxFor(l.batchId) ||
          (!i.service &&
              i.batchRequired &&
              !i.batches.any((b) => b.id == l.batchId));
    });
    return bad
        ? 'Enter a positive quantity with up to three decimal places within '
              'the available quantity.'
        : '';
  }

  String get _availabilityError {
    if (loadingInvoice || checking) return 'Checking return eligibility…';
    final e = eligibility;
    if (e == null) {
      return eligibilityError ?? 'Verify this invoice’s return eligibility.';
    }
    if (!actionAllowed(action)) {
      return 'Choose an available refund method for this invoice.';
    }
    if (action == ReturnAction.cashRefund && funding.error.isNotEmpty) {
      return funding.error;
    }
    final available = action == ReturnAction.cashRefund
        ? funding.limit
        : action == ReturnAction.creditNote
        ? e.creditNoteAvailable
        : null;
    if (available != null && totalPaise > (available * 100).round()) {
      return 'Selected return exceeds the available '
          '${action == ReturnAction.cashRefund ? 'refund' : 'credit-note'} '
          'amount of ${NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2).format(available)}.';
    }
    return '';
  }

  /// Why Process Return can't go yet; empty when it can.
  String get blocker {
    if (invoice == null && !loadingInvoice) {
      return 'Select an original invoice.';
    }
    final a = _availabilityError;
    if (a.isNotEmpty) return a;
    if (advanceOnly && !includeAdvance) {
      return 'Select Include Applied Advance to refund the remaining advance.';
    }
    if (lines.isEmpty && !advanceOnly) {
      return 'Tick at least one part or labour line being returned.';
    }
    if (servicePriceError.isNotEmpty) return servicePriceError;
    if (quantityError.isNotEmpty) return quantityError;
    if (returnDateError.isNotEmpty) return returnDateError;
    if (reason.trim().isEmpty) return 'Select a reason to return.';
    if (action == ReturnAction.cashRefund) {
      if (sourcesLoading) return 'Loading payment sources…';
      if (sourcesError != null) return 'Payment sources could not be loaded.';
      if (refundOptions == null) {
        return 'Select a payment source for the refund.';
      }
      if (payoutError.isNotEmpty) return payoutError;
    }
    return '';
  }

  ClientReturnForm copyWith({
    String? requestId,
    DateTime? returnDate,
    String? search,
    bool? searching,
    String? searched,
    List<EligibleInvoice>? options,
    int? optionPages,
    int? optionLastPage,
    bool? loadingMore,
    String? Function()? searchError,
    ReturnInvoice? Function()? invoice,
    bool? loadingInvoice,
    EligibleInvoice? Function()? eligibility,
    bool? checking,
    String? Function()? eligibilityError,
    InvoiceFacts? Function()? facts,
    ReturnAction? action,
    String? reason,
    String? notes,
    bool? restockSellable,
    bool? includeAdvance,
    List<ReturnLine>? lines,
    RefundOptions? Function()? refundOptions,
    bool? sourcesLoading,
    String? Function()? sourcesError,
    List<RefundRow>? rows,
    bool? submitting,
    bool? recoveryRequired,
    bool? recovering,
    String? Function()? error,
  }) => ClientReturnForm(
    requestId: requestId ?? this.requestId,
    returnDate: returnDate ?? this.returnDate,
    search: search ?? this.search,
    searching: searching ?? this.searching,
    searched: searched ?? this.searched,
    options: options ?? this.options,
    optionPages: optionPages ?? this.optionPages,
    optionLastPage: optionLastPage ?? this.optionLastPage,
    loadingMore: loadingMore ?? this.loadingMore,
    searchError: searchError == null ? this.searchError : searchError(),
    invoice: invoice == null ? this.invoice : invoice(),
    loadingInvoice: loadingInvoice ?? this.loadingInvoice,
    eligibility: eligibility == null ? this.eligibility : eligibility(),
    checking: checking ?? this.checking,
    eligibilityError: eligibilityError == null
        ? this.eligibilityError
        : eligibilityError(),
    facts: facts == null ? this.facts : facts(),
    action: action ?? this.action,
    reason: reason ?? this.reason,
    notes: notes ?? this.notes,
    restockSellable: restockSellable ?? this.restockSellable,
    includeAdvance: includeAdvance ?? this.includeAdvance,
    lines: lines ?? this.lines,
    refundOptions: refundOptions == null ? this.refundOptions : refundOptions(),
    sourcesLoading: sourcesLoading ?? this.sourcesLoading,
    sourcesError: sourcesError == null ? this.sourcesError : sourcesError(),
    rows: rows ?? this.rows,
    submitting: submitting ?? this.submitting,
    recoveryRequired: recoveryRequired ?? this.recoveryRequired,
    recovering: recovering ?? this.recovering,
    error: error == null ? this.error : error(),
  );
}

ReturnLine newReturnLine(ReturnInvoiceItem i) {
  final batch = i.service ? null : i.restorableBatches.firstOrNull;
  final max = i.maxFor(batch?.id);
  return ReturnLine(
    detailId: i.detailId,
    batchId: batch?.id,
    quantity: _qtyText(math.min(1, max)),
  );
}

String _qtyText(num v) =>
    v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(3);

class ClientReturnFormStore extends Notifier<ClientReturnForm> {
  Timer? _debounce;
  int _search = 0;
  int _invoice = 0;
  int _eligibility = 0;
  int _session = 0;

  @override
  ClientReturnForm build() {
    ref.onDispose(() => _debounce?.cancel());
    return ClientReturnForm(
      requestId: newRequestId(),
      returnDate: _day(DateTime.now()),
    );
  }

  ReturnsApi? get _api => ref.read(returnsApiProvider);

  /// A fresh form: loads the first invoices and the refund sources.
  void open() {
    _session++;
    _search++;
    _invoice++;
    _eligibility++;
    _debounce?.cancel();
    state = ClientReturnForm(
      requestId: newRequestId(),
      returnDate: _day(DateTime.now()),
    );
    _searchInvoices('');
    loadSources();
  }

  void setSearch(String q) {
    state = state.copyWith(search: q);
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 250),
      () => _searchInvoices(q.trim()),
    );
  }

  Future<void> retrySearch() => _searchInvoices(state.search.trim());

  Future<void> _searchInvoices(String q) async {
    final api = _api, ws = _wsOf(ref);
    if (api == null || ws == null) return;
    final n = ++_search;
    state = state.copyWith(
      searching: true,
      searched: q,
      options: const [],
      optionPages: 0,
      optionLastPage: 1,
      loadingMore: false,
      searchError: () => null,
    );
    try {
      final page = await api.eligibleInvoices(ws, search: q);
      if (!ref.mounted || n != _search) return;
      state = state.copyWith(
        searching: false,
        options: page.rows,
        optionPages: 1,
        optionLastPage: page.lastPage,
      );
    } on ApiException catch (e) {
      if (!ref.mounted || n != _search) return;
      state = state.copyWith(searching: false, searchError: () => e.message);
    }
  }

  Future<void> loadMoreInvoices() async {
    final s = state, api = _api, ws = _wsOf(ref);
    if (api == null || ws == null) return;
    if (!s.hasMoreOptions || s.loadingMore || s.searching) return;
    final n = _search;
    state = state.copyWith(loadingMore: true, searchError: () => null);
    try {
      final page = await api.eligibleInvoices(
        ws,
        search: s.searched,
        page: s.optionPages,
      );
      if (!ref.mounted || n != _search) return;
      final byId = {for (final o in state.options) o.id: o};
      for (final o in page.rows) {
        byId[o.id] = o;
      }
      state = state.copyWith(
        loadingMore: false,
        options: byId.values.toList(),
        optionPages: s.optionPages + 1,
        optionLastPage: page.lastPage,
      );
    } on ApiException catch (e) {
      if (!ref.mounted || n != _search) return;
      state = state.copyWith(loadingMore: false, searchError: () => e.message);
    }
  }

  /// Picks the invoice: loads its items, eligibility and details.
  Future<void> selectInvoice(EligibleInvoice option) async {
    final api = _api, ws = _wsOf(ref);
    if (api == null || ws == null || state.disabled) return;
    final n = ++_invoice;
    _eligibility++;
    state = state.copyWith(
      invoice: () => null,
      loadingInvoice: true,
      eligibility: () => option,
      checking: false,
      eligibilityError: () => null,
      facts: () => null,
      lines: const [],
      includeAdvance: false,
      requestId: newRequestId(),
      error: () => null,
    );
    api.invoiceFacts(ws, option.id).then((f) {
      if (ref.mounted && n == _invoice) state = state.copyWith(facts: () => f);
    });
    try {
      final inv = await api.returnInvoice(ws, option.id);
      if (!ref.mounted || n != _invoice) return;
      state = state.copyWith(invoice: () => inv, loadingInvoice: false);
      await checkEligibility();
    } on ApiException catch (e) {
      if (!ref.mounted || n != _invoice) return;
      state = state.copyWith(
        loadingInvoice: false,
        eligibility: () => null,
        error: () => e.message,
      );
    }
  }

  /// Back to choosing an invoice.
  void clearInvoice() {
    if (state.disabled) return;
    _invoice++;
    _eligibility++;
    state = state.copyWith(
      invoice: () => null,
      eligibility: () => null,
      eligibilityError: () => null,
      facts: () => null,
      loadingInvoice: false,
      checking: false,
      lines: const [],
      includeAdvance: false,
      error: () => null,
    );
  }

  /// Finds the invoice among the eligible ones, page by page
  /// (`checkReturnEligibility`).
  Future<EligibleInvoice?> checkEligibility() async {
    final api = _api, ws = _wsOf(ref), inv = state.invoice;
    if (api == null || ws == null || inv == null) return null;
    final n = ++_eligibility;
    state = state.copyWith(
      eligibility: () => null,
      checking: true,
      eligibilityError: () => null,
    );
    try {
      var page = 0, last = 1;
      while (page < last) {
        final res = await api.eligibleInvoices(
          ws,
          search: inv.number,
          page: page,
        );
        if (!ref.mounted || n != _eligibility) return null;
        final hit = res.rows.where((r) => r.id == inv.id).firstOrNull;
        if (hit != null) {
          state = state.copyWith(eligibility: () => hit, checking: false);
          return hit;
        }
        last = res.lastPage;
        page++;
      }
      throw const ApiException(
        'This billing invoice is no longer eligible for a customer return.',
      );
    } on ApiException catch (e) {
      if (ref.mounted && n == _eligibility) {
        state = state.copyWith(
          checking: false,
          eligibilityError: () => e.message,
        );
      }
      return null;
    }
  }

  Future<void> loadSources() async {
    final api = _api, ws = _wsOf(ref);
    if (api == null || ws == null) return;
    state = state.copyWith(
      sourcesLoading: true,
      sourcesError: () => null,
      refundOptions: () => null,
      rows: [for (final r in state.rows) r.copyWith(sourceId: () => null)],
    );
    try {
      final o = await api.refundOptions(ws);
      if (ref.mounted) {
        state = state.copyWith(sourcesLoading: false, refundOptions: () => o);
      }
    } on ApiException catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          sourcesLoading: false,
          sourcesError: () => e.message,
        );
      }
    }
  }

  void setDate(DateTime d) {
    if (!state.disabled) state = state.copyWith(returnDate: _day(d));
  }

  void setAction(ReturnAction a) {
    if (state.disabled || !state.actionAllowed(a)) return;
    state = state.copyWith(action: a, includeAdvance: false);
  }

  void setReason(String v) {
    if (!state.disabled) state = state.copyWith(reason: v);
  }

  void setNotes(String v) {
    if (!state.disabled) state = state.copyWith(notes: v);
  }

  void setRestock(bool v) {
    if (!state.disabled) state = state.copyWith(restockSellable: v);
  }

  void setIncludeAdvance(bool v) {
    if (!state.disabled) state = state.copyWith(includeAdvance: v);
  }

  void toggleItem(ReturnInvoiceItem i, bool on) {
    if (state.disabled) return;
    final rest = state.lines.where((l) => l.detailId != i.detailId).toList();
    state = state.copyWith(lines: on ? [...rest, newReturnLine(i)] : rest);
  }

  void toggleGroup(List<ReturnInvoiceItem> items, bool on) {
    if (state.disabled) return;
    final ids = {for (final i in items) i.detailId};
    final rest = state.lines.where((l) => !ids.contains(l.detailId)).toList();
    state = state.copyWith(
      lines: on
          ? [
              ...rest,
              for (final i in items)
                state.lineOf(i.detailId) ?? newReturnLine(i),
            ]
          : rest,
    );
  }

  void _updateLine(int detailId, ReturnLine Function(ReturnLine) f) {
    if (state.disabled) return;
    state = state.copyWith(
      lines: [for (final l in state.lines) l.detailId == detailId ? f(l) : l],
    );
  }

  void setQuantity(int detailId, String v) =>
      _updateLine(detailId, (l) => l.copyWith(quantity: v));

  void setServicePrice(int detailId, String v) {
    if (!RegExp(r'^\d{0,8}(?:\.\d{0,2})?$').hasMatch(v)) return;
    _updateLine(detailId, (l) => l.copyWith(unitRefund: v));
  }

  void setBatch(ReturnInvoiceItem i, int batchId) {
    final b = i.batches.where((x) => x.id == batchId).firstOrNull;
    _updateLine(
      i.detailId,
      (l) => l.copyWith(
        batchId: batchId,
        quantity: _qtyText(
          [1.0, i.remaining, b?.restorable ?? 0].reduce(math.min),
        ),
      ),
    );
  }

  // Refund rows

  void setRowSource(int id, int? sourceId) =>
      _rows((r) => r.id == id ? r.copyWith(sourceId: () => sourceId) : r);

  void setRowAmount(int id, String v) {
    if (!RegExp(r'^\d{0,8}(?:\.\d{0,2})?$').hasMatch(v)) return;
    _rows((r) => r.id == id ? r.copyWith(amount: v, auto: false) : r);
  }

  void _rows(RefundRow Function(RefundRow) f) {
    if (!state.disabled) {
      state = state.copyWith(rows: [for (final r in state.rows) f(r)]);
    }
  }

  void addRow() {
    final s = state;
    if (s.disabled || s.rows.length >= math.min(100, s.paymentSlots)) return;
    final fixed = [
      for (final r in s.rows)
        r.copyWith(amount: _amountText(s.rowPaise(r)), auto: false),
    ];
    final left = math.max(0, s.totalPaise - s.allocatedPaise);
    state = state.copyWith(
      rows: [
        ...fixed,
        RefundRow(
          id: fixed.map((r) => r.id).reduce(math.max) + 1,
          amount: _amountText(left),
          auto: false,
        ),
      ],
    );
  }

  void removeRow(int id) {
    if (state.disabled || state.rows.length < 2) return;
    state = state.copyWith(rows: state.rows.where((r) => r.id != id).toList());
  }

  /// The last row takes what the others leave.
  void fillRemaining() {
    final s = state;
    if (s.disabled || s.totalPaise <= 0) return;
    final last = s.rows.last;
    final others = s.rows
        .where((r) => r.id != last.id)
        .fold(0, (t, r) => t + s.rowPaise(r));
    _rows(
      (r) => r.id == last.id
          ? r.copyWith(
              amount: _amountText(math.max(0, s.totalPaise - others)),
              auto: false,
            )
          : r,
    );
  }

  static String _amountText(int paise) {
    final v = paise / 100;
    return v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(2);
  }

  /// Sends the return. Returns it, or null (the reason is in
  /// [ClientReturnForm.error]).
  Future<ClientReturn?> submit() async {
    final s = state, api = _api, ws = _wsOf(ref), inv = s.invoice;
    if (api == null || ws == null || inv == null || s.disabled) return null;
    final why = s.blocker;
    if (why.isNotEmpty) {
      state = state.copyWith(error: () => why);
      return null;
    }
    final o = s.refundOptions;
    final session = _session;
    state = state.copyWith(submitting: true, error: () => null);
    final cash = s.action == ReturnAction.cashRefund;
    final f = s.funding;
    try {
      final created = await api.createClientReturn(ws, {
        'invoiceId': inv.id,
        'returnDate': apiDate(s.returnDate),
        'action': s.action.api,
        'reason': s.reason.trim(),
        'notes': s.notes.trim().isEmpty ? null : s.notes.trim(),
        'requestId': s.requestId,
        'includeAppliedAdvance': cash && s.includeAdvance,
        if (cash && s.includeAdvance)
          'expectedAdvanceRefundAmount': f.advanceAvailable,
        'restockSellable': s.hasProducts && s.restockSellable,
        if (cash)
          'refundPayments': [
            for (final r in s.rows)
              {
                if (o != null && !o.byMode)
                  'paymentSourceId': r.sourceId
                else
                  'paymentModeId': r.sourceId,
                'amount': s.rowPaise(r) / 100,
              },
          ],
        'nullifyInvoiceAfterReturn': false,
        'items': [
          for (final l in s.lines)
            if (s.itemOf(l.detailId) case final i?)
              {
                'invoiceDetailId': i.detailId,
                'batchId': i.service ? null : l.batchId,
                'quantity': double.tryParse(l.quantity) ?? 0,
                'unitRefund': s.unitPriceOf(l, i),
              },
        ],
      });
      if (!ref.mounted || session != _session) return null;
      state = state.copyWith(submitting: false);
      return created;
    } on ApiException catch (e) {
      if (!ref.mounted || session != _session) return null;
      state = state.copyWith(
        submitting: false,
        recoveryRequired: true,
        error: () => e.message,
      );
      await recover();
      return null;
    }
  }

  /// After a failed send: reload the invoice and its eligibility and
  /// start the selection over, so nothing is returned twice.
  Future<void> recover() async {
    final api = _api, ws = _wsOf(ref), inv = state.invoice;
    if (api == null || ws == null || inv == null) return;
    final session = _session;
    state = state.copyWith(recovering: true);
    ReturnInvoice? fresh;
    try {
      fresh = await api.returnInvoice(ws, inv.id);
    } on ApiException {
      fresh = null;
    }
    if (!ref.mounted || session != _session) return;
    if (fresh != null) state = state.copyWith(invoice: () => fresh);
    final eligible = fresh == null ? null : await checkEligibility();
    if (!ref.mounted || session != _session) return;
    ref.read(returnsStore.notifier).reload();
    state = state.copyWith(
      recovering: false,
      recoveryRequired: fresh == null,
      lines: const [],
      includeAdvance: false,
      requestId: newRequestId(),
      error: () => fresh == null
          ? 'Could not refresh the invoice and return history. Try again.'
          : eligible == null
          ? 'This invoice is no longer returnable. Select another eligible '
                'billing invoice.'
          : 'Review the refreshed return history and reselect items before '
                'submitting a new return.',
    );
  }
}

final clientReturnForm =
    NotifierProvider.autoDispose<ClientReturnFormStore, ClientReturnForm>(
      ClientReturnFormStore.new,
    );

// ── New supplier return ─────────────────────────────────────────────────

/// A reason as shown in the dropdown: every word capitalised. The value
/// saved stays the web's own text.
String reasonLabel(String reason) => reason
    .split(' ')
    .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
    .join(' ');

// The dashboard's reasons (`SUPPLIER_RETURN_REASONS`).
const supplierReturnReasons = [
  'Damaged on receipt',
  'Wrong part shipped',
  'Not compatible with model',
  'Quality concern',
  'Excess delivery',
  'Other',
];

class SupplierReturnForm {
  const SupplierReturnForm({
    required this.returnDate,
    this.grns = const [],
    this.grnsLoading = false,
    this.grnsError,
    this.grnId,
    this.batches = const [],
    this.batchesLoading = false,
    this.batchesError,
    this.quantities = const {},
    this.pickupDate,
    this.settlement = 'DEBIT_NOTE',
    this.reason = '',
    this.notes = '',
    this.saving = false,
    this.error,
  });
  final DateTime returnDate;
  final List<GrnOption> grns;
  final bool grnsLoading;
  final String? grnsError;
  final int? grnId;
  final List<GrnBatch> batches;
  final bool batchesLoading;
  final String? batchesError;

  /// Batch id → typed quantity.
  final Map<int, String> quantities;
  final DateTime? pickupDate;
  final String settlement;
  final String reason;
  final String notes;
  final bool saving;
  final String? error;

  double qtyOf(GrnBatch b) => double.tryParse(quantities[b.batchId] ?? '') ?? 0;

  List<GrnBatch> get picked => batches.where((b) => qtyOf(b) > 0).toList();

  double get total => picked.fold(0, (t, b) => t + qtyOf(b) * b.rate);

  /// Over what can go back to the supplier.
  String? overLimit(GrnBatch b) => qtyOf(b) > b.returnable
      ? 'Return quantity cannot exceed ${_qtyText(b.returnable)}.'
      : null;

  SupplierReturnForm copyWith({
    DateTime? returnDate,
    List<GrnOption>? grns,
    bool? grnsLoading,
    String? Function()? grnsError,
    int? Function()? grnId,
    List<GrnBatch>? batches,
    bool? batchesLoading,
    String? Function()? batchesError,
    Map<int, String>? quantities,
    DateTime? Function()? pickupDate,
    String? settlement,
    String? reason,
    String? notes,
    bool? saving,
    String? Function()? error,
  }) => SupplierReturnForm(
    returnDate: returnDate ?? this.returnDate,
    grns: grns ?? this.grns,
    grnsLoading: grnsLoading ?? this.grnsLoading,
    grnsError: grnsError == null ? this.grnsError : grnsError(),
    grnId: grnId == null ? this.grnId : grnId(),
    batches: batches ?? this.batches,
    batchesLoading: batchesLoading ?? this.batchesLoading,
    batchesError: batchesError == null ? this.batchesError : batchesError(),
    quantities: quantities ?? this.quantities,
    pickupDate: pickupDate == null ? this.pickupDate : pickupDate(),
    settlement: settlement ?? this.settlement,
    reason: reason ?? this.reason,
    notes: notes ?? this.notes,
    saving: saving ?? this.saving,
    error: error == null ? this.error : error(),
  );
}

class SupplierReturnFormStore extends Notifier<SupplierReturnForm> {
  int _batches = 0;

  @override
  SupplierReturnForm build() =>
      SupplierReturnForm(returnDate: _day(DateTime.now()));

  ReturnsApi? get _api => ref.read(returnsApiProvider);

  Future<void> open() async {
    _batches++;
    state = SupplierReturnForm(
      returnDate: _day(DateTime.now()),
      grnsLoading: true,
    );
    await loadGrns();
  }

  Future<void> loadGrns() async {
    final api = _api, ws = _wsOf(ref);
    if (api == null || ws == null) return;
    state = state.copyWith(grnsLoading: true, grnsError: () => null);
    try {
      final g = await api.grns(ws);
      if (ref.mounted) state = state.copyWith(grnsLoading: false, grns: g);
    } on ApiException catch (e) {
      if (ref.mounted) {
        state = state.copyWith(grnsLoading: false, grnsError: () => e.message);
      }
    }
  }

  Future<void> selectGrn(int? id) async {
    final api = _api, ws = _wsOf(ref);
    final n = ++_batches;
    state = state.copyWith(
      grnId: () => id,
      batches: const [],
      quantities: const {},
      batchesError: () => null,
      batchesLoading: id != null,
      error: () => null,
    );
    if (id == null || api == null || ws == null) return;
    try {
      final b = await api.grnBatches(ws, id);
      if (ref.mounted && n == _batches) {
        state = state.copyWith(batchesLoading: false, batches: b);
      }
    } on ApiException catch (e) {
      if (ref.mounted && n == _batches) {
        state = state.copyWith(
          batchesLoading: false,
          batchesError: () => e.message,
        );
      }
    }
  }

  Future<void> retryBatches() => selectGrn(state.grnId);

  void setQuantity(GrnBatch b, String v) {
    if (!RegExp(r'^\d*(?:\.\d{0,3})?$').hasMatch(v)) return;
    state = state.copyWith(
      quantities: {...state.quantities, b.batchId: v},
      error: () => null,
    );
  }

  void setDate(DateTime d) => state = state.copyWith(returnDate: _day(d));
  void setPickup(DateTime? d) =>
      state = state.copyWith(pickupDate: () => d == null ? null : _day(d));
  void setSettlement(String v) => state = state.copyWith(settlement: v);
  void setReason(String v) => state = state.copyWith(reason: v);
  void setNotes(String v) => state = state.copyWith(notes: v);

  /// Sends it; returns the new return, or null with [SupplierReturnForm.error].
  Future<SupplierReturn?> submit() async {
    final s = state, api = _api, ws = _wsOf(ref);
    if (s.saving || api == null || ws == null) return null;
    String? why;
    if (s.grnId == null) {
      why = 'Select original GRN';
    } else if (s.reason.trim().isEmpty) {
      why = 'Return reason is required';
    } else if (s.picked.isEmpty) {
      why = 'Enter quantity for at least one batch';
    } else {
      why = s.picked.map(s.overLimit).nonNulls.firstOrNull;
    }
    if (why != null) {
      state = state.copyWith(error: () => why);
      return null;
    }
    state = state.copyWith(saving: true, error: () => null);
    try {
      final r = await api.createSupplierReturn(ws, {
        'grnId': s.grnId,
        'returnDate': apiDate(s.returnDate),
        'settlement': s.settlement,
        'reason': s.reason,
        'notes': s.notes.isEmpty ? null : s.notes,
        'expectedPickupDate': s.pickupDate == null
            ? null
            : apiDate(s.pickupDate!),
        'items': [
          for (final b in s.picked)
            {
              'grnItemId': b.grnItemId,
              'batchId': b.batchId,
              'quantity': s.qtyOf(b),
            },
        ],
      });
      if (ref.mounted) state = state.copyWith(saving: false);
      return r;
    } on ApiException catch (e) {
      if (ref.mounted) {
        state = state.copyWith(saving: false, error: () => e.message);
      }
      return null;
    }
  }
}

final supplierReturnForm =
    NotifierProvider.autoDispose<SupplierReturnFormStore, SupplierReturnForm>(
      SupplierReturnFormStore.new,
    );

/// The client of a return's invoice (the return itself has no client id),
/// so the detail can open their profile.
final returnClientId = FutureProvider.autoDispose.family<int?, int>((
  ref,
  invoiceId,
) async {
  final api = ref.read(returnsApiProvider), ws = _wsOf(ref);
  if (api == null || ws == null) return null;
  return (await api.invoiceFacts(ws, invoiceId))?.clientId;
});
