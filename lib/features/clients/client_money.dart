import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_config.dart';
import '../../core/api/api_time.dart';
import '../../core/names.dart';
import '../auth/auth_store.dart';
import '../checkout/checkout_api.dart';
import '../checkout/checkout_store.dart' show Ledger, PaymentMode;

/// A client's advance payments and past dues, as the web's
/// `AddAdvanceDrawer`, `AdvanceHistoryDrawer` and `ClearPastDuesDrawer`
/// load and save them. Amounts are worked in paise, like the web.

final _paiseFmt = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

/// ₹1,234.50: money that can carry paise.
String money2(num v) => _paiseFmt.format(v);

int paiseOf(num v) => (v * 100).round();

/// The web's `moneyPaise`: up to two decimals, 0 to ₹9,99,99,999.99;
/// null when the text isn't such an amount.
int? moneyPaise(String text) {
  final t = text.trim();
  if (!RegExp(r'^(?:\d+|\d*\.\d{1,2})$').hasMatch(t)) return null;
  final v = double.tryParse(t);
  if (v == null || v < 0 || v > 99999999.99) return null;
  return paiseOf(v);
}

// ── Models ──────────────────────────────────────────────────────────────

/// One billing entity's part of a due invoice (a child invoice).
class DueComponent {
  const DueComponent({
    required this.parentInvoiceId,
    required this.invoiceId,
    required this.displayName,
    required this.balanceDue,
    this.billingEntityId,
    this.invoiceNumber,
    this.legacy = false,
  });

  final int parentInvoiceId;
  final int invoiceId;
  final int? billingEntityId;
  final String displayName;
  final double balanceDue;
  final String? invoiceNumber;
  final bool legacy;

  /// The advance target this part belongs to ("legacy" without entity).
  String get entityKey => billingEntityId?.toString() ?? 'legacy';
}

/// An unpaid earlier invoice (`/due-invoices`), split into [components].
class DueBill {
  const DueBill({
    required this.id,
    required this.balanceDue,
    required this.invoiceNumber,
    required this.createdAt,
    required this.components,
    this.bookingNumber,
    this.petName,
    this.childNumbers = const [],
  });

  final int id;
  final double balanceDue;
  final String invoiceNumber;
  final DateTime? createdAt;
  final String? bookingNumber;
  final String? petName;
  final List<DueComponent> components;
  final List<String> childNumbers;

  /// `formatDueInvoiceNumbers`: the child invoice numbers, else its own.
  String get numbers {
    final fromParts = [
      for (final c in components)
        if (!c.legacy && c.invoiceId != id && (c.invoiceNumber ?? '') != '')
          c.invoiceNumber!,
    ];
    final kids = {...(childNumbers.isNotEmpty ? childNumbers : fromParts)};
    return (kids.isNotEmpty ? kids : {invoiceNumber})
        .where((n) => n.isNotEmpty)
        .map((n) => '#$n')
        .join(', ');
  }
}

/// A configured payment source an advance or due can be paid into.
class MoneySource {
  const MoneySource({
    required this.id,
    required this.nickname,
    required this.modeId,
    required this.modeName,
    required this.entityId,
    required this.entityName,
  });

  final int id;
  final String nickname;
  final int modeId;
  final String modeName;
  final int entityId;
  final String entityName;

  String get label =>
      [nickname, modeName, entityName].where((s) => s.isNotEmpty).join(' · ');
}

/// `advances/payment-options`: with sources configured a source is picked,
/// otherwise a plain payment mode.
class MoneyOptions {
  const MoneyOptions({
    required this.hasConfiguredSources,
    this.sources = const [],
  });
  final bool hasConfiguredSources;
  final List<MoneySource> sources;
}

class AdvanceAllocation {
  const AdvanceAllocation(this.number, this.amount, {this.reversed = false});
  final String number;
  final double amount;
  final bool reversed;
}

