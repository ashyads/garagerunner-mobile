import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_config.dart';
import '../../core/api/api_client.dart';
import '../../core/api/api_time.dart';
import '../appointments/appointments_api.dart' show AppointmentChannel;
import 'checkout_store.dart';
import '../../core/names.dart';

/// Checkout's calls, as the web makes them when it opens with
/// `?appointmentId=` (`loadAppointmentCheckoutDetails`).
class CheckoutApi {
  const CheckoutApi(this._api);

  final ApiClient _api;

  /// `GET /appointments/{id}/checkout`: the booking as checkout needs it.
  Future<Map<String, dynamic>> appointment(String ws, int appointmentId) async {
    final res = _ok(
      await _api.get(Endpoints.appointmentCheckout(ws, appointmentId)),
    );
    final data = res['data'];
    if (data is! Map) throw const ApiException('Appointment not found.');
    return Map<String, dynamic>.from(data);
  }

  /// Billing entities (`fetchTaxSetup`).
  Future<List<Ledger>> ledgers(String ws) async {
    final res = await _api.get(Endpoints.taxAccounts(ws));
    final m = _map(res);
    final data = m['data'];
    final list = data is Map
        ? data['accounts']
        : (m['accounts'] ?? (res is List ? res : data));
    return [
      for (final a in _maps(list))
        if (_int(a['id']) case final id?)
          if (a['isActive'] != false)
            Ledger(
              id,
              [a['displayName'], a['tradeName'], a['legalName'], a['type']]
                  .map(_str)
                  .firstWhere((s) => s.isNotEmpty, orElse: () => 'Ledger $id'),
              a['isGst'] == true,
              sources: [
                for (final x in _maps(a['paymentSources']))
                  if ((_int(x['id']), _int(x['paymentModeId'])) case (
                    final id?,
                    final mode?,
                  ))
                    if (x['isActive'] != false)
                      PaymentSource(
                        id: id,
                        modeId: mode,
                        modeName: _str(x['paymentModeName']),
                        label: _str(x['nickname']).isNotEmpty
                            ? _str(x['nickname'])
                            : _str(x['paymentModeName']).ifEmpty('Source $id'),
                      ),
              ],
            ),
    ];
  }

  /// Payment modes (`fetchMasterTypes(["Payment Mode"])`). The FurrCrew
  /// mode comes back apart: it's paid through the app, not picked.
  Future<({List<PaymentMode> modes, int? furrcrew})> paymentModes() async {
    final res = _ok(
      await _api.post(
        Endpoints.masters,
        data: {
          'data': ['Payment Mode'],
        },
      ),
    );
    final modes = <PaymentMode>[];
    int? furrcrew;
    for (final m in _maps(res['data'])) {
      final id = _int(m['id']);
      if (id == null) continue;
      final label = [
        m['displayName'],
        m['label'],
        m['name'],
        m['value'],
      ].map(_str).firstWhere((x) => x.isNotEmpty, orElse: () => 'Mode $id');
      final all = [
        m['displayName'],
        m['label'],
        m['name'],
        m['value'],
      ].map(_str).join(' ').toLowerCase();
      if (all.contains('furrcrew')) {
        furrcrew ??= id;
      } else {
        modes.add(PaymentMode(id, label));
      }
    }
    return (modes: modes, furrcrew: furrcrew);
  }

  /// `POST /invoices` for an appointment. Returns the new invoice's id.
  Future<int?> createInvoice(String ws, Map<String, dynamic> body) async {
    final res = _ok(await _api.post(Endpoints.invoices(ws), data: body));
    final data = res['data'];
    if (data is num) return data.toInt();
    final m = _map(data);
    return _int(m['id']) ?? _int(m['invoiceId']);
  }

  /// The client's advance (credit) balance.
  Future<double> advance(String ws, int customerId) async {
    final res = await _api.get(
      Endpoints.customerAdvanceBalance(ws, customerId),
    );
    return _num(_map(_map(res)['data'])['balance']) ?? 0;
  }

