import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_config.dart';
import '../../core/api/api_client.dart';
import '../../core/api/api_time.dart';
import 'clients_store.dart';
import '../../core/names.dart';

/// One page of `/customers`.
class ClientPage {
  const ClientPage({
    required this.clients,
    required this.page,
    required this.lastPage,
    required this.total,
  });

  final List<Client> clients;

  /// Zero-based, as the API counts.
  final int page;
  final int lastPage;
  final int total;

  bool get hasMore => page < lastPage;
}

/// Client list, detail, groups and stat tiles, as the web's
/// `customersApi.ts` and `/pr/customers` page call them.
class ClientsApi {
  const ClientsApi(this._api);

  final ApiClient _api;

  Future<ClientPage> list(
    String workspaceId, {
    required int page,
    required int size,
    String search = '',
    ClientTab tab = ClientTab.all,
    int? groupId,
    ClientFilters filters = const ClientFilters(),
  }) async {
    final (minVisits, maxVisits) = switch (filters.visits) {
      VisitBucket.lt10 => (null, 9),
      VisitBucket.b10to20 => (10, 20),
      VisitBucket.gt20 => (21, null),
      null => (null, null),
    };
    final res = await _api.get(
      Endpoints.customers(workspaceId),
      query: {
        'page': page,
        'size': size,
        if (search.trim().isNotEmpty) 'search': search.trim(),
        // A group tab is "All" plus the category, like the web.
        'tab': groupId != null
            ? 'All'
            : switch (tab) {
                ClientTab.all => 'All',
                ClientTab.highPaying => 'HighPaying',
                ClientTab.furrcrew => 'FurrCrew',
                ClientTab.priority => 'Priority',
              },
        'category': ?groupId,
        if (filters.types.isNotEmpty)
          'clientTypes': [
            for (final t in filters.types)
              t == ClientType.clinic ? 'Clinic' : 'FurrCrew',
          ].join(','),
        if (filters.species.isNotEmpty) 'species': filters.species.join(','),
        if (filters.breeds.isNotEmpty) 'breeds': filters.breeds.join(','),
        'minVisits': ?minVisits,
        'maxVisits': ?maxVisits,
        'followUpScheduled': ?filters.followUp,
        'minRevenue': ?filters.minRevenue?.round(),
        'maxRevenue': ?filters.maxRevenue?.round(),
      },
    );
    final m = res is Map ? res : const {};
    return ClientPage(
      clients: [
        for (final c in _maps(m['data'])) clientFromJson(c, detail: false),
      ],
      page: _int(m['currentPage']) ?? page,
      lastPage: _int(m['lastPage']) ?? page,
      total: _int(m['total']) ?? 0,
    );
  }

  // ── Pets (the web's `customersApi` pet calls) ──────────

  /// `fetchPetListing`: one page of every pet in the workspace.
  Future<PetPage> petListing(
    String ws, {
    required int page,
    required int size,
    String search = '',
  }) async {
    final res = _ok(
      await _api.get(
        Endpoints.petListing(ws),
        query: {
          'page': page,
          'size': size,
          if (search.trim().isNotEmpty) 'search': search.trim(),
        },
      ),
    );
    return PetPage(
      pets: [for (final p in _maps(res['data'])) ?petRowFromJson(p)],
      page: _int(res['currentPage']) ?? page,
      lastPage: _int(res['lastPage']) ?? page,
      total: _int(res['total']) ?? 0,
    );
  }

  /// `fetchPetStats`: the four tiles over the pet list.
  Future<PetStats> petStats(String ws) async {
    final data = _ok(await _api.get(Endpoints.petStats(ws)))['data'];
    final d = data is Map ? data : const {};
    return PetStats(
      totalPets: _int(d['totalPets']) ?? 0,
      topSpecies: _text(d['topSpecies']),
      followUps: _int(d['followUpsScheduled']) ?? 0,
      newClients: _int(d['newClients']) ?? 0,
    );
  }