/// One advance payment (`AdvancePaymentDto`).
class AdvanceRecord {
  const AdvanceRecord({
    required this.id,
    required this.amount,
    required this.balance,
    required this.status,
    required this.date,
    this.source = '',
    this.entityName = '',
    this.reference = '',
    this.notes = '',
    this.allocations = const [],
    this.share = const {},
    this.clientReturn = false,
  });

  final int id;
  final double amount;

  /// What is still unused.
  final double balance;

  /// Unused, PartiallyUsed, Used...
  final String status;
  final DateTime? date;
  final String source;
  final String entityName;
  final String reference;
  final String notes;
  final List<AdvanceAllocation> allocations;

  /// sms / email / whatsapp / app.
  final Map<String, bool> share;

  /// Created by a client return refund.
  final bool clientReturn;

  /// "PartiallyUsed" → "Partially Used".
  String get statusLabel =>
      status.replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' ');
}

// ── Advance → dues (`advanceCreation.ts`) ───────────────────────────────

/// One invoice part an advance can clear (`AdvanceDueOption`).
class AdvanceDueOption {
  const AdvanceDueOption({
    required this.key,
    required this.parentInvoiceId,
    required this.invoiceId,
    required this.label,
    required this.balanceDue,
  });
  final String key;
  final int parentInvoiceId;
  final int invoiceId;
  final String label;
  final double balanceDue;
}

/// `advanceDueOptions`: each component, capped at what the invoice still
/// owes; an old response without components keeps its own invoice.
List<AdvanceDueOption> advanceDueOptions(List<DueBill> bills) => [
  for (final bill in bills) ..._optionsOf(bill),
];

List<AdvanceDueOption> _optionsOf(DueBill bill) {
  var remaining = math.max(0, paiseOf(bill.balanceDue));
  final out = <AdvanceDueOption>[];
  for (final c in bill.components.where((c) => !c.legacy)) {
    final p = math.min(remaining, math.max(0, paiseOf(c.balanceDue)));
    if (p <= 0) continue;
    remaining -= p;
    final number = (c.invoiceNumber ?? '').isNotEmpty
        ? c.invoiceNumber!
        : bill.invoiceNumber;
    out.add(
      AdvanceDueOption(
        key: '${bill.id}:${c.invoiceId}',
        parentInvoiceId: bill.id,
        invoiceId: c.invoiceId,
        balanceDue: p / 100,
        label: '#$number${c.displayName.isEmpty ? '' : ' · ${c.displayName}'}',
      ),
    );
  }
  if (remaining > 0) {
    out.add(
      AdvanceDueOption(
        key: '${bill.id}:${bill.id}',
        parentInvoiceId: bill.id,
        invoiceId: bill.id,
        balanceDue: remaining / 100,
        label: '#${bill.invoiceNumber}',
      ),
    );
  }
  return out;
}

/// `selectedAdvanceAllocations`: the chosen clearances as the API takes
/// them. Throws [FormatException] with the web's message when invalid.
List<Map<String, Object>> advanceAllocations(
  Map<String, String> picked,
  List<AdvanceDueOption> options,
  String amount,
) {
  final received = moneyPaise(amount);
  if (received == null || received <= 0) {
    throw const FormatException(
      'Enter a positive advance amount with at most two decimal places',
    );
  }
  if (picked.isEmpty) {
    throw const FormatException(
      'Select at least one invoice to clear, or turn off due clearance',
    );
  }
  var allocated = 0;
  final out = <Map<String, Object>>[];
  for (final o in options) {
    final text = picked[o.key];
    if (text == null) continue;
    final p = moneyPaise(text);
    if (p == null || p <= 0) {
      throw const FormatException(
        'Enter a positive clearance amount with at most two decimal places',
      );
    }
    if (p > paiseOf(o.balanceDue)) {
      throw const FormatException(
        'Clearance amount cannot exceed the invoice due',
      );
    }
    allocated += p;
    out.add({
      'parentInvoiceId': o.parentInvoiceId,
      'invoiceId': o.invoiceId,
      'amount': p / 100,
    });
  }
  if (allocated > received) {
    throw const FormatException(
      'Due allocations cannot exceed the advance amount',
    );
  }
  return out;
}

