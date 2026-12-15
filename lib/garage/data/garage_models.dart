import 'package:intl/intl.dart';

import 'garage_data.dart';

// Records from the dashboard's sample data (`customers.ts`, `checkout.ts`,
// `jobCards.ts`, `staff.ts`, `vehicleModels.ts`), read from [GarageData].

String _s(Object? v) => v as String? ?? '';

/// "₹1,24,500" (`formatINR`).
String formatInr(num n) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: n % 1 == 0 ? 0 : 2,
).format(n);

/// "03 Dec 2026, 10:30 AM" on file (`{date, time}`).
class VisitTime {
  const VisitTime(this.date, this.time);

  static VisitTime? fromJson(Object? j) => j is Map<String, dynamic>
      ? VisitTime(_s(j['date']), _s(j['time']))
      : null;

  final String date;
  final String time;

  @override
  String toString() => time.isEmpty ? date : '$date, $time';
}

class CustomerAddress {
  const CustomerAddress({
    required this.id,
    required this.line,
    this.primary = false,
  });

  factory CustomerAddress.fromJson(Map<String, dynamic> j) => CustomerAddress(
    id: j['id'] as int? ?? 0,
    line: _s(j['line']),
    primary: j['primary'] as bool? ?? false,
  );

  final int id;
  final String line;
  final bool primary;
}

/// A customer's job counts and money (`stats` in `customers.ts`).
class CustomerStats {
  const CustomerStats({
    this.completed = 0,
    this.upcoming = 0,
    this.cancelled = 0,
    this.noShows = 0,
    this.revenue = 0,
    this.due = 0,
    this.minRevenue = 0,
    this.maxRevenue = 0,
    this.advance = 0,
  });

  factory CustomerStats.fromJson(Map<String, dynamic>? j) {
    num n(String k) => (j?[k] as num?) ?? 0;
    return CustomerStats(
      completed: n('completed').toInt(),
      upcoming: n('upcoming').toInt(),
      cancelled: n('cancelled').toInt(),
      noShows: n('noShows').toInt(),
      revenue: n('revenue'),
      due: n('due'),
      minRevenue: n('minRevenue'),
      maxRevenue: n('maxRevenue'),
      advance: n('advance'),
    );
  }

  final int completed;
  final int upcoming;
  final int cancelled;
  final int noShows;
  final num revenue;
  final num due;
  final num minRevenue;
  final num maxRevenue;
  final num advance;
}

/// Customer groups offered on the customer form (`GROUPS`).
const customerGroups = ['Regular', 'High Paying', 'Fleet', 'Corporate'];

const indianStates = [
  'Andhra Pradesh',
  'Arunachal Pradesh',
  'Assam',
  'Bihar',
  'Chhattisgarh',
  'Delhi',
  'Goa',
  'Gujarat',
  'Haryana',
  'Himachal Pradesh',
  'Jammu and Kashmir',
  'Jharkhand',
  'Karnataka',
  'Kerala',
  'Ladakh',
  'Madhya Pradesh',
  'Maharashtra',
  'Manipur',
  'Meghalaya',
  'Mizoram',
  'Nagaland',
  'Odisha',
  'Puducherry',
  'Punjab',
  'Rajasthan',
  'Sikkim',
  'Tamil Nadu',
  'Telangana',
  'Tripura',
  'Uttar Pradesh',
  'Uttarakhand',
  'West Bengal',
];

/// A customer (`Customer` in `customers.ts`).
class Customer {
  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.email = '',
    this.secondaryPhone = '',
    this.gender = '',
    this.highPaying = false,
    this.groups = const [],
    this.createdOn = '',
    this.totalVisits = 0,
    this.lastVisit,
    this.nextVisit,
    this.addresses = const [],
    this.note = '',
    this.stats = const CustomerStats(),
  });

  factory Customer.fromJson(Map<String, dynamic> j) => Customer(
    id: j['id'] as int,
    name: _s(j['name']),
    phone: _s(j['phone']),
    email: _s(j['email']),
    secondaryPhone: _s(j['secondaryPhone']),
    gender: _s(j['gender']),
    highPaying: j['highPaying'] as bool? ?? false,
    groups: [for (final g in (j['groups'] as List? ?? const [])) g as String],
    createdOn: _s(j['createdOn']),
    totalVisits: (j['totalVisits'] as num?)?.toInt() ?? 0,
    lastVisit: VisitTime.fromJson(j['lastVisit']),
    nextVisit: VisitTime.fromJson(j['nextVisit']),
    addresses: [
      for (final a in (j['addresses'] as List? ?? const []))
        CustomerAddress.fromJson(a as Map<String, dynamic>),
    ],
    note: _s(j['note']),
    stats: CustomerStats.fromJson(j['stats'] as Map<String, dynamic>?),
  );

  final int id;
  final String name;

  /// "+91 98765 43210".
  final String phone;
  final String email;
  final String secondaryPhone;
  final String gender;
  final bool highPaying;
  final List<String> groups;

  /// "12 Jan 2024".
  final String createdOn;
  final int totalVisits;
  final VisitTime? lastVisit;
  final VisitTime? nextVisit;
  final List<CustomerAddress> addresses;

  /// Internal note, only seen by the garage.
  final String note;
  final CustomerStats stats;

  Customer copyWith({
    String? name,
    String? phone,
    String? email,
    String? secondaryPhone,
    String? gender,
    List<String>? groups,
    List<CustomerAddress>? addresses,
    String? note,
  }) => Customer(
    id: id,
    name: name ?? this.name,
    phone: phone ?? this.phone,
    email: email ?? this.email,
    secondaryPhone: secondaryPhone ?? this.secondaryPhone,
    gender: gender ?? this.gender,
    highPaying: highPaying,
    groups: groups ?? this.groups,
    createdOn: createdOn,
    totalVisits: totalVisits,
    lastVisit: lastVisit,
    nextVisit: nextVisit,
    addresses: addresses ?? this.addresses,
    note: note ?? this.note,
    stats: stats,
  );
}

