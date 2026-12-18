import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../data/garage_api.dart';
import '../data/garage_data.dart';
import 'settings_api.dart';
import '../invoices/garage_pdf.dart' show GarageFirm;

/// The garage's own details, as the dashboard's `data/business.ts`: the
/// profile customers see, working hours, vehicle types and the billing
/// entities it invoices from (up to two, one ledger each in checkout).
/// Garage Settings edits it in memory, like the web.
class BusinessStore extends Notifier<Map<String, dynamic>> {
  @override
  Map<String, dynamic> build() {
    // A real session's settings are on the server (saves go through
    // `settingsServer`, then they load again).
    if (ref.watch(garageApiProvider) != null) {
      return ref.watch(serverSettingsProvider).value?.business ?? _blank;
    }
    final raw = ref.watch(garageDataProvider).raw['business'] as Map? ?? {};
    // A deep copy, so edits never touch the shared sample data.
    return jsonDecode(jsonEncode(raw)) as Map<String, dynamic>;
  }

  Map<String, dynamic> get garage =>
      Map<String, dynamic>.from(state['GARAGE'] as Map? ?? const {});

  // Each save goes to the server in a real session (then settings load
  // again) and returns its error, if any; a sample session saves here.
  Future<String?> _server(Future<void> Function(SettingsServer s) run) async {
    final s = ref.read(settingsServer);
    if (s == null) return null;
    try {
      await run(s);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  bool get _real => ref.read(settingsServer) != null;

  Future<String?> saveGarage(Map<String, dynamic> garage) async {
    if (_real) return _server((s) => s.saveGarage(garage));
    state = {...state, 'GARAGE': garage};
    return null;
  }

  Future<String?> saveHours(List<Map<String, dynamic>> hours) async {
    if (_real) return _server((s) => s.saveHours(hours));
    state = {...state, 'HOURS': hours};
    return null;
  }

  Future<String?> setVehicleTypes(List<String> types) async {
    if (_real) return _server((s) => s.setVehicleTypes(types));
    state = {...state, 'VEHICLE_TYPES': types};
    return null;
  }

  /// Puts [type] back at the end (Undo after a remove).
  Future<String?> addVehicleType(String type) =>
      setVehicleTypes([...vehicleTypesOf(state), type]);

  List<Map> get _entities => [
    for (final x in state['ENTITIES'] as List? ?? const []) x as Map,
  ];

  /// Saves [e] into its slot (adds it when the slot is new), active.
  Future<String?> saveEntity(Map<String, dynamic> e) async {
    if (_real) {
      return _server((s) => s.saveEntity({...e, 'active': true}, _entities));
    }
    final list = [
      for (final x in state['ENTITIES'] as List? ?? const [])
        Map<String, dynamic>.from(x as Map),
    ];
    final i = list.indexWhere((x) => x['slot'] == e['slot']);
    final next = {...e, 'active': true};
    if (i >= 0) {
      list[i] = next;
    } else {
      list.add(next);
    }
    state = {...state, 'ENTITIES': list};
    return null;
  }

  /// Removed entities stay on file so past invoices keep their details.
  Future<String?> removeEntity(String slot) async {
    if (_real) {
      final e = _entities.firstWhere((x) => x['slot'] == slot);
      return _server((s) => s.saveEntity({...e, 'active': false}, _entities));
    }
    _removeHere(slot);
    return null;
  }

  void _removeHere(String slot) => state = {
    ...state,
    'ENTITIES': [
      for (final x in state['ENTITIES'] as List? ?? const [])
        (x as Map)['slot'] == slot
            ? {...Map<String, dynamic>.from(x), 'active': false}
            : Map<String, dynamic>.from(x),
    ],
  };
}

/// Until the server's settings load.
const _blank = <String, dynamic>{
  'GARAGE': {
    'name': '',
    'phone': '',
    'email': '',
    'address': {'line1': '', 'line2': '', 'city': '', 'state': '', 'pin': ''},
    'mapsUrl': '',
    'logo': '',
  },
  'HOURS': <Map>[],
  'VEHICLE_TYPES': <String>[],
  'ENTITIES': <Map>[],
};

final businessStore = NotifierProvider<BusinessStore, Map<String, dynamic>>(
  BusinessStore.new,
);

/// The garage as the drawer and headers show it, kept in step with edits.
final garageProfileProvider = Provider<GarageProfile>(
  (ref) => GarageProfile.fromJson(
    Map<String, dynamic>.from(ref.watch(businessStore)['GARAGE'] as Map),
  ),
);

/// Who invoices and receipts are from, kept in step with edits.
final garageFirmProvider = Provider<GarageFirm>(
  (ref) => GarageFirm.fromBusiness(ref.watch(businessStore)),
);

const maxEntities = 2;

/// GSTIN, PAN, IFSC and UPI checks (`business.ts`).
final gstinRe = RegExp(r'^\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]$');
final panRe = RegExp(r'^[A-Z]{5}\d{4}[A-Z]$');
final ifscRe = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');
final upiRe = RegExp(r'^[\w.-]{2,}@[a-zA-Z]{2,}$');
final emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

/// Cities offered on the Business Profile (`CITIES`).
const garageCities = [
  'Gurgaon',
  'Delhi',
  'Noida',
  'Faridabad',
  'Mumbai',
  'Thane',
  'Pune',
  'Bangalore',
  'Chennai',
  'Hyderabad',
  'Kolkata',
  'Ahmedabad',
  'Vadodara',
  'Jaipur',
  'Lucknow',
  'Kanpur',
  'Chandigarh',
  'Nagpur',
  'Indore',
  'Bhopal',
  'Patna',
  'Visakhapatnam',
  'Nashik',
  'Agra',
];

/// One billing entity (`BillingEntity`), read from its map.
extension type Entity(Map<String, dynamic> m) {
  String get slot => '${m['slot']}';
  String get legalName => '${m['legalName'] ?? ''}';
  String get displayName => '${m['displayName'] ?? ''}';
  String get name =>
      displayName.trim().isNotEmpty ? displayName.trim() : legalName.trim();
  String get usedFor => '${m['usedFor'] ?? ''}';
  bool get gst => m['gstRegistered'] == true;
  String get gstin => '${m['gstin'] ?? ''}';
  String get pan => '${m['pan'] ?? ''}';
  bool get sameAddress => m['sameAddress'] != false;
  Map get address => m['address'] as Map? ?? const {};
  Map get bank => m['bank'] as Map? ?? const {};
  String bankField(String k) => '${bank[k] ?? ''}';
  String get invoicePrefix => '${m['invoicePrefix'] ?? ''}';
  bool get active => m['active'] != false;
}

List<Entity> entitiesOf(Map<String, dynamic> biz) => [
  for (final e in biz['ENTITIES'] as List? ?? const [])
    Entity(Map<String, dynamic>.from(e as Map)),
];

List<Entity> activeEntities(Map<String, dynamic> biz) =>
    entitiesOf(biz).where((e) => e.active).toList();

/// A blank entity for [slot], billed from the garage's address.
Map<String, dynamic> blankEntity(String slot, Map<String, dynamic> biz) => {
  'slot': slot,
  'legalName': '',
  'displayName': '',
  'usedFor': '',
  'gstRegistered': false,
  'gstin': '',
  'pan': '',
  'sameAddress': true,
  'address': Map<String, dynamic>.from(
    (biz['GARAGE'] as Map?)?['address'] as Map? ?? const {},
  ),
  'bank': {'holder': '', 'account': '', 'ifsc': '', 'bankName': '', 'upi': ''},
  'invoicePrefix': '',
  'active': true,
};

/// State a GSTIN is registered in, from its first two digits.
String? gstState(Map<String, dynamic> biz, String gstin) => gstin.length < 2
    ? null
    : (biz['GST_STATE'] as Map?)?[gstin.substring(0, 2)] as String?;

typedef DayHours = ({String day, bool isOpen, String open, String close});

List<DayHours> hoursOf(Map<String, dynamic> biz) => [
  for (final h in biz['HOURS'] as List? ?? const [])
    (
      day: '${(h as Map)['day']}',
      isOpen: h['isOpen'] == true,
      open: '${h['open'] ?? ''}',
      close: '${h['close'] ?? ''}',
    ),
];

Map<String, dynamic> hourMap(DayHours h) => {
  'day': h.day,
  'isOpen': h.isOpen,
  'open': h.open,
  'close': h.close,
};

/// "9 AM" / "7:30 PM" from "19:30".
String time12(String t) {
  if (t.isEmpty) return '';
  final p = t.split(':');
  final h = int.tryParse(p[0]) ?? 0;
  final m = p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0;
  final hh = h % 12 == 0 ? 12 : h % 12;
  return '$hh${m > 0 ? ':${'$m'.padLeft(2, '0')}' : ''} ${h < 12 ? 'AM' : 'PM'}';
}

/// One line for the settings home: "6 days open · Sun closed".
String hoursSummary(List<DayHours> hours) {
  final open = hours.where((d) => d.isOpen).length;
  final closed = [
    for (final d in hours)
      if (!d.isOpen) d.day.substring(0, 3),
  ];
  if (open == 0) return 'Closed all week';
  return '$open ${open == 1 ? 'day' : 'days'} open'
      '${closed.isEmpty ? '' : ' · ${closed.join(', ')} closed'}';
}

List<String> vehicleTypesOf(Map<String, dynamic> biz) => [
  for (final t in biz['VEHICLE_TYPES'] as List? ?? const []) '$t',
];

String garageInitials(String name) {
  final s = name
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .take(2)
      .map((w) => w[0].toUpperCase())
      .join();
  return s.isEmpty ? 'G' : s;
}

/// "+91 98765 43210" from ten digits.
String formatPhone(String d) =>
    d.length == 10 ? '+91 ${d.substring(0, 5)} ${d.substring(5)}' : d;

/// Ten digits from a stored phone.
String phoneDigits(String p) {
  final d = p.replaceFirst(RegExp(r'^\+91'), '').replaceAll(RegExp(r'\D'), '');
  return d.length > 10 ? d.substring(d.length - 10) : d;
}

/// Capitalises each word as it is typed (the web's `titleCaseInput`).
String titleCase(String v) =>
    v.replaceAllMapped(RegExp(r'\b\w'), (m) => m[0]!.toUpperCase());