// ── Clear Past Dues (`pastDueAdvance.ts`, `pastDueClearance.ts`) ────────

class PastDueAdvance {
  const PastDueAdvance({
    required this.target,
    required this.maximum,
    required this.amount,
    required this.byInvoice,
    this.error,
  });

  /// Entity key, "both", or null when one must be picked.
  final String? target;
  final double maximum;
  final double amount;
  final Map<int, double> byInvoice;
  final String? error;
}

/// `resolveAdvanceTarget`.
String? resolveAdvanceTarget(String? target, List<String> entities) {
  if (entities.length == 1 &&
      (target == null || target == 'both' || target == entities.first)) {
    return entities.first;
  }
  return target == 'both' || entities.contains(target) ? target : null;
}

/// `pastDueAdvance`: how much advance goes to which selected part, the
/// highest due first.
PastDueAdvance pastDueAdvance(
  List<DueComponent> parts,
  double balance, {
  required bool enabled,
  required double? requested,
  required String? target,
}) {
  final grouped = <String, double>{};
  for (final p in parts) {
    grouped[p.entityKey] = (grouped[p.entityKey] ?? 0) + p.balanceDue;
  }
  final resolved = resolveAdvanceTarget(target, grouped.keys.toList());
  final capacity = grouped.entries
      .where((e) => resolved == 'both' || e.key == resolved)
      .fold<double>(0, (s, e) => s + e.value);
  final maximum = paiseOf(math.max(0, math.min(balance, capacity))) / 100;
  final amount = enabled && resolved != null
      ? math.max(0.0, math.min(maximum, requested ?? maximum))
      : 0.0;
  String? error;
  if (enabled) {
    if (resolved == null) {
      error = 'Select where to apply the advance.';
    } else if (requested != null &&
        (requested <= 0 ||
            requested > maximum + 0.005 ||
            (requested * 100 - (requested * 100).round()).abs() > 0.00001)) {
      error =
          'Enter an advance amount greater than zero and up to '
          '₹${maximum.toStringAsFixed(2)}, with at most 2 decimals.';
    }
  }
  final byInvoice = {for (final p in parts) p.invoiceId: 0.0};
  var left = paiseOf(amount);
  final sorted = [...parts]
    ..sort((a, b) => b.balanceDue.compareTo(a.balanceDue));
  for (final p in sorted) {
    if (resolved != 'both' && resolved != p.entityKey) continue;
    final applied = math.min(left, math.max(0, paiseOf(p.balanceDue)));
    byInvoice[p.invoiceId] = applied / 100;
    left -= applied;
  }
  return PastDueAdvance(
    target: resolved,
    maximum: maximum,
    amount: amount,
    byInvoice: byInvoice,
    error: error,
  );
}

/// What the user typed for one selected part.
class DuePayment {
  const DuePayment({this.amount, this.sourceId, this.modeId});
  final String? amount;
  final int? sourceId;
  final int? modeId;

  DuePayment copyWith({String? amount, int? sourceId, int? modeId}) =>
      DuePayment(
        amount: amount ?? this.amount,
        sourceId: sourceId ?? this.sourceId,
        modeId: modeId ?? this.modeId,
      );
}

class ClearanceRow {
  const ClearanceRow({
    required this.part,
    required this.payment,
    required this.input,
    required this.capacity,
    required this.advance,
    required this.external,
    required this.amount,
    required this.remainingDue,
    required this.item,
    this.error,
  });

  final DueComponent part;
  final DuePayment payment;

  /// The new-money amount shown in the field.
  final String input;

  /// The most new money this part can take (due minus advance).
  final double capacity;
  final double advance;
  final double external;

  /// Advance + new money settled now.
  final double amount;
  final double remainingDue;
  final Map<String, Object?> item;
  final String? error;
}

class Clearance {
  const Clearance(this.rows);
  final List<ClearanceRow> rows;

  List<Map<String, Object?>> get items => [
    for (final r in rows)
      if (r.amount > 0 && r.error == null) r.item,
  ];