  /// Breeds, coat colours, pet sexes and Yes/No (`/api/public/masters`).
  Future<List<MasterType>> petMasters() async {
    final res = _ok(
      await _api.post(
        Endpoints.masters,
        data: {
          'data': [
            for (final sp in petSpeciesApi) ...[
              '$sp Breed Type',
              '$sp Coat Color Type',
            ],
            'Pet Gender Type',
            'Boolean Type',
            'Gender Type',
          ],
        },
      ),
    );
    return [
      for (final m in _maps(res['data']))
        if (_int(m['id']) case final id?)
          MasterType(
            id: id,
            type: _text(m['type']),
            name: _text(m['label']).isNotEmpty
                ? _text(m['label'])
                : _text(m['name']),
          ),
    ];
  }

  /// `updateCustomer`: saves an existing client.
  Future<void> updateClient(String ws, int id, Map<String, dynamic> body) =>
      _api.put(Endpoints.customer(ws, id), data: body).then(_ok);

  /// `createCustomer`: a new client. Returns their id.
  Future<int> createClient(String ws, Map<String, dynamic> body) async {
    final data = _ok(
      await _api.post(Endpoints.customers(ws), data: body),
    )['data'];
    final id = data is Map ? _int(data['id']) : null;
    if (id == null) throw const ApiException('Could not create the client.');
    return id;
  }

  Future<void> createPet(String ws, int clientId, Map<String, dynamic> body) =>
      _api.post(Endpoints.pets(ws, clientId), data: body).then(_ok);

  Future<void> updatePet(
    String ws,
    int clientId,
    int petId,
    Map<String, dynamic> body,
  ) => _api.put(Endpoints.pet(ws, clientId, petId), data: body).then(_ok);

  Future<void> deletePet(String ws, int clientId, int petId) =>
      _api.delete(Endpoints.pet(ws, clientId, petId)).then(_ok);

  /// What marking a pet deceased would cancel, and whether it may.
  Future<DeceasedImpact> deceasedImpact(
    String ws,
    int clientId,
    int petId,
  ) async {
    final res = _ok(
      await _api.get(Endpoints.petLifeStatusImpact(ws, clientId, petId)),
    );
    final d = _map(res['data']);
    return DeceasedImpact(
      appointments: [
        for (final a in _maps(d['appointments']))
          '#${_text(a['bookingId'])}'
              '${parseApiTime(a['startDate']) == null ? '' : ' · ${_dayTime(parseApiTime(a['startDate'])!)}'}',
      ],
      labRequests: [
        for (final l in _maps(d['pendingLabRequests']))
          '#${_text(l['requestNumber'])} · '
              '${_text(l['status']).replaceAll('_', ' ')}',
      ],
      draftInvoices: [
        for (final i in _maps(d['draftInvoices']))
          '#${_text(i['invoiceNumber'])}',
      ],
      blockers: [for (final b in _list(d['blockers'])) '$b'],
      token: _text(d['impactToken']),
      canProceed: d['canProceed'] == true,
    );
  }

  /// Marks a pet deceased (with the impact token) or living again.
  Future<void> setLifeStatus(
    String ws,
    int clientId,
    int petId, {
    required bool deceased,
    DateTime? on,
    String notes = '',
    String? token,
  }) => _api
      .patch(
        Endpoints.petLifeStatus(ws, clientId, petId),
        data: {
          'deceased': deceased,
          'dateOfPassing': deceased && on != null ? _ymd(on) : null,
          'notes': deceased && notes.trim().isNotEmpty ? notes.trim() : null,
          'impactToken': deceased ? token : null,
        },
      )
      .then(_ok);

