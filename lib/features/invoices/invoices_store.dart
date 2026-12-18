import 'dart:async';

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/auth_store.dart';
import 'invoices_api.dart';

enum InvoicesTab { invoices, receipts }

/// Invoices the app keeps itself (the GarageRunner workshop until its
/// backend is in): the lists are searched and dated on the phone, and a
/// draft is discarded through [discard]. Without a seed the server is used.
class InvoicesSeed {
  const InvoicesSeed({
    required this.invoices,
    required this.receipts,
    this.discard,
    this.nullifyPreview,
    this.nullify,
  });

  final List<InvoiceRow> invoices;
  final List<ReceiptRow> receipts;
  final void Function(int invoiceId)? discard;

  /// What nullifying an invoice settles, worked out on the phone.
  final NullifyPreview Function(int invoiceId)? nullifyPreview;

  /// Nullifies an invoice kept on the phone (or by the app's own server
  /// layer); an error message, or null.
  final FutureOr<String?> Function(
    int invoiceId, {
    required String remarks,
    String? disposition,
    String? refund,
    String reference,
  })?
  nullify;
}

final invoicesSeedProvider = Provider<InvoicesSeed?>((_) => null);

/// Takes money from a customer: Receive Payment in an invoice's ⋮ menu
/// (with [invoiceId]) and on the Receipts tab. Null where the build has no
/// form for it, and the action says it's coming.
typedef ReceivePayment =
    Future<void> Function(
      BuildContext context,
      WidgetRef ref, {
      int? invoiceId,
    });

final receivePaymentProvider = Provider<ReceivePayment?>((_) => null);

bool _inRange(DateTime? d, DateTime from, DateTime to) =>
    d == null ||
    (!DateTime(d.year, d.month, d.day).isBefore(from) &&
        !DateTime(d.year, d.month, d.day).isAfter(to));

bool _hits(String q, List<String> fields) {
  final k = q.toLowerCase().replaceAll(RegExp(r'\s'), '');
  return k.isEmpty ||
      fields.join('|').toLowerCase().replaceAll(RegExp(r'\s'), '').contains(k);
}

/// One tab's list: its own search, dates and pages, like the web keeps
/// `useInvoicesStore` and `useManagedReceiptsStore` apart.
class PagedList<T> {
  const PagedList({
    required this.from,
    required this.to,
    this.rows = const [],
    this.query = '',
    this.page = 0,
    this.lastPage = 0,
    this.total = 0,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });

  final List<T> rows;
  final String query;
  final DateTime from;
  final DateTime to;

  /// Last page loaded (1-based; 0 before the first load).
  final int page;
  final int lastPage;
  final int total;
  final bool loading;
  final bool loadingMore;
  final String? error;

  bool get hasMore => page < lastPage;

  PagedList<T> copyWith({
    List<T>? rows,
    String? query,
    DateTime? from,
    DateTime? to,
    int? page,
    int? lastPage,
    int? total,
    bool? loading,
    bool? loadingMore,
    String? Function()? error,
  }) => PagedList(
    rows: rows ?? this.rows,
    query: query ?? this.query,
    from: from ?? this.from,
    to: to ?? this.to,
    page: page ?? this.page,
    lastPage: lastPage ?? this.lastPage,
    total: total ?? this.total,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: error == null ? this.error : error(),
  );
}

class InvoicesState {
  const InvoicesState({
    required this.invoices,
    required this.receipts,
    this.tab = InvoicesTab.invoices,
    this.offline = false,
  });

  final PagedList<InvoiceRow> invoices;
  final PagedList<ReceiptRow> receipts;
  final InvoicesTab tab;

  /// Signed out or no workspace: nothing to list.
  final bool offline;

  bool get onReceipts => tab == InvoicesTab.receipts;

  /// The open tab's search and dates.
  String get query => onReceipts ? receipts.query : invoices.query;
  DateTime get from => onReceipts ? receipts.from : invoices.from;
  DateTime get to => onReceipts ? receipts.to : invoices.to;
  String? get error => onReceipts ? receipts.error : invoices.error;

  /// The web's summary chips, over the invoices loaded.
  double get paymentIn => invoices.rows.fold(0, (a, r) => a + r.paid);
  double get dueAmount => invoices.rows.fold(0, (a, r) => a + r.due);
  double get creditUsed => invoices.rows.fold(0, (a, r) => a + r.credit);

