import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_config.dart';
import '../../core/api/api_time.dart';
import '../staff/staff_api.dart' show agoLabel;
import 'garage_subscription_screen.dart';
import '../data/garage_api.dart';
import '../invoices/bills_api.dart' show serverBillingProvider;
import 'print_templates.dart';

// Settings from the server in a real session, shaped like the samples (the
// web's `business.ts` keys), so the screens and PDFs don't change.

/// +918385858885 → +91 83858 58885.
String _phone(Object? p) {
  final d = '${p ?? ''}'.replaceAll(RegExp(r'\D'), '');
  if (d.length < 10) return '${p ?? ''}';
  final t = d.substring(d.length - 10);
  return '+91 ${t.substring(0, 5)} ${t.substring(5)}';
}

Map<String, dynamic> _address(Object? a) {
  final m = a is Map ? a : const {};
  return {
    for (final k in ['line1', 'line2', 'city', 'state', 'pin'])
      k: '${m[k] ?? ''}',
  };
}

/// `GET /garage` as the business settings (`GARAGE`, `HOURS`,
/// `VEHICLE_TYPES`, `ENTITIES`).
Map<String, dynamic> businessFromApi(Map g) => {
  'GARAGE': {
    'name': '${g['name'] ?? ''}',
    'phone': _phone(g['phone']),
    'email': '${g['email'] ?? ''}',
    'address': _address(g['address']),
    'mapsUrl': '${g['maps_url'] ?? ''}',
    'logo': '${g['logo'] ?? ''}',
  },
  'HOURS': [
    for (final h in (g['hours'] as List? ?? const []).whereType<Map>())
      {
        'day': h['day'],
        'isOpen': h['is_open'] == true,
        'open': '${h['open'] ?? ''}',
        'close': '${h['close'] ?? ''}',
      },
  ],
  'VEHICLE_TYPES': [for (final t in g['vehicle_types'] as List? ?? []) '$t'],
  'ENTITIES': [
    for (final e
        in (g['billing_entities'] as List? ?? const []).whereType<Map>())
      {
        'slot': e['slot'],
        'legalName': e['legal_name'] ?? '',
        'displayName': e['display_name'] ?? '',
        'usedFor': e['used_for'] ?? '',
        'gstRegistered': e['gst_registered'] == true,
        'gstin': e['gstin'] ?? '',
        'pan': e['pan'] ?? '',
        'sameAddress': e['same_address'] != false,
        'address': _address(e['address']),
        'bank': {
          'holder': (e['bank'] as Map?)?['holder'] ?? '',
          'account': (e['bank'] as Map?)?['account'] ?? '',
          'ifsc': (e['bank'] as Map?)?['ifsc'] ?? '',
          'bankName': (e['bank'] as Map?)?['bank_name'] ?? '',
          'upi': (e['bank'] as Map?)?['upi'] ?? '',
        },
        'invoicePrefix': e['invoice_prefix'] ?? '',
        'active': e['active'] != false,
      },
  ],
};