  /// A 200 can still carry `success: false`.
  static Map<String, dynamic> _ok(Object? res) {
    final m = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
    if (m['success'] == false) {
      throw ApiException(
        _text(m['message']).isNotEmpty
            ? _text(m['message'])
            : 'Something went wrong.',
      );
    }
    return m;
  }

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String _dayTime(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} ${d.year}, '
        '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  Future<Client> detail(String workspaceId, int id) async {
    final res = await _api.get(Endpoints.customer(workspaceId, id));
    final data = res is Map ? res['data'] : null;
    if (data is! Map) throw const ApiException('Client not found.');
    return clientFromJson(Map<String, dynamic>.from(data), detail: true);
  }

  /// Deletes clients (`deleteCustomer`): the web sends several ids
  /// comma-separated in one call.
  Future<void> deleteClients(String ws, Iterable<int> ids) =>
      _api.delete(Endpoints.customer(ws, ids.join(',')));

  /// The client's internal note (`updateCustomerMeta`).
  Future<void> setNote(String ws, int id, String note) => _api.put(
    '${Endpoints.customer(ws, id)}/meta',
    data: {'internalNotes': note},
  );

  /// Adds one client to groups (`addCustomerToGroup`).
  Future<void> addToGroups(String ws, int clientId, Iterable<int> groupIds) =>
      _api.post(
        '${Endpoints.customer(ws, clientId)}/add-to-group',
        data: {
          'entityIds': [...groupIds],
        },
      );

  /// Creates ([id] null) or updates a client group with its members
  /// (`createCategory` / `updateCategory`). Returns the group id.
  Future<int?> saveGroup(
    String ws, {
    int? id,
    required String name,
    required Iterable<int> members,
  }) async {
    final body = {
      'name': name,
      'type': 'Customer',
      'color': null,
      'entityIds': [...members],
    };
    final res = id == null
        ? await _api.post(Endpoints.categories(ws), data: body)
        : await _api.put('${Endpoints.categories(ws)}/$id', data: body);
    final data = res is Map ? (res['data'] ?? res) : null;
    return id ?? (data is Map ? _int(data['id']) : null);
  }

  Future<void> deleteGroup(String ws, int id) =>
      _api.delete('${Endpoints.categories(ws)}/$id');

  /// Adds ([Address.id] 0) or updates an address
  /// (`createCustomerAddress` / `updateCustomerAddress`).
  Future<void> saveAddress(String ws, int clientId, Address a) {
    final body = {
      'line1': a.line1,
      'line2': a.line2,
      'city': a.city,
      'state': a.state,
      'pincode': a.pincode,
      'country': a.country,
      'isPrimary': a.primary,
      'lat': null,
      'lng': null,
    };
    final base = Endpoints.customer(ws, clientId);
    return a.id == 0
        ? _api.post('$base/address', data: body)
        : _api.put('$base/address/${a.id}', data: body);
  }

  /// `deleteCustomerAddress` (note the plural path, as the web calls it).
  Future<void> deleteAddress(String ws, int clientId, int addressId) =>
      _api.delete('${Endpoints.customer(ws, clientId)}/addresses/$addressId');

  /// Client groups (`categories?type=Customer`), shown as extra tabs.
  Future<List<ClientGroup>> groups(String workspaceId) async {
    final res = await _api.get(
      Endpoints.categories(workspaceId),
      query: {'type': 'Customer'},
    );
    var data = res is Map ? res['data'] : res;
    if (data is Map) data = data['data'];
    return [
      for (final g in _maps(data))
        if (_int(g['id']) case final id?)
          ClientGroup(
            id: id,
            name: '${g['name'] ?? ''}',
            color: _color(g['color']),
            members: _groupMembers(g),
          ),
    ];
  }

  /// One stat tile (`/customers/stats/{type}?period=`).
  Future<({String value, double? growth})> stat(
    String workspaceId,
    ClientStat stat,
    StatPeriod period,
  ) async {
    final type = switch (stat) {
      ClientStat.total => 'TOTAL_CLIENTS',
      ClientStat.newClients => 'NEW_CLIENTS',
      ClientStat.active => 'ACTIVE_CLIENTS',
      ClientStat.avgAppointments => 'AVG_APPOINTMENTS',
    };
    final res = await _api.get(
      Endpoints.customerStats(workspaceId, type),
      query: stat == ClientStat.total
          ? null
          : {
              'period': switch (period) {
                StatPeriod.thisMonth => 'THIS_MONTH',
                StatPeriod.lastMonth => 'LAST_MONTH',
                StatPeriod.last2Months => 'LAST_2_MONTHS',
                StatPeriod.last3Months => 'LAST_3_MONTHS',
              },
            },
    );
    final d = res is Map && res['data'] is Map ? res['data'] as Map : const {};
    final growth = double.tryParse(
      '${d['growth'] ?? ''}'.replaceAll(RegExp(r'[^0-9.\-]'), ''),
    );
    return (
      value: '${d['value'] ?? '—'}',
      growth: growth == null
          ? null
          : (d['trend'] == 'DOWN' ? -growth.abs() : growth.abs()),
    );
  }
}

// ── Mapping ─────────────────────────────────────────────────────────────