  InvoicesState copyWith({
    PagedList<InvoiceRow>? invoices,
    PagedList<ReceiptRow>? receipts,
    InvoicesTab? tab,
    bool? offline,
  }) => InvoicesState(
    invoices: invoices ?? this.invoices,
    receipts: receipts ?? this.receipts,
    tab: tab ?? this.tab,
    offline: offline ?? this.offline,
  );
}

/// The Invoices page (`app/pr/receipts`): Invoices and Receipts tabs,
/// each searched, date-filtered and paged as the list scrolls.
class InvoicesStore extends Notifier<InvoicesState> {
  Timer? _debounce;
  final _request = {InvoicesTab.invoices: 0, InvoicesTab.receipts: 0};

  @override
  InvoicesState build() {
    ref.onDispose(() => _debounce?.cancel());
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final from = DateTime(today.year, today.month - 1, today.day);
    Future.microtask(reload);
    return InvoicesState(
      invoices: PagedList(from: from, to: today, loading: true),
      receipts: PagedList(from: from, to: today),
    );
  }

  void setTab(InvoicesTab t) {
    if (t == state.tab) return;
    state = state.copyWith(tab: t);
    final list = t == InvoicesTab.receipts ? state.receipts : state.invoices;
    if (list.page == 0 && !list.loading) reload();
  }