  static double _sum(Iterable<double> v) =>
      v.fold<int>(0, (s, x) => s + paiseOf(x)) / 100;

  double get externalTotal => _sum(rows.map((r) => r.external));
  double get totalClearing => _sum(rows.map((r) => r.amount));
  double get remainingDue => _sum(rows.map((r) => r.remainingDue));
  String? get error =>
      rows.map((r) => r.error).firstWhere((e) => e != null, orElse: () => null);
}

/// `pastDueClearance`: per selected part, the new money (defaulting to
/// the rest of its due), checked, and the request item.
Clearance pastDueClearance(
  List<DueComponent> parts,
  Map<int, DuePayment> payments,
  Map<int, double> advanceByInvoice, {
  required bool hasConfiguredSources,
  required Set<int> sourceIds,
  required Set<int> modeIds,
}) {
  final hasAdvance = advanceByInvoice.values.any((a) => a > 0);
  return Clearance([
    for (final part in parts)
      () {
        final pay = payments[part.invoiceId] ?? const DuePayment();
        final due = paiseOf(part.balanceDue);
        final adv = paiseOf(advanceByInvoice[part.invoiceId] ?? 0);
        final capacity = math.max(0, due - adv);
        final picked = hasConfiguredSources ? pay.sourceId : pay.modeId;
        final input = capacity == 0
            ? '0'
            : pay.amount ??
                  ((hasAdvance && picked == null ? 0 : capacity) / 100)
                      .toString();
        final value = double.tryParse(input.isEmpty ? '0' : input);
        final p = value == null ? null : paiseOf(value);
        final valid =
            RegExp(r'^\d*(?:\.\d{0,2})?$').hasMatch(input) &&
            p != null &&
            p >= 0 &&
            p <= capacity;
        final external = valid ? p : 0;
        final settled = adv + external;
        final known = hasConfiguredSources
            ? sourceIds.contains(pay.sourceId)
            : modeIds.contains(pay.modeId);
        final error = !valid
            ? 'Enter a payment from ₹0.00 to '
                  '₹${(capacity / 100).toStringAsFixed(2)}, with up to 2 '
                  'decimals.'
            : external > 0 && !known
            ? 'Select a payment ${hasConfiguredSources ? 'source' : 'mode'}.'
            : null;
        return ClearanceRow(
          part: part,
          payment: pay,
          input: input,
          capacity: capacity / 100,
          advance: adv / 100,
          external: external / 100,
          amount: settled / 100,
          remainingDue: math.max(0, due - settled) / 100,
          error: error,
          item: {
            'parentInvoiceId': part.parentInvoiceId,
            'invoiceId': part.invoiceId,
            'billingEntityId': part.billingEntityId,
            'amount': settled / 100,
            'expectedBalanceDue': due / 100,
            'advanceAmount': adv / 100,
            if (external > 0 && hasConfiguredSources)
              'paymentSourceId': pay.sourceId,
            if (external > 0 && !hasConfiguredSources)
              'paymentModeId': pay.modeId,
          },
        );
      }(),
  ]);
}

// ── API ─────────────────────────────────────────────────────────────────

class ClientMoneyApi {
  const ClientMoneyApi(this._api);
  final ApiClient _api;

  static String _advances(String ws, int clientId) =>
      '/api/v1/workspaces/$ws/customers/$clientId/advances';

  Future<MoneyOptions> options(String ws, int clientId) async {
    final d = _data(
      await _api.get('${_advances(ws, clientId)}/payment-options'),
    );
    return MoneyOptions(
      hasConfiguredSources: d['hasConfiguredSources'] == true,
      sources: [
        for (final s in _maps(d['sources']))
          if ((_int(s['id']), _int(s['paymentModeId'])) case (
            final id?,
            final mode?,
          ))
            MoneySource(
              id: id,
              nickname: _str(s['nickname']),
              modeId: mode,
              modeName: _str(s['paymentModeName']),
              entityId: _int(s['billingEntityId']) ?? 0,
              entityName: _str(s['billingEntityName']),
            ),
      ],
    );
  }