/// Vehicle body types for the add-vehicle picker (`BODY_TYPES`).
const bodyTypes = [
  'Hatchback',
  'Sedan',
  'SUV',
  'MUV',
  'Pickup',
  'Van',
  'Bike',
  'Scooter',
];

/// The type kept on file for a body type picked in the form
/// (`bodyToType`): Car, SUV, Bike or Scooter.
String vehicleTypeOf(String body) => switch (body) {
  'SUV' => 'SUV',
  'Bike' || 'Scooter' => body,
  'Car' => 'Car',
  _ => 'Car',
};

/// A customer's vehicle (`Vehicle` in `customers.ts`).
class Vehicle {
  const Vehicle({
    required this.id,
    required this.customerId,
    required this.plate,
    required this.make,
    required this.model,
    required this.type,
    this.odometer,
    this.raw = const {},
  });

  factory Vehicle.fromJson(Map<String, dynamic> j) => Vehicle(
    id: j['id'] as int,
    customerId: j['customerId'] as int,
    plate: _s(j['plate']),
    make: _s(j['make']),
    model: _s(j['model']),
    type: _s(j['type']),
    odometer: (j['odometer'] as num?)?.toInt(),
    raw: j,
  );

  final int id;
  final int customerId;
  final String plate;
  final String make;
  final String model;

  /// Car, SUV, Bike, Scooter (on file) or a body type (added here).
  final String type;

  /// Last odometer reading on file, in km.
  final int? odometer;
  final Map<String, dynamic> raw;

  String get name => '$make $model';

  String _r(String k) => raw[k]?.toString() ?? '';

  /// "V-2001".
  String get customId => _r('customId');
  String get variant => _r('variant');
  String get fuel => _r('fuel');
  String get transmission => _r('transmission');
  String get year => _r('year');
  String get colour => _r('colour');
  String get vin => _r('vin');
  String get engineNo => _r('engineNo');
  String get insurer => _r('insurer');
  String get insuranceExpiry => _r('insuranceExpiry');
  String get pucExpiry => _r('pucExpiry');
  int get totalVisits => (raw['totalVisits'] as num?)?.toInt() ?? 0;
  VisitTime? get lastVisit => VisitTime.fromJson(raw['lastVisit']);

  /// Last service, inspection or parts: a date and what was done.
  (String, List<String>)? record(String key) {
    final r = raw[key];
    if (r is! Map) return null;
    return (
      r['date']?.toString() ?? '',
      [for (final i in (r['items'] as List? ?? const [])) '$i'],
    );
  }

  bool get twoWheeler => type == 'Bike' || type == 'Scooter';
}

/// A billable item (`CatalogItem` in `checkout.ts`).
class CatalogItem {
  const CatalogItem({
    required this.id,
    required this.kind,
    required this.name,
    required this.rate,
    this.active = true,
    this.category = '',
    this.duration = '',
    this.gst = 0,
    this.code = '',
  });

  factory CatalogItem.fromJson(Map<String, dynamic> j) => CatalogItem(
    id: _s(j['id']),
    kind: _s(j['kind']),
    name: _s(j['name']),
    rate: (j['rate'] as num?) ?? 0,
    active: j['active'] as bool? ?? true,
    category: _s(j['category']),
    duration: _s(j['duration']),
    gst: (j['gst'] as num?) ?? 0,
    code: _s(j['code']),
  );

  final String id;

  /// GST rate in percent (18, 28, 0).
  final num gst;

  /// HSN / SAC code.
  final String code;

  /// "labour" or "part".
  final String kind;
  final String name;
  final num rate;
  final bool active;

  /// "Brakes", "AC Service" (labour items).
  final String category;

  /// "1.5 Hrs", "30 Min".
  final String duration;

  /// "Brake Service" for "Brake Service Labour", Title Case.
  String get short => name
      .replaceAll(RegExp(r' labour$', caseSensitive: false), '')
      .replaceAllMapped(
        RegExp(r'\b([a-z])([a-z]{2,})'),
        (m) => '${m[1]!.toUpperCase()}${m[2]}',
      );
}

