import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart' show ApiException;
import '../../core/api/api_config.dart' show GarageEndpoints;
import '../data/customers_api.dart' show vehicleNo;
import '../data/garage_api.dart';
import '../data/garage_data.dart' show formatPlate;
import '../data/garage_stores.dart';
import 'garage_invoices.dart';

// Bills, receipts and what checkout needs, from the GarageRunner API in a
// real session (`src/data/billingApi.ts` on the dashboard). Sample
// sessions keep the bills on the phone.

/// The server's ledger slots and the app's ledger ids.
const ledgerIdOf = {'gst': 1, 'exempt': 2};
String ledgerSlotOf(int? id) => id == 2 ? 'exempt' : 'gst';

/// The channel the server gives internal workshop use; those bills stay
/// off the Invoices list.
const workshopUse = 'Workshop Use';

/// Checkout's item ids for the server's catalog: this plus its place in
/// [ServerBilling.catalog].
const serverItemBase = 50000;

double _d(Object? x) => (x as num?)?.toDouble() ?? 0;
double _r2(num x) => (x * 100).roundToDouble() / 100;

/// CO-1048 → 1048, the id the screens link by.
int billIdOf(String no) => int.tryParse(no.replaceAll(RegExp(r'\D'), '')) ?? 0;

/// What the server has for billing: the bills, the catalog, the ledgers,
/// the mechanics and the channels.
class ServerBilling {
  const ServerBilling({
    required this.bills,
    required this.catalog,
    required this.ledgers,
    required this.mechanics,
    required this.channels,
    required this.jobs,
  });

  /// Bills for customers, newest first (workshop use left out).
  final List<GarageBill> bills;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> ledgers;

  /// Mechanic names to user ids.
  final Map<String, String> mechanics;
  final List<String> channels;

  /// The job card each bill was made from, by bill id.
  final Map<int, String> jobs;

  /// The catalog id of checkout item [itemId], when it is a server item.
  String? catalogIdOf(int? itemId) {
    final at = (itemId ?? -1) - serverItemBase;
    return at >= 0 && at < catalog.length ? '${catalog[at]['id']}' : null;
  }

  /// Checkout's item id for catalog id [id].
  int? itemIdOf(String id) {
    final at = catalog.indexWhere((c) => '${c['id']}' == id);
    return at < 0 ? null : serverItemBase + at;
  }
}

/// A server bill as the screens show it. Lines and payments include GST,
/// as the app's checkout counts them.
GarageBill billFromApi(Map<String, dynamic> b) {
  DateTime at(Object? iso) =>
      DateTime.tryParse('${iso ?? ''}')?.toLocal() ?? DateTime.now();
  final totals = (b['totals'] as Map?) ?? const {};
  final plate = '${b['vehicle_plate'] ?? ''}';
  return GarageBill(
    id: billIdOf('${b['number']}'),
    no: '${b['number']}',
    at: at(b['created_at']),
    channel: '${b['channel'] ?? 'Walk-in'}',
    customerId: (b['customer_code'] as num?)?.toInt(),
    vehicleId: b['vehicle_code'] == null
        ? null
        : vehicleNo('${b['vehicle_code']}'),
    customerName: '${b['customer_name'] ?? ''}',
    customerPhone: '${b['customer_phone'] ?? ''}',
    vehicleName: '${b['vehicle_label'] ?? ''}',
    vehiclePlate: plate.isEmpty ? '' : formatPlate(plate),
    notes: '${b['notes'] ?? ''}',
    draft: b['draft'] == true,
    lines: [
      for (final l in (b['lines'] as List? ?? const []).cast<Map>())
        () {
          final g = 1 + _d(l['gst']) / 100;
          final pct = l['discount_type'] == 'pct';
          return BillLine(
            name: '${l['name']}',
            product: l['kind'] == 'part',
            ledger: ledgerIdOf['${l['ledger']}'] ?? 1,
            qty: _d(l['qty']),
            rate: _r2(_d(l['rate']) * g),
            mrp: _r2(_d(l['mrp']) * g),
            discount: pct ? _d(l['discount']) : _r2(_d(l['discount']) * g),
            pct: pct,
            gst: _d(l['gst']),
            hsn: '${l['hsn_sac'] ?? ''}',
            mechanic: '${l['mechanic'] ?? ''}',
            lineId: '${l['id'] ?? ''}',
            itemId: '${l['item_id'] ?? ''}',
          );
        }(),
    ],
    overallDiscount: _d(totals['overall_discount']),
    due: _d(totals['due']),
    payments: [
      for (final p in (b['payments'] as List? ?? const []).cast<Map>())
        BillPayment(
          '${p['mode']}',
          _d(p['amount']),
          // A payment taken without a ledger shows on the first one.
          ledger: ledgerIdOf['${p['ledger']}'] ?? 1,
          at: at(p['at']),
          receiptNo: p['receipt_no'] as String?,
          reference: '${p['reference'] ?? ''}',
          note: '${p['note'] ?? ''}',
          fromAdvance: p['mode'] == 'Advance'
              ? [
                  for (final a
                      in (p['advance_allocations'] as List? ?? const [])
                          .cast<Map>())
                    '${a['number']}',
                ].join(', ')
              : '',
        ),
    ],
  );
}