Map<String, dynamic> _entityBody(Map e) {
  final same = e['sameAddress'] != false;
  final bank = (e['bank'] as Map?) ?? const {};
  final gst = e['gstRegistered'] == true;
  return {
    'slot': e['slot'],
    'legal_name': '${e['legalName'] ?? ''}',
    'display_name': '${e['displayName'] ?? ''}',
    'used_for': '${e['usedFor'] ?? ''}',
    'gst_registered': gst,
    'gstin': gst ? '${e['gstin'] ?? ''}' : '',
    'pan': '${e['pan'] ?? ''}',
    'invoice_prefix': '${e['invoicePrefix'] ?? ''}',
    'same_address': same,
    'address': same ? null : _address(e['address']),
    'bank': {
      'holder': '${bank['holder'] ?? ''}',
      'account': '${bank['account'] ?? ''}',
      'ifsc': '${bank['ifsc'] ?? ''}',
      'bank_name': '${bank['bankName'] ?? ''}',
      'upi': '${bank['upi'] ?? ''}',
    },
    'active': e['active'] != false,
  };
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// A saved template from the server over the type's default.
PrintTemplate templateFromApi(DocKind kind, Map? t) {
  final d = defaultPrintTemplates[kind]!;
  if (t == null) return d;
  final show = (t['show'] as Map?) ?? const {};
  final hex = '${t['accent'] ?? ''}'.replaceFirst('#', '');
  return PrintTemplate(
    layout: PrintLayout.values.firstWhere(
      (l) => l.name == t['layout'],
      orElse: () => PrintLayout.classic,
    ),
    accent: hex.length == 6
        ? Color(0xFF000000 | int.parse(hex, radix: 16))
        : d.accent,
    a5: t['paper'] == 'A5',
    show: {
      for (final k in ShowKey.values)
        if (show[k.name] == false) k,
    },
    fields: [
      for (final f in (t['fields'] as List? ?? const []).whereType<Map>())
        (label: '${f['label'] ?? ''}', value: '${f['value'] ?? ''}'),
    ],
    terms: '${t['terms'] ?? ''}',
    footer: '${t['footer'] ?? ''}',
  );
}

Map<String, dynamic> templateBody(PrintTemplate t) => {
  'layout': t.layout.name,
  'accent': _hex(t.accent),
  'paper': t.a5 ? 'A5' : 'A4',
  'show': {for (final k in ShowKey.values) k.name: !t.show.contains(k)},
  'fields': [
    for (final f in t.fields)
      if (f.label.trim().isNotEmpty) {'label': f.label, 'value': f.value},
  ],
  'terms': t.terms,
  'footer': t.footer,
};

/// What the server has for settings; null in a sample session.
class ServerSettings {
  const ServerSettings({
    required this.business,
    required this.templates,
    required this.plan,
  });

  final Map<String, dynamic> business;
  final Map<DocKind, PrintTemplate> templates;

  /// `GET /garage/subscription`, as the server sends it.
  final Map<String, dynamic> plan;
}

final serverSettingsProvider = FutureProvider<ServerSettings?>((ref) async {
  final api = ref.watch(garageApiProvider);
  if (api == null) return null;
  Map<String, dynamic> asMap(Object? j) =>
      Map<String, dynamic>.from(j as Map? ?? const {});
  final (g, t, s) = await (
    api.get(GarageEndpoints.garage, asMap),
    api.get('${GarageEndpoints.garage}/print-templates', asMap),
    api.get('${GarageEndpoints.garage}/subscription', asMap),
  ).wait;
  final saved = (t['templates'] as Map?) ?? const {};
  final templates = {
    for (final k in DocKind.values)
      k: templateFromApi(k, saved[k.name] as Map?),
  };
  // The PDFs read these directly.
  printTemplatesNow = templates;
  premiumPlan = s['premium_layouts'] == true;
  return ServerSettings(
    business: businessFromApi(g),
    templates: templates,
    plan: s,
  );
});

/// A catalog item from the server as the rate card keeps it.
Map<String, dynamic> serviceFromApi(Map c) => {
  'id': c['id'],
  'kind': c['kind'],
  'name': c['name'],
  'code': c['hsn_sac'] ?? c['code'],
  'mrp': c['mrp'],
  'rate': c['rate'],
  'gst': c['gst'],
  'ledger': c['ledger'],
  'category': ?c['category'],
  'duration': ?c['duration'],
  'description': ?c['description'],
  'vehicleTypes': ?c['vehicle_types'],
  'active': c['active'] != false,
};

/// Saves to the server, then loads settings (and billing, which reads the
/// entities and the catalog) again.
class SettingsServer {
  const SettingsServer(this._api, this._ref);

  final GarageApi _api;
  final Ref _ref;

  Future<void> _reload({bool billing = false}) async {
    _ref.invalidate(serverSettingsProvider);
    if (billing) _ref.invalidate(serverBillingProvider);
    await _ref.read(serverSettingsProvider.future);
  }

  Future<void> _patch(Map<String, dynamic> body) async {
    await _api.patch(GarageEndpoints.garage, body, (j) => j);
    await _reload();
  }

  /// The Business Profile, as the screen keeps it (`GARAGE`).
  Future<void> saveGarage(Map g) => _patch({
    'name': g['name'],
    'phone': '${g['phone'] ?? ''}'
        .replaceAll(RegExp(r'\D'), '')
        .replaceFirst(RegExp(r'^91(?=\d{10}$)'), ''),
    'email': '${g['email'] ?? ''}'.isEmpty ? null : g['email'],
    'address': _address(g['address']),
    'maps_url': '${g['mapsUrl'] ?? ''}'.isEmpty ? null : g['mapsUrl'],
    'logo': '${g['logo'] ?? ''}',
  });

  Future<void> saveHours(List<Map> hours) => _patch({
    'hours': [
      for (final h in hours)
        {
          'day': h['day'],
          'is_open': h['isOpen'] == true,
          'open': h['isOpen'] == true ? h['open'] : '',
          'close': h['isOpen'] == true ? h['close'] : '',
        },
    ],
  });

  Future<void> setVehicleTypes(List<String> types) =>
      _patch({'vehicle_types': types});

  /// Saves [e] in its slot, with the other entity as it is.
  Future<void> saveEntity(Map e, List<Map> all) async {
    final next = [
      for (final x in all)
        if (x['slot'] != e['slot']) x,
      e,
    ]..sort((a, b) => a['slot'] == 'gst' ? -1 : (b['slot'] == 'gst' ? 1 : 0));
    await _api.put(GarageEndpoints.billingEntities, {
      'entities': [for (final x in next) _entityBody(x)],
    }, (j) => j);
    await _reload(billing: true);
  }

  Future<void> saveTemplates(Map<DocKind, PrintTemplate> next) async {
    await _api.put('${GarageEndpoints.garage}/print-templates', {
      'templates': {
        for (final e in next.entries) e.key.name: templateBody(e.value),
      },
    }, (j) => j);
    await _reload();
  }

  /// Adds a service ([isNew]) or saves one, by its server id.
  Future<void> saveService(Map item, {required bool isNew}) async {
    final body = {
      'name': item['name'],
      'hsn_sac': item['code'],
      'mrp': item['mrp'],
      'rate': item['rate'],
      'gst': item['gst'],
      'ledger': item['ledger'],
      'category': item['category'],
      'duration': item['duration'],
      'vehicle_types': item['vehicleTypes'],
      'description': item['description'],
      'active': item['active'] != false,
    };
    if (isNew) {
      await _api.post(GarageEndpoints.catalog, {
        'kind': 'labour',
        'unit': 'job',
        ...body,
      }, (j) => j);
    } else {
      await _api.patch(
        '${GarageEndpoints.catalog}/${item['id']}',
        body,
        (j) => j,
      );
    }
    _ref.invalidate(serverBillingProvider);
    await _ref.read(serverBillingProvider.future);
  }

  Future<void> setServiceActive(String id, bool active) async {
    await _api.patch('${GarageEndpoints.catalog}/$id', {
      'active': active,
    }, (j) => j);
    _ref.invalidate(serverBillingProvider);
    await _ref.read(serverBillingProvider.future);
  }
}

/// Null in a sample session.
final settingsServer = Provider<SettingsServer?>((ref) {
  final api = ref.watch(garageApiProvider);
  return api == null ? null : SettingsServer(api, ref);
});

/// The plan from the server, as the Subscription screen shows it; the
/// sample's in a sample session.
final subscriptionProvider = Provider<GarageSubscription>((ref) {
  final p = ref.watch(serverSettingsProvider).value?.plan;
  if (p == null) return garageSubscription;
  List<PlanFeature> features(Object? f) => [
    for (final x in (f as List? ?? const []).whereType<Map>())
      (label: '${x['label']}', value: '${x['value']}'),
  ];
  return GarageSubscription(
    plan: '${p['plan']}',
    cost: (p['cost'] as num).round(),
    cycle: '${p['cycle']}',
    active: p['status'] == 'ACTIVE',
    start: DateTime.parse('${p['start']}'),
    expiry: DateTime.parse('${p['expiry']}'),
    features: features(p['features']),
    addons: [
      for (final a in (p['addons'] as List? ?? const []).whereType<Map>())
        PlanAddon(
          id: '${a['id']}',
          name: '${a['name']}',
          description: '${a['description']}',
          cost: (a['cost'] as num).round(),
          cycle: '${a['cycle']}',
          type: '${a['type']}',
          icon: addonIcon('${a['type']}'),
          features: features(a['features']),
        ),
    ],
  );
});

/// Where you're signed in, your sign-ins and the new-device alert setting;
/// null in a sample session.
typedef SecurityData = ({
  List<({String id, String device, String place, String when, bool current})>
  sessions,
  List<({String when, String device, String place, bool ok})> signIns,
  bool alerts,
});

final securityProvider = FutureProvider.autoDispose<SecurityData?>((ref) async {
  final api = ref.watch(garageApiProvider);
  if (api == null) return null;
  List<Map> rows(Object? j) =>
      (j as List? ?? const []).whereType<Map>().toList();
  final (sessions, signIns, sec) = await (
    api.get('/api/auth/sessions', rows),
    api.get('/api/auth/sign-ins', rows),
    api.get('/api/auth/security', (j) => j as Map? ?? const {}),
  ).wait;
  String place(Map x) => x['ip'] == null ? '' : 'IP ${x['ip']}';
  return (
    sessions: [
      for (final x in sessions)
        (
          id: '${x['id']}',
          device: '${x['device']}',
          place: place(x),
          when: x['current'] == true
              ? 'Active now'
              : agoLabel(parseApiTime(x['last_seen_at'])?.toLocal()),
          current: x['current'] == true,
        ),
    ],
    signIns: [
      for (final x in signIns)
        (
          when: DateFormat(
            'd MMM, h:mm a',
          ).format(parseApiTime(x['at'])?.toLocal() ?? DateTime.now()),
          device: '${x['device']}',
          place: place(x),
          ok: x['ok'] == true,
        ),
    ],
    alerts: sec['new_device_alerts'] != false,
  );
});

/// Signs devices out and sets new-device alerts.
extension SecurityOnServer on SettingsServer {
  Future<void> endSession(String id) async {
    await _api.delete('/api/auth/sessions/$id');
    _ref.invalidate(securityProvider);
  }

  Future<void> endOthers() async {
    await _api.post('/api/auth/sessions/end-others', null, (j) => j);
    _ref.invalidate(securityProvider);
  }

  Future<void> setAlerts(bool on) async {
    await _api.patch('/api/auth/security', {'new_device_alerts': on}, (j) => j);
    _ref.invalidate(securityProvider);
  }
}

/// Runs a server save; its error message, or null.
Future<String?> serverError(Future<void> Function() run) async {
  try {
    await run();
    return null;
  } on ApiException catch (e) {
    return e.message;
  }
}