  /// Unused advance the client can spend.
  Future<double> balance(String ws, int clientId) async {
    final d = _data(
      await _api.get(Endpoints.customerAdvanceBalance(ws, clientId)),
    );
    return _num(d['balance']) ?? 0;
  }

  Future<List<AdvanceRecord>> history(String ws, int clientId) async {
    final res = await _api.get(_advances(ws, clientId));
    final data = res is Map ? res['data'] : res;
    return [for (final a in _maps(data)) ?_advance(a)];
  }

  Future<void> createAdvance(
    String ws,
    int clientId,
    Map<String, Object?> body,
  ) => _api.post(_advances(ws, clientId), data: body);

  /// Only the note and sharing change once an advance exists.
  Future<void> updateAdvance(
    String ws,
    int clientId,
    int id, {
    required String notes,
    required Map<String, bool> share,
  }) => _api.put(
    '${_advances(ws, clientId)}/$id',
    data: {'notes': notes, 'shareMeta': share},
  );

  Future<void> deleteAdvance(String ws, int clientId, int id) =>
      _api.delete('${_advances(ws, clientId)}/$id');

  /// `/due-invoices`, with old answers (no components) given one part.
  Future<List<DueBill>> dues(String ws, int clientId) async {
    final res = await _api.get(Endpoints.customerDueInvoices(ws, clientId));
    if (res is Map && res['success'] == false) {
      throw ApiException(
        _str(res['message']).isEmpty
            ? 'Failed to load outstanding invoices'
            : _str(res['message']),
      );
    }
    return [
      for (final b in _maps(res is Map ? res['data'] : res))
        if (_int(b['id']) case final id?) _bill(id, b),
    ];
  }

  /// `clearPastDues`. Returns the parent invoices now fully cleared.
  Future<List<int>> clearDues(
    String ws,
    int clientId, {
    required List<Map<String, Object?>> items,
    required DateTime paymentDate,
    String? reference,
  }) async {
    final d = _data(
      await _api.post(
        '${Endpoints.customerDueInvoices(ws, clientId)}/clear',
        data: {
          'items': items,
          'paymentDate': DateFormat('yyyy-MM-dd').format(paymentDate),
          'transactionReference': ?reference,
        },
      ),
    );
    return [
      for (final id in (d['clearedParentInvoiceIds'] as List? ?? [])) ?_int(id),
    ];
  }

  static DueBill _bill(int id, Map<String, dynamic> b) {
    final number = _str(b['invoiceNumber']);
    final due = _num(b['balanceDue']) ?? 0;
    final parts = [
      for (final c in _maps(b['components']))
        if (_int(c['invoiceId']) case final cid?)
          DueComponent(
            parentInvoiceId: _int(c['parentInvoiceId']) ?? id,
            invoiceId: cid,
            billingEntityId: _int(c['billingEntityId']),
            displayName: _str(c['displayName']),
            balanceDue: _num(c['balanceDue']) ?? 0,
            invoiceNumber: _str(c['invoiceNumber']).isEmpty
                ? null
                : _str(c['invoiceNumber']),
            legacy: c['legacy'] == true,
          ),
    ];
    final pet = b['petInfo'] is Map ? b['petInfo'] as Map : const {};
    final appt = b['appointment'] is Map ? b['appointment'] as Map : const {};
    return DueBill(
      id: id,
      balanceDue: due,
      invoiceNumber: number,
      createdAt: parseApiTime(b['createdAt']),
      bookingNumber: _str(appt['bookingNumber']).isEmpty
          ? null
          : _str(appt['bookingNumber']),
      petName: _str(pet['name']).isEmpty ? null : titleName(_str(pet['name'])),
      childNumbers: [
        for (final n in (b['childInvoiceNumbers'] as List? ?? [])) '$n',
      ],
      components: parts.isNotEmpty
          ? parts
          : [
              DueComponent(
                parentInvoiceId: id,
                invoiceId: id,
                displayName: 'Legacy Invoice',
                balanceDue: due,
                invoiceNumber: number,
                legacy: true,
              ),
            ],
    );
  }