/// Bill [b] as the server takes it (without payments). Rates go back
/// before GST.
Map<String, dynamic> billToApi(
  GarageBill b, {
  required Map<String, String> mechanics,
  String? jobCard,
}) => {
  'job_card_id': jobCard,
  'customer_id': b.customerId == null ? null : '${b.customerId}',
  'vehicle_id': b.vehicleId == null ? null : '${b.vehicleId}',
  'channel': b.channel,
  'lines': [
    for (final l in b.lines)
      () {
        final g = 1 + l.gst / 100;
        return {
          'item_id': l.itemId.isEmpty ? null : l.itemId,
          'name': l.name,
          'kind': l.product ? 'part' : 'labour',
          'ledger': ledgerSlotOf(l.ledger),
          'mechanic_id': mechanics[l.mechanic],
          'qty': l.qty,
          'rate': _r2(l.rate / g),
          'mrp': _r2((l.mrp ?? l.rate) / g),
          'discount': l.pct ? l.discount : _r2(l.discount / g),
          'discount_type': l.pct ? 'pct' : 'fixed',
          'gst': l.gst,
        };
      }(),
  ],
  'overall_discount': b.overallDiscount,
  'overall_discount_type': 'fixed',
  'discount_apply_to': 'split',
  'due': b.due,
  'due_apply_to': 'split',
  'notes': b.notes.trim().isEmpty ? null : b.notes.trim(),
};

/// Money taken now: not what the bill already had (it has a receipt), nor
/// set from an advance.
List<Map<String, dynamic>> newPaymentsToApi(List<BillPayment> ps) => [
  for (final p in ps)
    if (p.amount > 0 &&
        p.receiptNo == null &&
        p.fromAdvance.isEmpty &&
        p.mode != 'Advance')
      {
        'mode': p.mode,
        'amount': _r2(p.amount),
        'ledger': ledgerSlotOf(p.ledger),
        'reference': p.reference.isEmpty ? null : p.reference,
        'note': p.note.isEmpty ? null : p.note,
      },
];

Future<List<Map<String, dynamic>>> _every(
  GarageApi api,
  String path, [
  Map<String, dynamic> query = const {},
]) async {
  final out = <Map<String, dynamic>>[];
  while (true) {
    final page = await api.page(
      path,
      (j) => j,
      query: {...query, 'skip': out.length, 'limit': 200},
    );
    out.addAll(page.items);
    if (page.items.isEmpty || out.length >= page.total) return out;
  }
}

/// The server's billing records in a real session; null on sample data.
final serverBillingProvider = FutureProvider<ServerBilling?>((ref) async {
  final api = ref.watch(garageApiProvider);
  if (api == null) return null;
  final (opts, catalog, raw) = await (
    api.get(
      GarageEndpoints.checkoutOptions,
      (j) => Map<String, dynamic>.from(j as Map),
    ),
    _every(api, GarageEndpoints.catalog, {'include_inactive': true}),
    _every(api, GarageEndpoints.invoices, {'full': true}),
  ).wait;
  final billed = [
    for (final b in raw)
      if (b['channel'] != workshopUse) b,
  ];
  return ServerBilling(
    bills: [for (final b in billed) billFromApi(b)],
    catalog: catalog,
    ledgers: [
      for (final l in (opts['ledgers'] as List? ?? const []).cast<Map>())
        Map<String, dynamic>.from(l),
    ],
    mechanics: {
      for (final m in (opts['mechanics'] as List? ?? const []).cast<Map>())
        '${m['name']}': '${m['id']}',
    },
    channels: [
      for (final c in opts['channels'] as List? ?? const [])
        if (c != workshopUse) '$c',
    ],
    jobs: {
      for (final b in billed)
        if (b['job_card_number'] != null)
          billIdOf('${b['number']}'): '${b['job_card_number']}',
    },
  );
});