  /// The client's unpaid earlier invoices.
  Future<List<DueInvoice>> dues(String ws, int customerId) async {
    final res = _ok(
      await _api.get(Endpoints.customerDueInvoices(ws, customerId)),
    );
    return [
      for (final d in _maps(res['data']))
        if (_int(d['id']) case final id?)
          DueInvoice(
            id: id,
            number: _str(d['invoiceNumber']),
            date: parseApiTime(d['createdAt']) ?? DateTime.now(),
            balanceDue: _num(d['balanceDue']) ?? 0,
            petName: _blank(titleName(_str(_map(d['petInfo'])['name']))),
            bookingNumber: _blank(_map(d['appointment'])['bookingNumber']),
          ),
    ];
  }

  static Map<String, dynamic> _ok(Object? res) {
    final m = _map(res);
    if (m['success'] == false) {
      throw ApiException(
        _str(m['message']).isNotEmpty
            ? _str(m['message'])
            : 'Something went wrong.',
      );
    }
    return m;
  }
}

final checkoutApiProvider = Provider<CheckoutApi?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : CheckoutApi(api);
});

/// What an appointment brings to checkout.
class AppointmentBill {
  const AppointmentBill({
    required this.customer,
    required this.petId,
    required this.channel,
    required this.visitDate,
    required this.notes,
    required this.lines,
    required this.staff,
  });

  final Customer? customer;
  final int? petId;
  final String channel;
  final DateTime? visitDate;
  final String notes;
  final List<BillLine> lines;
  final List<StaffOption> staff;
}

/// One service or product of the appointment, before it gets a cart id.
class BillLine {
  const BillLine({
    required this.type,
    required this.name,
    required this.qty,
    required this.rate,
    this.mrp,
    this.discount = 0,
    this.gst = 0,
    this.hsn = '',
    this.ledgerId,
    this.staffId,
    this.itemId,
    this.appointmentDetailId,
    this.batchId,
    this.meta = const {},
    this.discountType,
    this.source,
  });

  final ItemType type;
  final String name;
  final double qty;
  final double rate;
  final double? mrp;

  /// Fixed amount off the line.
  final double discount;
  final double gst;
  final String hsn;
  final int? ledgerId;
  final int? staffId;

  /// Service or product id.
  final int? itemId;

  /// Set on a line prepaid in the FurrCrew app.
  final int? appointmentDetailId;
  final int? batchId;
  final Map<String, dynamic> meta;

  /// How [discount] applies; null keeps checkout's default (fixed).
  final DiscountType? discountType;

  /// The appointment row this line came from, as invoice details name it
  /// (`modelType`, `modelId`), so an edit can find its saved price.
  final ({String kind, int id})? source;

  BillLine copyWith({
    double? rate,
    double? discount,
    DiscountType? discountType,
    String? hsn,
    int? ledgerId,
    int? staffId,
    int? batchId,
    Map<String, dynamic>? meta,
  }) => BillLine(
    type: type,
    name: name,
    qty: qty,
    rate: rate ?? this.rate,
    mrp: mrp,
    discount: discount ?? this.discount,
    gst: gst,
    hsn: hsn ?? this.hsn,
    ledgerId: ledgerId ?? this.ledgerId,
    staffId: staffId ?? this.staffId,
    itemId: itemId,
    appointmentDetailId: appointmentDetailId,
    batchId: batchId ?? this.batchId,
    meta: meta ?? this.meta,
    discountType: discountType ?? this.discountType,
    source: source,
  );
}