/// A `/customers` row or `/customers/{id}` body as a [Client].
Client clientFromJson(Map<String, dynamic> j, {required bool detail}) {
  final booking = j['bookingInfo'] is Map ? j['bookingInfo'] as Map : const {};
  final meta = j['meta'] is Map ? j['meta'] as Map : const {};
  final alt = '${j['altPhone'] ?? ''}'.trim();
  final altPhones = meta['altPhones'] is List ? meta['altPhones'] as List : [];
  final groups = <int>{
    for (final c in _maps(j['categories'])) ?_int(c['id']),
    if (j['clientGroup'] is Map) ?_int((j['clientGroup'] as Map)['id']),
  };
  return Client(
    id: _int(j['id']) ?? 0,
    name: titleName(_text(j['name'])),
    phone: _text(j['phone']),
    countryCode: _text(j['countryCode']).isEmpty
        ? '+91'
        : _text(j['countryCode']),
    altPhone: alt.isNotEmpty
        ? alt
        : (altPhones.isEmpty ? '' : '${altPhones.first}'),
    email: _text(j['email']),
    gender: j['gender'] is Map ? _text((j['gender'] as Map)['name']) : '',
    isAppUser: j['isAppUser'] == true,
    isHighPaying: j['isHighPaying'] == true,
    groupIds: groups,
    createdAt: parseApiTime(j['createdAt']) ?? DateTime.now(),
    lastVisit: _visit(j['lastVisit']),
    nextVisit: _visit(j['nextVisit']),
    totalVisits: _int(j['totalVisits']) ?? 0,
    revenue: _num(booking['totalRevenue']),
    minRevenue: _num(booking['minRevenue']),
    maxRevenue: _num(booking['maxRevenue']),
    completed: _int(booking['completedBookings']) ?? 0,
    upcoming: _int(booking['upcomingBookings']) ?? 0,
    cancelled: _int(booking['cancelledBookings']) ?? 0,
    noShows: _int(booking['noShowBookings']) ?? 0,
    // The web shows and saves the internal note in `meta`.
    note: _text(
      (j['meta'] is Map ? (j['meta'] as Map)['internalNotes'] : null) ??
          j['notes'],
    ),
    pets: [for (final p in _maps(j['pets'])) petFromJson(p)],
    addresses: [for (final a in _maps(j['addresses'])) _address(a)],
    dueAmount: _maybeNum(j['dueAmount'] ?? booking['dueAmount']),
    advanceAmount: _maybeNum(j['advanceBalance'] ?? booking['advanceAmount']),
    detailLoaded: detail,
  );
}

/// The web's pet types, in its order.
const petSpeciesApi = ['Dog', 'Cat', 'Bird', 'Exotic', 'Cattle'];

/// One master-data choice (`/api/public/masters`).
class MasterType {
  const MasterType({required this.id, required this.type, required this.name});
  final int id;
  final String type;
  final String name;
}

/// What marking a pet deceased would cancel (`life-status/impact`).
class DeceasedImpact {
  const DeceasedImpact({
    required this.appointments,
    required this.labRequests,
    required this.draftInvoices,
    required this.blockers,
    required this.token,
    required this.canProceed,
  });

  final List<String> appointments;
  final List<String> labRequests;
  final List<String> draftInvoices;
  final List<String> blockers;
  final String token;
  final bool canProceed;
}

Pet petFromJson(Map<String, dynamic> p) {
  final id = _int(p['id']) ?? 0;
  final dob = parseApiTime(p['dob']);
  double? metric(String name) {
    for (final m in _maps(p['metrics'])) {
      if ('${m['name']}'.toLowerCase().contains(name)) {
        return double.tryParse('${m['value']}');
      }
    }
    return null;
  }

  final deceased = p['isDeceased'] == true || p['status'] == 'Deceased';
  return Pet(
    id: id,
    name: titleName(_text(p['name'])),
    species: _text(p['type']),
    breed: _named(p['breed']),
    sex: _named(p['gender']),
    dob: dob ?? DateTime.now(),
    dobKnown: dob != null,
    weightKg: metric('weight') ?? 0,
    color: _named(p['color']),
    avatar: avatarColors[id.abs() % avatarColors.length],
    neutered: _named(p['neutered']).toLowerCase().startsWith('y'),
    microchip: _text(p['microchipId']),
    bloodType: _named(p['bloodType']),
    behaviour: _named(p['behavior']),
    marks: _text(p['marks']),
    heightCm: metric('height'),
    temperature: metric('temp'),
    heartRate: metric('heart')?.round(),
    respiratoryRate: metric('resp')?.round(),
    deceased: deceased,
    deceasedOn: parseApiTime(p['dateOfPassing']),
    deceasedNotes: _text(p['deceasedNotes']),
    raw: p,
  );
}

