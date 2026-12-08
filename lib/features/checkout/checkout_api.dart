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

  /// The add-item search (`LedgerItemRow`): products and services
  /// (`fetchProductServices`), or products only (`fetchProducts`) for
  /// clinic dispensing and walk-in customers. 20 results, as on the web.
  Future<List<CatalogItem>> catalog(
    String ws,
    String search, {
    required bool productsOnly,
  }) async {
    final res = await _api.get(
      productsOnly ? Endpoints.products(ws) : Endpoints.productServices(ws),
      query: {
        if (search.isNotEmpty) 'search': search,
        // `fetchProducts` turns page 1 into 0; `fetchProductServices`
        // sends it as given.
        'page': productsOnly ? 0 : 1,
        'size': 20,
      },
    );
    final rows = res is List ? _maps(res) : _maps(_map(res)['data']);
    return [
      for (final r in rows)
        if (productsOnly || _str(r['entityType']) == 'product')
          ...catalogProduct(productsOnly ? r : _map(r['dto']))
        else if (_str(r['entityType']) == 'service')
          ?catalogService(_map(r['dto'])),
    ];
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
  Future<int?> createInvoice(String ws, Map<String, dynamic> body) async =>
      _invoiceId(_ok(await _api.post(Endpoints.invoices(ws), data: body)));

  /// `POST /appointments/quick-checkout` (`quickCheckout`): a bill with no
  /// appointment behind it. The server books the visit and invoices it.
  Future<int?> quickCheckout(String ws, Map<String, dynamic> body) async =>
      _invoiceId(_ok(await _api.post(Endpoints.quickCheckout(ws), data: body)));

  int? _invoiceId(Map<String, dynamic> res) {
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

double _taxRate(Map<String, dynamic> group) {
  final taxes = _maps(group['taxes']);
  if (taxes.isNotEmpty) {
    return taxes.fold(0, (sum, t) => sum + (_num(t['rate']) ?? 0));
  }
  return _num(group['rate']) ?? 0;
}

/// A service as the add-item search lists it (`handleSelect`).
CatalogItem? catalogService(Map<String, dynamic> s) {
  final id = _int(s['id']);
  if (id == null) return null;
  return CatalogItem(
    itemId: id,
    name: titleName(_str(s['name'])).ifEmpty('Unknown Service'),
    type: ItemType.service,
    mrp: _num(s['price']) ?? 0,
    gst: _taxRate(_map(s['taxGroup'])),
    hsn: _str(s['sacCode']),
  );
}

/// A product as the add-item search lists it: one entry per batch when
/// it has batches (named "Product - Batch"), else the product itself.
List<CatalogItem> catalogProduct(Map<String, dynamic> p) {
  final id = _int(p['id']);
  if (id == null) return const [];
  final sale = _map(p['sale']);
  final name = titleName(_str(p['name'])).ifEmpty('Unknown Product');
  final rate = _pos(sale['price']) ?? 0;
  final mrp = _pos(sale['mrp']) ?? rate;
  final gst = _taxRate(_map(sale['taxGroup']));
  final hsn = _str(p['hsnCode']).ifEmpty(_str(sale['hsnNumber']));
  final measure = _str(p['measureName']);
  final unit = _str(
    _map(p['dispenseUnitDto'])['displayName'],
  ).ifEmpty(measure).ifEmpty('unit');
  final pack = _str(
    _map(p['packUnitDto'])['displayName'],
  ).ifEmpty(measure).ifEmpty('unit');
  final perPack = _int(p['unitsPerPack']) ?? 1;
  int? stockOf(Object? v) => _num(v)?.floor();
  final batches = _maps(p['batches']);
  if (batches.isEmpty) {
    return [
      CatalogItem(
        itemId: id,
        name: name,
        type: ItemType.product,
        mrp: mrp,
        price: rate,
        gst: gst,
        hsn: hsn,
        stock: stockOf(_map(p['stock'])['quantity']) ?? 0,
        unit: unit,
        packUnit: pack,
        unitsPerPack: perPack,
      ),
    ];
  }
  return [
    for (final b in batches)
      if (_int(b['id']) case final batchId?)
        () {
          final number = _str(b['batchNumber']);
          final sell = _pos(b['salePrice']);
          final configured =
              _map(b['purchaseUomDto']).isNotEmpty ||
              _map(b['dispenseUomDto']).isNotEmpty;
          return CatalogItem(
            itemId: id,
            batchId: batchId,
            product: name,
            batchCount: batches.length,
            name: number.isEmpty ? name : '$name - $number',
            type: ItemType.product,
            mrp: _pos(b['mrp']) ?? sell ?? mrp,
            price: sell ?? rate,
            gst: gst,
            hsn: hsn,
            stock:
                stockOf(b['availableQuantity']) ??
                stockOf(_map(p['stock'])['quantity']) ??
                0,
            unit: _str(_map(b['dispenseUomDto'])['displayName']).ifEmpty(unit),
            packUnit: _str(
              _map(b['purchaseUomDto'])['displayName'],
            ).ifEmpty(pack),
            unitsPerPack: configured
                ? _int(b['unitsPerPack']) ?? perPack
                : perPack,
          );
        }(),
  ];
}

/// A price as the web reads it with `||`: zero or missing falls through.
double? _pos(Object? v) {
  final n = _num(v);
  return n == null || n == 0 ? null : n;
}