/// `GET /appointments/{id}/checkout` → [AppointmentBill], mapped the way
/// the web's `loadAppointmentCheckoutDetails` maps it.
AppointmentBill appointmentBillFromJson(Map<String, dynamic> d) {
  final c = _map(d['customer']);
  final pet = _map(d['pet']);
  final team = _map(d['teamMember']);
  final prepaidByApp = (_num(d['userPaymentAmt']) ?? 0) > 0;
  final details = _maps(d['details']);

  Pet petOf(Map<String, dynamic> p) => Pet(
    _int(p['id']) ?? 0,
    titleName(_str(p['name'])),
    titleName(_str(_map(p['breed'])['name'])),
    _str(p['age']),
  );

  final pets = [
    for (final p in _maps(c['pets']))
      if (_int(p['id']) != null) petOf(p),
  ];
  if (pets.isEmpty && _int(pet['id']) != null) pets.add(petOf(pet));

  final staff = <int, String>{};
  void addStaff(Map<String, dynamic> m) {
    if (_int(m['id']) case final id?) {
      staff[id] = titleName(_str(m['name']));
    }
  }

  addStaff(team);

  BillLine? product(Map<String, dynamic> x, String kind) {
    final p = _map(x['product']);
    if (p.isEmpty) return null;
    final rate = _num(p['price']) ?? _num(x['price']) ?? 0;
    return BillLine(
      type: ItemType.product,
      name: titleName(_str(p['name'])).ifEmpty('Unknown Product'),
      qty: _num(x['quantity']) ?? 1,
      rate: rate,
      mrp: _num(p['mrp']) ?? rate,
      gst: _num(_map(x['taxGroup'])['rate']) ?? _num(p['gstPercentage']) ?? 0,
      hsn: _str(p['hsnCode']),
      itemId: _int(p['id']),
      batchId: _int(x['batchId']) ?? _int(_map(x['meta'])['productBatch']),
      meta: _map(x['meta']),
      ledgerId:
          _int(_map(x['billingEntity'])['id']) ??
          _int(_map(p['taxAccount'])['id']),
      source: _int(x['id']) == null ? null : (kind: kind, id: _int(x['id'])!),
    );
  }

  final lines = <BillLine>[
    for (final x in details)
      if (_map(x['service']) case final s when s.isNotEmpty)
        () {
          final member = _map(x['teamMember']);
          addStaff(member);
          final rate = _num(x['price']) ?? _num(s['price']) ?? 0;
          return BillLine(
            type: ItemType.service,
            name: titleName(_str(s['name'])).ifEmpty('Unknown Service'),
            qty: _num(x['quantity']) ?? 1,
            rate: rate,
            discount: x['isPrepaid'] == true || prepaidByApp
                ? 0
                : _num(x['appliedDiscountScale']) ?? 0,
            gst: _num(_map(x['taxGroup'])['rate']) ?? _num(s['totalTax']) ?? 0,
            ledgerId:
                _int(x['prepaidBillingEntityId']) ??
                _int(_map(x['billingEntity'])['id']) ??
                _int(_map(s['taxAccount'])['id']),
            staffId: _int(member['id']) ?? _int(team['id']),
            itemId: _int(s['id']),
            appointmentDetailId: x['isPrepaid'] == true ? _int(x['id']) : null,
            discountType: switch (_str(x['discountType']).toLowerCase()) {
              'fixed' => DiscountType.fixed,
              'percentage' => DiscountType.percentage,
              _ => null,
            },
            source: _int(x['id']) == null
                ? null
                : (kind: 'AppointmentDetail', id: _int(x['id'])!),
          );
        }()
      else
        ?product(x, 'AppointmentDetail'),
    for (final x in _maps(d['products'])) ?product(x, 'AppointmentProduct'),
  ];

  final customerId = _int(c['id']);
  return AppointmentBill(
    customer: customerId == null
        ? null
        : Customer(
            id: '$customerId',
            name: titleName(_str(c['name'])),
            phone: _str(c['phone']),
            email: _str(c['email']),
            pets: pets,
            isAppUser: prepaidByApp,
            prepaid: _num(d['userPaymentAmt']) ?? 0,
          ),
    petId: _int(pet['id']),
    channel:
        AppointmentChannel.fromLabel(_str(d['channel']))?.label ?? 'Walk In',
    visitDate: parseApiTime(d['startDate'] ?? _map(d['event'])['startDate']),
    notes: _str(d['notes']),
    lines: lines,
    staff: [for (final e in staff.entries) StaffOption(e.key, e.value)],
  );
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

List<Map<String, dynamic>> _maps(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
];

String _str(Object? v) => v == null ? '' : '$v'.trim();

String? _blank(Object? v) => _str(v).isEmpty ? null : _str(v);

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

double? _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