  static AdvanceRecord? _advance(Map<String, dynamic> a) {
    final id = _int(a['id']);
    if (id == null) return null;
    final snap = a['paymentSourceSnapshot'] is Map
        ? a['paymentSourceSnapshot'] as Map
        : const {};
    final mode = a['paymentMode'] is Map ? a['paymentMode'] as Map : const {};
    final meta = a['meta'] is Map ? a['meta'] as Map : const {};
    final share = a['shareMeta'] is Map ? a['shareMeta'] as Map : const {};
    return AdvanceRecord(
      id: id,
      amount: _num(a['amount']) ?? 0,
      balance: _num(a['balanceAmount']) ?? 0,
      status: _str(a['status']),
      date: parseApiTime(a['advanceDate']),
      source: [
        snap['nickname'],
        mode['label'],
        mode['name'],
        a['paymentMethod'],
      ].map(_str).firstWhere((s) => s.isNotEmpty, orElse: () => ''),
      entityName: _str(snap['billingEntityName']),
      reference: _str(a['referenceId']).trim(),
      notes: _str(a['notes']),
      clientReturn: meta['source'] == 'CLIENT_RETURN',
      share: {for (final e in share.entries) '${e.key}': e.value == true},
      allocations: [
        for (final x in _maps(a['allocations']))
          AdvanceAllocation(
            _str(x['billingInvoiceNumber']).isNotEmpty
                ? _str(x['billingInvoiceNumber'])
                : _str(x['invoiceNumber']),
            _num(x['amount']) ?? 0,
            reversed: x['status'] == 'Reversed',
          ),
      ],
    );
  }

  static Map<String, dynamic> _data(Object? res) {
    if (res is Map && res['success'] == false) {
      throw ApiException(
        _str(res['message']).isEmpty ? 'Request failed' : _str(res['message']),
      );
    }
    final d = res is Map ? (res['data'] ?? res) : null;
    return d is Map ? Map<String, dynamic>.from(d) : const {};
  }
}

List<Map<String, dynamic>> _maps(Object? v) => [
  for (final e in (v is List ? v : const []))
    if (e is Map) Map<String, dynamic>.from(e),
];
int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
String _str(Object? v) => v == null ? '' : '$v';

final clientMoneyApiProvider = Provider<ClientMoneyApi?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : ClientMoneyApi(api);
});

// ── Store ───────────────────────────────────────────────────────────────

class ClientMoney {
  const ClientMoney({
    this.loading = false,
    this.error,
    this.options,
    this.modes = const [],
    this.bills = const [],
    this.entities = const {},
    this.balance = 0,
    this.history = const [],
  });

  final bool loading;
  final String? error;
  final MoneyOptions? options;
  final List<PaymentMode> modes;
  final List<DueBill> bills;

  /// Billing entity names by id.
  final Map<int, String> entities;
  final double balance;
  final List<AdvanceRecord> history;

  double get dueTotal =>
      bills.fold<int>(0, (s, b) => s + paiseOf(b.balanceDue)) / 100;

  bool get hasSources => options?.hasConfiguredSources ?? false;

  ClientMoney copyWith({
    bool? loading,
    String? Function()? error,
    MoneyOptions? options,
    List<PaymentMode>? modes,
    List<DueBill>? bills,
    Map<int, String>? entities,
    double? balance,
    List<AdvanceRecord>? history,
  }) => ClientMoney(
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
    options: options ?? this.options,
    modes: modes ?? this.modes,
    bills: bills ?? this.bills,
    entities: entities ?? this.entities,
    balance: balance ?? this.balance,
    history: history ?? this.history,
  );
}

/// One client's advances and dues, loaded when a money sheet opens.
class ClientMoneyStore extends Notifier<ClientMoney> {
  ClientMoneyStore(this.clientId);
  final int clientId;
  int _load = 0;

  @override
  ClientMoney build() => const ClientMoney();