/// The server's message for a failed save.
String apiError(Object e) => e is ApiException ? e.message : '$e';

/// Saves to the server, for screens and stores alike (real sessions only).
final billsServer = Provider<BillsServer>(BillsServer.new);

class BillsServer {
  BillsServer(this.ref);
  final Ref ref;

  /// Loads the bills again after a save, and the customers' dues with them.
  Future<void> refresh() async {
    ref.invalidate(serverBillingProvider);
    await ref.read(serverBillingProvider.future);
    // Their dues changed; a store nobody has opened loads fresh anyway
    if (ref.exists(customersStore)) {
      await ref.read(customersStore.notifier).reload();
    }
  }

  /// Saves bill [b] made in checkout: a new bill (or draft), or workshop
  /// use. Returns its number.
  Future<String> createBill(
    GarageBill b, {
    required bool draft,
    String? jobCard,
  }) async {
    final api = ref.read(garageApiProvider)!;
    final server = await ref.read(serverBillingProvider.future);
    final out = await api.post(GarageEndpoints.invoices, {
      ...billToApi(
        b,
        mechanics: server?.mechanics ?? const {},
        jobCard: jobCard,
      ),
      'draft': draft,
      'payments': draft ? const [] : newPaymentsToApi(b.payments),
    }, (j) => Map<String, dynamic>.from(j as Map));
    await refresh();
    return '${out['number']}';
  }

  /// Saves an edit over bill [no]: [b] is the edited bill, [payments] the
  /// money taken now. A draft turned into a bill is finalized with them; a
  /// generated bill collects them after the edit.
  Future<void> editBill(
    String no,
    GarageBill b, {
    required bool wasDraft,
    required bool draft,
    required List<BillPayment> payments,
  }) async {
    final api = ref.read(garageApiProvider)!;
    final server = await ref.read(serverBillingProvider.future);
    Map<String, dynamic> json(Object? j) => Map<String, dynamic>.from(j as Map);
    await api.put(GarageEndpoints.invoice(no), {
      ...billToApi(
        b,
        mechanics: server?.mechanics ?? const {},
        jobCard: server?.jobs[billIdOf(no)],
      ),
      'draft': wasDraft,
      'payments': const [],
    }, json);
    final pays = newPaymentsToApi(payments);
    if (wasDraft && !draft) {
      await api.post(GarageEndpoints.invoiceFinalize(no), {
        'payments': pays,
      }, json);
    } else if (!wasDraft && pays.isNotEmpty) {
      await api.post(GarageEndpoints.invoicePayments(no), {
        'payments': pays,
      }, json);
    }
    await refresh();
  }

  Future<void> discardDraft(String no) async {
    await ref.read(garageApiProvider)!.delete(GarageEndpoints.invoice(no));
    await refresh();
  }

  /// Money received against bills (bill number → ₹); each bill gives its own
  /// receipt. Their numbers.
  Future<List<String>> collect(
    Map<String, double> allocations, {
    required String mode,
    String reference = '',
    String note = '',
  }) async {
    final api = ref.read(garageApiProvider)!;
    final receipts = <String>[];
    try {
      for (final MapEntry(key: no, value: amount) in allocations.entries) {
        if (amount <= 0) continue;
        final out = await api.post(
          GarageEndpoints.invoicePayments(no),
          {
            'payments': [
              {
                'mode': mode,
                'amount': _r2(amount),
                'reference': reference.isEmpty ? null : reference,
                'note': note.isEmpty ? null : note,
              },
            ],
          },
          (j) => Map<String, dynamic>.from(j as Map),
        );
        final last = (out['payments'] as List? ?? const []).lastOrNull;
        if (last is Map && last['receipt_no'] != null) {
          receipts.add('${last['receipt_no']}');
        }
      }
    } finally {
      await refresh();
    }
    return receipts;
  }
}

/// The job card checkout was opened from (`JC-001`): the bill is made for
/// it. Set by `openJobCheckout`, cleared by any other checkout.
final checkoutJobCard = NotifierProvider<CheckoutJobCard, String?>(
  CheckoutJobCard.new,
);

class CheckoutJobCard extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? number) => state = number;
}
