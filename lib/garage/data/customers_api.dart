import 'package:intl/intl.dart';

import 'garage_models.dart';

/// Customers and vehicles as the API sends and takes them, in the shapes the
/// screens already use (the web's `customersApi.ts`). Screens link to a
/// customer by their number (1001) and a vehicle by its code's number
/// (V-2001 → 2001); the API takes either.

final _day = DateFormat('dd MMM yyyy');
final _time = DateFormat('hh:mm a');

/// "12 Jan 2024", as the records show dates; '' when there's none.
String recordDay(Object? iso) {
  final d = iso is String ? DateTime.tryParse(iso)?.toLocal() : null;
  return d == null ? '' : _day.format(d);
}

Map<String, String>? _visit(Object? iso) {
  final d = iso is String ? DateTime.tryParse(iso)?.toLocal() : null;
  return d == null ? null : {'date': _day.format(d), 'time': _time.format(d)};
}

/// "14 Mar 2027" (as the vehicle form writes dates) → "2027-03-14".
String? isoDay(String? day) {
  if (day == null || day.trim().isEmpty) return null;
  for (final f in [DateFormat('d MMM yyyy'), DateFormat('yyyy-MM-dd')]) {
    try {
      return DateFormat('yyyy-MM-dd').format(f.parseLoose(day.trim()));
    } on FormatException {
      continue;
    }
  }
  return null;
}

/// The vehicle's number from its code: "V-2001" → 2001.
int vehicleNo(String code) =>
    int.tryParse(code.replaceAll(RegExp(r'\D'), '')) ?? 0;

String? _blank(String? s) => s == null || s.trim().isEmpty ? null : s.trim();

Customer customerFromApi(Map<String, dynamic> c) {
  final s = (c['stats'] as Map?)?.cast<String, dynamic>() ?? const {};
  num n(String k) => (s[k] as num?) ?? 0;
  return Customer.fromJson({
    'id': (c['code'] as num).toInt(),
    'name': c['name'],
    'phone': c['phone'],
    'email': c['email'],
    'secondaryPhone': c['secondary_phone'],
    'gender': c['gender'],
    'highPaying': c['high_paying'] ?? false,
    'groups': c['groups'] ?? const [],
    'createdOn': recordDay(c['created_at']),
    'totalVisits': n('total_visits'),
    'lastVisit': _visit(s['last_visit']),
    'addresses': [
      for (final (i, a) in ((c['addresses'] as List?) ?? const []).indexed)
        {'id': i + 1, 'line': a['line'], 'primary': a['primary'] ?? false},
    ],
    'note': c['note'],
    'stats': {
      'completed': n('completed_jobs'),
      'upcoming': n('open_jobs'),
      'revenue': n('revenue'),
      'due': n('due'),
      'minRevenue': n('min_revenue'),
      'maxRevenue': n('max_revenue'),
      'advance': n('advance'),
    },
  });
}

/// What the API stores for a customer.
Map<String, dynamic> customerToApi(Customer c) => {
  'name': c.name,
  'phone': c.phone,
  'secondary_phone': _blank(c.secondaryPhone),
  'email': _blank(c.email),
  'gender': _blank(c.gender),
  'groups': c.groups,
  'addresses': [
    for (final a in c.addresses) {'line': a.line, 'primary': a.primary},
  ],
  'note': _blank(c.note),
};

Vehicle vehicleFromApi(Map<String, dynamic> v) {
  final co = (v['co_owner'] as Map?)?.cast<String, dynamic>();
  return Vehicle.fromJson(
    {
      'id': vehicleNo('${v['code']}'),
      'customId': v['code'],
      'customerId': (v['customer_code'] as num?)?.toInt() ?? 0,
      'plate': v['plate'],
      'make': v['make'],
      'model': v['model'],
      'type': switch (v['body_type']) {
        'SUV' => 'SUV',
        'Bike' => 'Bike',
        'Scooter' => 'Scooter',
        _ => 'Car',
      },
      'odometer': v['odometer'],
      'variant': v['variant'],
      'fuel': v['fuel'],
      'transmission': v['transmission'],
      'year': v['year'],
      'colour': v['colour'],
      'vin': v['vin'],
      'engineNo': v['engine_no'],
      'insurer': v['insurer'],
      'insuranceExpiry': recordDay(v['insurance_expiry']),
      'pucExpiry': recordDay(v['puc_expiry']),
      'totalVisits': v['total_visits'] ?? 0,
      'lastVisit': _visit(v['last_visit']),
      'coOwner': co == null
          ? null
          : {
              'name': co['name'],
              'phone': co['phone'] ?? '',
              'email': co['email'] ?? '',
              'relation': co['relation'] ?? '',
              'createdOn': recordDay(v['created_at']),
            },
    }..removeWhere((k, x) => x == null),
  );
}

/// What the API stores for a vehicle, from the vehicle form: [type] is the
/// body type picked (Hatchback, SUV, ...), [details] the form's other fields.
Map<String, dynamic> vehicleToApi({
  required String type,
  required String plate,
  required String make,
  required String model,
  Map<String, String> details = const {},
  Map<String, String>? coOwner,
}) {
  String? d(String k) => _blank(details[k]);
  final phone = coOwner?['phone'] ?? '';
  return {
    'plate': plate.replaceAll(RegExp(r'\s'), '').toUpperCase(),
    'make': make,
    'model': model,
    'body_type': type,
    'variant': d('variant'),
    'fuel': d('fuel'),
    'transmission': d('transmission'),
    'year': int.tryParse(details['year'] ?? ''),
    'colour': d('colour'),
    'vin': d('vin')?.toUpperCase(),
    'engine_no': d('engineNo')?.toUpperCase(),
    'odometer': int.tryParse(details['odometer'] ?? ''),
    'insurer': d('insurer'),
    'insurance_expiry': isoDay(details['insuranceExpiry']),
    'puc_expiry': isoDay(details['pucExpiry']),
    'co_owner': coOwner == null || (coOwner['name'] ?? '').trim().isEmpty
        ? null
        : {
            'name': coOwner['name']!.trim(),
            'phone': phone.length == 10
                ? '+91 ${phone.substring(0, 5)} ${phone.substring(5)}'
                : _blank(phone),
            'email': _blank(coOwner['email']),
            'relation': _blank(coOwner['relation']),
          },
  };
}