  void setQuery(String q) {
    _patch(query: q);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), reload);
  }

  void setRange(DateTime from, DateTime to) {
    _patch(from: from, to: to);
    reload();
  }

  void _patch({String? query, DateTime? from, DateTime? to}) {
    state = state.onReceipts
        ? state.copyWith(
            receipts: state.receipts.copyWith(query: query, from: from, to: to),
          )
        : state.copyWith(
            invoices: state.invoices.copyWith(query: query, from: from, to: to),
          );
  }

  /// The open tab from its first page (search, dates, pull to refresh).
  Future<void> reload() => _load(state.tab, 1);

  /// Both tabs again, after an invoice changed.
  Future<void> reloadAll() async {
    await _load(InvoicesTab.invoices, 1);
    if (!ref.mounted) return;
    if (state.receipts.page > 0) await _load(InvoicesTab.receipts, 1);
  }

  Future<void> loadMore() async {
    final l = state.onReceipts ? state.receipts : state.invoices;
    if (l.loading || l.loadingMore || !l.hasMore) return;
    await _load(state.tab, l.page + 1);
  }

  Future<void> _load(InvoicesTab tab, int page) async {
    if (ref.read(invoicesSeedProvider) case final seed?) {
      final i = state.invoices;
      final r = state.receipts;
      final rows = [
        for (final x in seed.invoices)
          if (_inRange(x.createdAt, i.from, i.to) &&
              _hits(i.query, [
                x.number,
                x.customerName,
                x.customerPhone,
                x.petName,
                x.petBreed,
              ]))
            x,
      ];
      final receipts = [
        for (final x in seed.receipts)
          if (_inRange(x.date, r.from, r.to) &&
              _hits(r.query, [x.number, x.invoices, x.clientName, x.method]))
            x,
      ];
      state = state.copyWith(
        offline: false,
        invoices: i.copyWith(
          rows: rows,
          page: 1,
          lastPage: 1,
          total: rows.length,
          loading: false,
          loadingMore: false,
          error: () => null,
        ),
        receipts: r.copyWith(
          rows: receipts,
          page: 1,
          lastPage: 1,
          total: receipts.length,
          loading: false,
          loadingMore: false,
          error: () => null,
        ),
      );
      return;
    }
    final api = ref.read(invoicesApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    if (api == null || ws == null) {
      state = state.copyWith(
        offline: true,
        invoices: state.invoices.copyWith(loading: false),
        receipts: state.receipts.copyWith(loading: false),
      );
      return;
    }
    final request = _request[tab] = _request[tab]! + 1;
    final first = page == 1;
    bool current() => ref.mounted && request == _request[tab];

    if (tab == InvoicesTab.invoices) {
      final l = state.invoices;
      state = state.copyWith(
        offline: false,
        invoices: l.copyWith(
          loading: first,
          loadingMore: !first,
          error: () => null,
        ),
      );
      try {
        final res = await api.list(
          ws,
          page: page,
          search: l.query,
          from: l.from,
          to: l.to,
        );
        if (!current()) return;
        state = state.copyWith(
          invoices: state.invoices.copyWith(
            rows: first ? res.rows : [...state.invoices.rows, ...res.rows],
            page: res.page,
            lastPage: res.lastPage,
            total: res.total,
            loading: false,
            loadingMore: false,
          ),
        );
      } on ApiException catch (e) {
        if (!current()) return;
        state = state.copyWith(
          invoices: state.invoices.copyWith(
            loading: false,
            loadingMore: false,
            error: () => e.message,
          ),
        );
      }
      return;
    }

    final l = state.receipts;
    state = state.copyWith(
      offline: false,
      receipts: l.copyWith(
        loading: first,
        loadingMore: !first,
        error: () => null,
      ),
    );
    try {
      final res = await api.receipts(
        ws,
        page: page,
        search: l.query,
        from: l.from,
        to: l.to,
      );
      if (!current()) return;
      state = state.copyWith(
        receipts: state.receipts.copyWith(
          rows: first ? res.rows : [...state.receipts.rows, ...res.rows],
          page: res.page,
          lastPage: res.lastPage,
          total: res.total,
          loading: false,
          loadingMore: false,
        ),
      );
    } on ApiException catch (e) {
      if (!current()) return;
      state = state.copyWith(
        receipts: state.receipts.copyWith(
          loading: false,
          loadingMore: false,
          error: () => e.message,
        ),
      );
    }
  }

  // ── Invoice actions ──

  ({InvoicesApi api, String ws})? get _remote {
    final api = ref.read(invoicesApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    return api == null || ws == null ? null : (api: api, ws: ws);
  }

  /// "Discard Draft". Returns an error message, or null.
  Future<String?> discardDraft(int invoiceId) async {
    if (ref.read(invoicesSeedProvider) case final seed?) {
      seed.discard?.call(invoiceId);
      await reloadAll();
      return null;
    }
    final r = _remote;
    if (r == null) return 'Connect to the internet to discard drafts.';
    try {
      await r.api.deleteInvoice(r.ws, invoiceId);
    } on ApiException catch (e) {
      return e.message;
    }
    await reloadAll();
    return null;
  }

  /// Whether the invoice has products that can go back to stock (decides
  /// if "Restock & Nullify" is offered).
  Future<bool> hasRestockProducts(int invoiceId) async {
    final r = _remote;
    if (r == null) return false;
    try {
      return invoiceHasProducts(await r.api.invoice(r.ws, invoiceId));
    } on ApiException catch (_) {
      return false;
    }
  }

  Future<NullifyPreview> nullifyPreview(int invoiceId) async {
    if (ref.read(invoicesSeedProvider)?.nullifyPreview case final local?) {
      return local(invoiceId);
    }
    final r = _remote;
    if (r == null) {
      throw const ApiException('Connect to the internet to nullify invoices.');
    }
    return r.api.nullifyPreview(r.ws, invoiceId);
  }

  /// Nullify only. [refund] is the web's "source:ID" / "mode:ID" value.
  Future<String?> nullify(
    int invoiceId,
    NullifyPreview preview, {
    required String remarks,
    String? disposition,
    String? refund,
    String reference = '',
  }) async {
    if (ref.read(invoicesSeedProvider)?.nullify case final local?) {
      final err = await local(
        invoiceId,
        remarks: remarks.trim(),
        disposition: disposition,
        refund: refund,
        reference: reference.trim(),
      );
      if (err == null) await reloadAll();
      return err;
    }
    final r = _remote;
    if (r == null) return 'Connect to the internet to nullify invoices.';
    final paid = preview.paymentsToSettle > 0;
    final cash = paid && disposition == 'CASH_REFUND';
    final body = <String, dynamic>{
      'remarks': remarks.trim(),
      'expectedFingerprint': preview.fingerprint,
      if (paid) 'disposition': disposition,
      if (cash && refund != null)
        refund.startsWith('source:') ? 'paymentSourceId' : 'paymentModeId':
            int.tryParse(refund.split(':').last),
      if (cash && reference.trim().isNotEmpty)
        'transactionReference': reference.trim(),
    };
    try {
      await r.api.nullify(r.ws, invoiceId, body);
    } on ApiException catch (e) {
      return e.message;
    }
    await reloadAll();
    return null;
  }
}

final invoicesStore =
    NotifierProvider.autoDispose<InvoicesStore, InvoicesState>(
      InvoicesStore.new,
    );