/// A job card's status (`JobCard["status"]`), with the list's wording and
/// the edit form's.
enum JobCardStatus {
  received('received', 'Checked In', 'Received', JobStage.received),
  inProgress('in-progress', 'In the Bay', 'In Progress', JobStage.inProgress),
  estimateReady(
    'estimate-ready',
    'Estimate Ready',
    'Estimate Ready',
    JobStage.estimateReady,
  ),
  waiting('waiting', 'Waiting For Parts', 'Waiting', JobStage.waitingParts),
  ready('ready', 'Ready for Pickup', 'Ready', JobStage.ready),
  delivered('delivered', 'Delivered', 'Delivered', JobStage.delivered);

  const JobCardStatus(this.id, this.label, this.formLabel, this.stage);

  final String id;

  /// On the list's pills and tabs (same as the board's stages).
  final String label;

  /// In the edit form's Status select (`JOB_STATUSES`).
  final String formLabel;
  final JobStage stage;

  static JobCardStatus of(String id) =>
      values.firstWhere((s) => s.id == id, orElse: () => received);

  static JobCardStatus fromStage(JobStage s) =>
      values.firstWhere((v) => v.stage == s);
}

enum JobPriority { high, medium, low }

/// A job card on the Job Cards list (`JobCard` in `jobCards.ts`).
class JobCard {
  const JobCard({
    required this.id,
    required this.vehicle,
    required this.plate,
    required this.customer,
    required this.service,
    required this.manager,
    required this.estimatedCost,
    required this.createdAt,
    required this.priority,
    required this.status,
  });

  factory JobCard.fromJson(Map<String, dynamic> j) => JobCard(
    id: _s(j['id']),
    vehicle: _s(j['vehicle']),
    plate: _s(j['plate']),
    customer: _s(j['customer']),
    service: _s(j['service']),
    manager: _s(j['manager']),
    estimatedCost: _s(j['estimatedCost']),
    createdAt: _s(j['createdAt']),
    priority: JobPriority.values.byName(_s(j['priority'])),
    status: JobCardStatus.of(_s(j['status'])),
  );

  final String id;
  final String vehicle;
  final String plate;
  final String customer;
  final String service;

  /// Manager the car is assigned to, or "Unassigned".
  final String manager;

  /// "₹8,500" or "-".
  final String estimatedCost;

  /// "Today, 9:15 AM", "Yesterday".
  final String createdAt;
  final JobPriority priority;
  final JobCardStatus status;

  bool get unassigned => manager == 'Unassigned' || manager.isEmpty;

  JobCard copyWith({
    String? vehicle,
    String? plate,
    String? customer,
    String? service,
    String? manager,
    String? estimatedCost,
    JobPriority? priority,
    JobCardStatus? status,
  }) => JobCard(
    id: id,
    vehicle: vehicle ?? this.vehicle,
    plate: plate ?? this.plate,
    customer: customer ?? this.customer,
    service: service ?? this.service,
    manager: manager ?? this.manager,
    estimatedCost: estimatedCost ?? this.estimatedCost,
    createdAt: createdAt,
    priority: priority ?? this.priority,
    status: status ?? this.status,
  );
}

/// Typed views over [GarageData.raw] for the records above.
extension GarageRecords on GarageData {
  Map<String, dynamic> _mod(String name) =>
      raw[name] as Map<String, dynamic>? ?? const {};

  List<Map<String, dynamic>> _list(String mod, String key) => [
    for (final e in (_mod(mod)[key] as List? ?? const []))
      e as Map<String, dynamic>,
  ];

  List<Customer> get customers => [
    for (final j in _list('customers', 'CUSTOMERS')) Customer.fromJson(j),
  ];

  List<Vehicle> get vehicles => [
    for (final j in _list('customers', 'VEHICLES')) Vehicle.fromJson(j),
  ];

  List<JobCard> get jobCards => [
    for (final j in _list('jobCards', 'JOB_CARDS')) JobCard.fromJson(j),
  ];

  List<CatalogItem> get catalog => [
    for (final j in _list('checkout', 'CATALOG')) CatalogItem.fromJson(j),
  ];

  /// Workshop services offered on a job card: the active labour items.
  List<CatalogItem> get services => [
    for (final c in catalog)
      if (c.kind == 'labour' && c.active) c,
  ];

  /// How a vehicle came in (`CHANNELS`).
  List<String> get channels => [
    for (final c in (_mod('checkout')['CHANNELS'] as List? ?? const []))
      c as String,
  ];

  /// Active managers, who job cards are assigned to (`jobManagers`).
  List<String> get jobManagers => [
    for (final s in _list('staff', 'STAFF'))
      if (s['role'] == 'Manager' && s['status'] == 'Active') _s(s['name']),
  ];

  /// Makes for a body type (`MAKES`).
  List<String> makesFor(String bodyType) => [
    for (final m
        in ((_mod('vehicleModels')['MAKES'] as Map?)?[bodyType] as List? ??
            const []))
      m as String,
  ];

  /// Models of [make] for a body type (`MODELS`).
  List<String> modelsFor(String bodyType, String make) => [
    for (final m
        in (((_mod('vehicleModels')['MODELS'] as Map?)?[bodyType]
                    as Map?)?[make]
                as List? ??
            const []))
      m as String,
  ];
}