  String? get _ws => ref.read(authStore).user?.workspaceId;
  ClientMoneyApi? get _api => ref.read(clientMoneyApiProvider);

  /// Everything the advance and dues sheets need: payment sources or
  /// modes, due invoices, entities and the advance balance.
  Future<void> loadPayments() async {
    final api = _api, ws = _ws;
    final checkout = ref.read(checkoutApiProvider);
    if (api == null || ws == null || checkout == null) return;
    final n = ++_load;
    state = state.copyWith(loading: true, error: () => null);
    final r = await (
      _try(api.options(ws, clientId)),
      _try(checkout.paymentModes()),
      _try(api.dues(ws, clientId)),
      _try(api.balance(ws, clientId)),
      _try(checkout.ledgers(ws)),
    ).wait;
    if (!ref.mounted || n != _load) return;
    final err = r.$1.$2 ?? r.$2.$2 ?? r.$3.$2 ?? r.$4.$2;
    if (err != null) {
      state = state.copyWith(loading: false, error: () => err);
      return;
    }
    state = state.copyWith(
      loading: false,
      options: r.$1.$1,
      modes: r.$2.$1!.modes,
      bills: r.$3.$1,
      balance: r.$4.$1,
      // Entity names are only labels; dues still work without them.
      entities: {for (final l in r.$5.$1 ?? const <Ledger>[]) l.id: l.name},
    );
  }

  Future<void> loadHistory() async {
    final api = _api, ws = _ws;
    if (api == null || ws == null) return;
    final n = ++_load;
    state = state.copyWith(loading: true, error: () => null);
    final r = await (
      _try(api.history(ws, clientId)),
      _try(api.balance(ws, clientId)),
    ).wait;
    if (!ref.mounted || n != _load) return;
    final err = r.$1.$2 ?? r.$2.$2;
    state = err != null
        ? state.copyWith(loading: false, error: () => err)
        : state.copyWith(loading: false, history: r.$1.$1, balance: r.$2.$1);
  }

  /// Runs [call]; returns its error message, or null.
  Future<String?> _run(
    Future<void> Function(ClientMoneyApi, String) call,
  ) async {
    final api = _api, ws = _ws;
    if (api == null || ws == null) return 'Not signed in.';
    try {
      await call(api, ws);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> createAdvance(Map<String, Object?> body) =>
      _run((api, ws) => api.createAdvance(ws, clientId, body));

  Future<String?> updateAdvance(
    int id, {
    required String notes,
    required Map<String, bool> share,
  }) => _run(
    (api, ws) =>
        api.updateAdvance(ws, clientId, id, notes: notes, share: share),
  );

  Future<String?> deleteAdvance(int id) async {
    final err = await _run((api, ws) => api.deleteAdvance(ws, clientId, id));
    if (err == null && ref.mounted) await loadHistory();
    return err;
  }

  /// Pays the chosen parts. On success the due list is fetched again; a
  /// failed refresh is not a failed payment.
  Future<String?> clearDues(
    List<Map<String, Object?>> items, {
    required DateTime paymentDate,
    String? reference,
  }) async {
    final err = await _run(
      (api, ws) => api.clearDues(
        ws,
        clientId,
        items: items,
        paymentDate: paymentDate,
        reference: reference,
      ),
    );
    if (err != null || !ref.mounted) return err;
    final api = _api, ws = _ws;
    if (api != null && ws != null) {
      try {
        final bills = await api.dues(ws, clientId);
        if (ref.mounted) state = state.copyWith(bills: bills);
      } on ApiException {
        // Paid; the next open reloads the dues.
      }
    }
    return null;
  }

  /// The value, or the API's error message, without throwing.
  static Future<(T?, String?)> _try<T>(Future<T> f) async {
    try {
      return (await f, null);
    } on ApiException catch (e) {
      return (null, e.message);
    }
  }
}

final clientMoneyStore =
    NotifierProvider.family<ClientMoneyStore, ClientMoney, int>(
      ClientMoneyStore.new,
    );