Address _address(Map<String, dynamic> a) => Address(
  id: _int(a['id']) ?? 0,
  line1: _text(a['line1']),
  line2: _text(a['line2']),
  city: _text(a['city']),
  state: _text(a['state']),
  pincode: _text(a['pincode']),
  country: _text(a['country']).isEmpty ? 'India' : _text(a['country']),
  primary: a['isPrimary'] == true,
);

DateTime? _visit(Object? v) =>
    v is Map ? parseApiTime(v['dateTime']) : parseApiTime(v);

// ── All Pets (`PetListingItem`) ───────────────────────────

/// One row of the All Pets list.
class PetRow {
  const PetRow({
    required this.id,
    required this.name,
    required this.clientId,
    this.species = '',
    this.breed = '',
    this.clientName = '',
    this.email = '',
    this.phone = '',
    this.totalVisits = 0,
    this.lastVisit,
    this.deceased = false,
    this.linked = false,
  });

  final int id;
  final String name;
  final int clientId;
  final String species;
  final String breed;
  final String clientName;
  final String email;
  final String phone;
  final int totalVisits;
  final DateTime? lastVisit;
  final bool deceased;

  /// The client uses the FurrCrew app.
  final bool linked;
}

PetRow? petRowFromJson(Map<String, dynamic> p) {
  final id = _int(p['id']);
  final clientId = _int(p['clientId']);
  if (id == null || clientId == null) return null;
  return PetRow(
    id: id,
    name: titleName(_text(p['name'])),
    clientId: clientId,
    species: _text(p['type']),
    breed: _named(p['breed']),
    clientName: titleName(_text(p['clientName'])),
    email: _text(p['email']),
    phone: _text(p['phone']),
    totalVisits: _int(p['totalVisits']) ?? 0,
    lastVisit: parseApiTime(p['lastVisit']),
    deceased:
        p['isDeceased'] == true ||
        _text(p['status']).toLowerCase() == 'deceased',
    linked: p['isLinked'] == true,
  );
}

class PetPage {
  const PetPage({
    required this.pets,
    required this.page,
    required this.lastPage,
    required this.total,
  });

  final List<PetRow> pets;

  /// Zero-based, as the API counts.
  final int page;
  final int lastPage;
  final int total;
}

class PetStats {
  const PetStats({
    this.totalPets = 0,
    this.topSpecies = '',
    this.followUps = 0,
    this.newClients = 0,
  });

  final int totalPets;
  final String topSpecies;
  final int followUps;
  final int newClients;
}

List<Map<String, dynamic>> _maps(Object? v) => [
  for (final e in (v is List ? v : const []))
    if (e is Map) Map<String, dynamic>.from(e),
];

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

double? _maybeNum(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

double _num(Object? v) => _maybeNum(v) ?? 0;

String _text(Object? v) => v == null ? '' : '$v'.trim();

String _named(Object? v) => v is Map ? _text(v['name']) : _text(v);

/// A group's client ids (`entityIds`, or `meta.entityIds`); null when
/// the list doesn't say.
Set<int>? _groupMembers(Map<String, dynamic> g) {
  final meta = g['meta'] is Map ? g['meta'] as Map : const {};
  final ids = g['entityIds'] ?? meta['entityIds'];
  if (ids is! List) return null;
  return {for (final e in ids) ?_int(e)};
}

Color? _color(Object? v) {
  final hex = '${v ?? ''}'.replaceFirst('#', '');
  final n = int.tryParse(hex, radix: 16);
  return hex.length == 6 && n != null ? Color(0xFF000000 | n) : null;
}

final clientsApiProvider = Provider<ClientsApi?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : ClientsApi(api);
});

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Object?> _list(Object? v) => v is List ? v : const [];
