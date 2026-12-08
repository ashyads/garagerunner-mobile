import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/auth_store.dart';
import 'clients_api.dart';

/// Clients (`/pr/customers`): list, filters, groups, stats and the client
/// profile with pets. Mirrors `useCustomersStore` plus the client page's
/// local state. Signed in, the list, detail, groups and stats come from
/// the API (`clients_api.dart`); widget tests use the sample clients.

// ── Enums ────────────────────────────────────────────────────────────────

/// Top tabs (`CustomerStateActiveFilter`). A client group tab is stored
/// separately as [ClientsState.groupId].
enum ClientTab { all, highPaying, furrcrew, priority }

/// Stat tile periods (`DashboardPeriod`).
enum StatPeriod {
  thisMonth('This month', 1),
  lastMonth('Last month', 1),
  last2Months('Last 2 months', 2),
  last3Months('Last 3 months', 3);

  const StatPeriod(this.label, this.months);
  final String label;
  final int months;
}

enum ClientStat { total, newClients, active, avgAppointments }

/// Filter drawer buckets (`ClientFiltersDrawer.tsx`).
enum VisitBucket {
  lt10('<10'),
  b10to20('10-20'),
  gt20('>20');

  const VisitBucket(this.label);
  final String label;

  bool matches(int v) => switch (this) {
    lt10 => v < 10,
    b10to20 => v >= 10 && v <= 20,
    gt20 => v > 20,
  };
}

enum ClientType { clinic, furrcrew }

// ── Models ───────────────────────────────────────────────────────────────

class ClientGroup {
  const ClientGroup({
    required this.id,
    required this.name,
    this.color,
    this.members,
  });
  final int id;
  final String name;
  final Color? color;

  /// Client ids from the server (`entityIds`); null for local groups,
  /// whose members are read off the clients.
  final Set<int>? members;
}

class Address {
  const Address({
    required this.id,
    required this.line1,
    this.line2 = '',
    required this.city,
    required this.state,
    required this.pincode,
    this.country = 'India',
    this.primary = false,
  });

  final int id;
  final String line1;
  final String line2;
  final String city;
  final String state;
  final String pincode;
  final String country;
  final bool primary;

  String get full => [
    line1,
    line2,
    city,
    state,
    pincode,
    country,
  ].where((s) => s.trim().isNotEmpty).join(', ');

  Address copyWith({bool? primary}) => Address(
    id: id,
    line1: line1,
    line2: line2,
    city: city,
    state: state,
    pincode: pincode,
    country: country,
    primary: primary ?? this.primary,
  );
}

/// A dated medical entry (vaccination, deworming, lab test, prescription).
class MedicalEntry {
  const MedicalEntry({
    required this.title,
    required this.date,
    this.detail = '',
    this.due,
    this.by = '',
  });

  final String title;
  final DateTime date;
  final String detail;

  /// Next due date (vaccines, deworming).
  final DateTime? due;
  final String by;
}

/// SOAP note from a visit.
class SoapNote {
  const SoapNote({
    required this.date,
    required this.vet,
    required this.subjective,
    required this.objective,
    required this.assessment,
    required this.plan,
  });

  final DateTime date;
  final String vet;
  final String subjective;
  final String objective;
  final String assessment;
  final String plan;
}

class PetDocument {
  const PetDocument({
    required this.name,
    required this.date,
    required this.kind,
    required this.sizeKb,
  });

  final String name;
  final DateTime date;
  final String kind;
  final int sizeKb;
}

class Pet {
  const Pet({
    required this.id,
    required this.name,
    required this.species,
    required this.breed,
    required this.sex,
    required this.dob,
    required this.weightKg,
    required this.color,
    required this.avatar,
    this.neutered = false,
    this.microchip = '',
    this.bloodType = '',
    this.activityLevel = '',
    this.behaviour = '',
    this.marks = '',
    this.heightCm,
    this.temperature,
    this.heartRate,
    this.respiratoryRate,
    this.mentation = '',
    this.mucousMembrane = '',
    this.deceased = false,
    this.deceasedOn,
    this.deceasedNotes = '',
    this.vaccinations = const [],
    this.dewormings = const [],
    this.labTests = const [],
    this.prescriptions = const [],
    this.soap = const [],
    this.documents = const [],
    this.dobKnown = true,
    this.raw = const {},
  });

  /// The pet as the API sent it: edits send back the fields this app
  /// doesn't show (behaviour, blood type, vitals, parents) unchanged.
  final Map<String, dynamic> raw;

  final int id;
  final String name;
  final String species;
  final String breed;
  final String sex;
  final DateTime dob;
  final double weightKg;
  final String color;

  /// Avatar tint (`meta.avatarColor`).
  final Color avatar;
  final bool neutered;
  final String microchip;
  final String bloodType;
  final String activityLevel;
  final String behaviour;
  final String marks;
  final double? heightCm;
  final double? temperature;
  final int? heartRate;
  final int? respiratoryRate;
  final String mentation;
  final String mucousMembrane;
  final bool deceased;
  final DateTime? deceasedOn;
  final String deceasedNotes;
  final List<MedicalEntry> vaccinations;
  final List<MedicalEntry> dewormings;
  final List<MedicalEntry> labTests;
  final List<MedicalEntry> prescriptions;
  final List<SoapNote> soap;
  final List<PetDocument> documents;

  /// False when the server has no date of birth (age shows blank).
  final bool dobKnown;

  String get age {
    if (!dobKnown) return '';
    final now = DateTime.now();
    var months = (now.year - dob.year) * 12 + now.month - dob.month;
    if (now.day < dob.day) months--;
    if (months < 12) return '$months mo';
    final y = months ~/ 12, m = months % 12;
    return m == 0 ? '$y yr' : '$y yr $m mo';
  }

  Pet copyWith({bool? deceased, DateTime? deceasedOn, String? deceasedNotes}) =>
      Pet(
        id: id,
        name: name,
        species: species,
        breed: breed,
        sex: sex,
        dob: dob,
        weightKg: weightKg,
        color: color,
        avatar: avatar,
        neutered: neutered,
        microchip: microchip,
        bloodType: bloodType,
        activityLevel: activityLevel,
        behaviour: behaviour,
        marks: marks,
        heightCm: heightCm,
        temperature: temperature,
        heartRate: heartRate,
        respiratoryRate: respiratoryRate,
        mentation: mentation,
        mucousMembrane: mucousMembrane,
        deceased: deceased ?? this.deceased,
        deceasedOn: deceased == false ? null : (deceasedOn ?? this.deceasedOn),
        deceasedNotes: deceased == false
            ? ''
            : (deceasedNotes ?? this.deceasedNotes),
        vaccinations: vaccinations,
        dewormings: dewormings,
        labTests: labTests,
        prescriptions: prescriptions,
        soap: soap,
        documents: documents,
        dobKnown: dobKnown,
        raw: raw,
      );

  /// This pet with the Edit Pet form's fields changed; records stay.
  Pet edited({
    required String name,
    required String species,
    required String breed,
    required String sex,
    required DateTime dob,
    required double weightKg,
    required String color,
    required bool neutered,
    required String microchip,
  }) => Pet(
    id: id,
    name: name,
    species: species,
    breed: breed,
    sex: sex,
    dob: dob,
    weightKg: weightKg,
    color: color,
    avatar: avatar,
    neutered: neutered,
    microchip: microchip,
    bloodType: bloodType,
    activityLevel: activityLevel,
    behaviour: behaviour,
    marks: marks,
    heightCm: heightCm,
    temperature: temperature,
    heartRate: heartRate,
    respiratoryRate: respiratoryRate,
    mentation: mentation,
    mucousMembrane: mucousMembrane,
    deceased: deceased,
    deceasedOn: deceasedOn,
    deceasedNotes: deceasedNotes,
    vaccinations: vaccinations,
    dewormings: dewormings,
    labTests: labTests,
    prescriptions: prescriptions,
    soap: soap,
    documents: documents,
    dobKnown: true,
    raw: raw,
  );
}

/// One line of the client's activity (services, products, lab tests).
class ActivityRow {
  const ActivityRow({
    required this.invoiceNo,
    required this.date,
    required this.petName,
    required this.items,
    required this.by,
    required this.total,
    required this.status,
  });

  final String invoiceNo;
  final DateTime date;
  final String petName;
  final List<String> items;
  final String by;
  final double total;

  /// Paid, Due, Partially Paid, Refunded.
  final String status;
}

class ConsentForm {
  const ConsentForm({
    required this.title,
    required this.petName,
    required this.date,
    required this.signed,
  });

  final String title;
  final String petName;
  final DateTime date;
  final bool signed;
}

class AdvancePayment {
  const AdvancePayment({
    required this.id,
    required this.date,
    required this.amount,
    required this.source,
    this.reference = '',
    this.note = '',
    this.allocated = 0,
  });

  final int id;
  final DateTime date;
  final double amount;
  final String source;
  final String reference;
  final String note;

  /// Already used against invoices.
  final double allocated;
}

class Reminder {
  const Reminder({
    required this.petName,
    required this.title,
    required this.due,
  });

  final String petName;
  final String title;
  final DateTime due;
}

class DueInvoice {
  const DueInvoice({
    required this.number,
    required this.date,
    required this.balance,
  });

  final String number;
  final DateTime date;
  final double balance;
}

class Client {
  const Client({
    required this.id,
    required this.name,
    required this.phone,
    this.countryCode = '+91',
    this.altPhone = '',
    this.email = '',
    this.gender = '',
    this.isAppUser = false,
    this.isHighPaying = false,
    this.isPriority = false,
    this.groupIds = const {},
    required this.createdAt,
    this.lastVisit,
    this.nextVisit,
    this.totalVisits = 0,
    this.revenue = 0,
    this.minRevenue = 0,
    this.maxRevenue = 0,
    this.completed = 0,
    this.upcoming = 0,
    this.cancelled = 0,
    this.noShows = 0,
    this.followUp = false,
    this.note = '',
    this.pets = const [],
    this.addresses = const [],
    this.services = const [],
    this.products = const [],
    this.labActivity = const [],
    this.consents = const [],
    this.advances = const [],
    this.reminders = const [],
    this.dueInvoices = const [],
    this.dueAmount,
    this.advanceAmount,
    this.detailLoaded = true,
  });

  final int id;
  final String name;
  final String phone;
  final String countryCode;
  final String altPhone;
  final String email;
  final String gender;
  final bool isAppUser;
  final bool isHighPaying;
  final bool isPriority;
  final Set<int> groupIds;
  final DateTime createdAt;
  final DateTime? lastVisit;
  final DateTime? nextVisit;
  final int totalVisits;
  final double revenue;
  final double minRevenue;
  final double maxRevenue;
  final int completed;
  final int upcoming;
  final int cancelled;
  final int noShows;
  final bool followUp;
  final String note;
  final List<Pet> pets;
  final List<Address> addresses;
  final List<ActivityRow> services;
  final List<ActivityRow> products;
  final List<ActivityRow> labActivity;
  final List<ConsentForm> consents;
  final List<AdvancePayment> advances;
  final List<Reminder> reminders;
  final List<DueInvoice> dueInvoices;

  /// Balances as the server reports them (`dueAmount`, `advanceBalance`);
  /// when null they are worked out from the invoice and advance lists.
  final double? dueAmount;
  final double? advanceAmount;

  /// False for a list row until `/customers/{id}` has filled it in.
  final bool detailLoaded;

  double get due => dueAmount ?? dueInvoices.fold(0, (s, d) => s + d.balance);
  double get advanceBalance =>
      advanceAmount ?? advances.fold(0, (s, a) => s + a.amount - a.allocated);
  String get phoneDisplay => '$countryCode $phone';

  /// Living pets first, then by name (the web's `sortedPets`).
  List<Pet> get sortedPets => [...pets]
    ..sort((a, b) {
      if (a.deceased != b.deceased) return a.deceased ? 1 : -1;
      return a.name.compareTo(b.name);
    });

  List<Address> get sortedAddresses =>
      [...addresses]..sort((a, b) => (b.primary ? 1 : 0) - (a.primary ? 1 : 0));

  Client copyWith({
    String? name,
    String? phone,
    String? countryCode,
    String? altPhone,
    String? email,
    String? gender,
    bool? isPriority,
    Set<int>? groupIds,
    String? note,
    List<Pet>? pets,
    List<Address>? addresses,
    List<AdvancePayment>? advances,
    List<DueInvoice>? dueInvoices,
  }) => Client(
    id: id,
    name: name ?? this.name,
    phone: phone ?? this.phone,
    countryCode: countryCode ?? this.countryCode,
    altPhone: altPhone ?? this.altPhone,
    email: email ?? this.email,
    gender: gender ?? this.gender,
    isAppUser: isAppUser,
    isHighPaying: isHighPaying,
    isPriority: isPriority ?? this.isPriority,
    groupIds: groupIds ?? this.groupIds,
    createdAt: createdAt,
    lastVisit: lastVisit,
    nextVisit: nextVisit,
    totalVisits: totalVisits,
    revenue: revenue,
    minRevenue: minRevenue,
    maxRevenue: maxRevenue,
    completed: completed,
    upcoming: upcoming,
    cancelled: cancelled,
    noShows: noShows,
    followUp: followUp,
    note: note ?? this.note,
    pets: pets ?? this.pets,
    addresses: addresses ?? this.addresses,
    services: services,
    products: products,
    labActivity: labActivity,
    consents: consents,
    advances: advances ?? this.advances,
    reminders: reminders,
    dueInvoices: dueInvoices ?? this.dueInvoices,
    dueAmount: dueAmount,
    advanceAmount: advanceAmount,
    detailLoaded: detailLoaded,
  );
}

/// Applied filters from the filter sheet.
class ClientFilters {
  const ClientFilters({
    this.types = const {},
    this.species = const {},
    this.breeds = const {},
    this.visits,
    this.followUp,
    this.minRevenue,
    this.maxRevenue,
  });

  final Set<ClientType> types;
  final Set<String> species;
  final Set<String> breeds;
  final VisitBucket? visits;
  final bool? followUp;
  final double? minRevenue;
  final double? maxRevenue;

  int get count =>
      types.length +
      species.length +
      breeds.length +
      (visits != null ? 1 : 0) +
      (followUp != null ? 1 : 0) +
      (minRevenue != null || maxRevenue != null ? 1 : 0);

  bool matches(Client c) {
    if (types.isNotEmpty) {
      final t = c.isAppUser ? ClientType.furrcrew : ClientType.clinic;
      if (!types.contains(t)) return false;
    }
    if (species.isNotEmpty && !c.pets.any((p) => species.contains(p.species))) {
      return false;
    }
    if (breeds.isNotEmpty && !c.pets.any((p) => breeds.contains(p.breed))) {
      return false;
    }
    if (visits != null && !visits!.matches(c.totalVisits)) return false;
    if (followUp != null && c.followUp != followUp) return false;
    if (minRevenue != null && c.revenue < minRevenue!) return false;
    if (maxRevenue != null && c.revenue > maxRevenue!) return false;
    return true;
  }
}

// ── State ────────────────────────────────────────────────────────────────

class ClientsState {
  const ClientsState({
    required this.clients,
    required this.groups,
    this.tab = ClientTab.all,
    this.groupId,
    this.query = '',
    this.filters = const ClientFilters(),
    this.draftFilters = const ClientFilters(),
    this.selected = const {},
    this.perPage = 20,
    this.shown = 20,
    this.periods = const {
      ClientStat.newClients: StatPeriod.thisMonth,
      ClientStat.active: StatPeriod.thisMonth,
      ClientStat.avgAppointments: StatPeriod.thisMonth,
    },
    this.remote = false,
    this.total = 0,
    this.hasMore = false,
    this.loading = false,
    this.error,
    this.stats = const {},
  });

  final List<Client> clients;
  final List<ClientGroup> groups;
  final ClientTab tab;

  /// Active client group tab; overrides [tab] when set.
  final int? groupId;
  final String query;
  final ClientFilters filters;

  /// Edits in the open filter sheet, applied with Apply.
  final ClientFilters draftFilters;

  /// Multi-select (the web table's row selection).
  final Set<int> selected;
  final int perPage;
  final int shown;
  final Map<ClientStat, StatPeriod> periods;

  /// The list comes from the API: search, tabs, filters and paging run on
  /// the server, so [clients] is already the result.
  final bool remote;

  /// Matching clients on the server ([remote] only).
  final int total;
  final bool hasMore;
  final bool loading;
  final String? error;

  /// Stat tiles from the server ([remote] only).
  final Map<ClientStat, ({String value, double? growth})> stats;

  bool get selecting => selected.isNotEmpty;

  /// How many clients match, for the result bar and pager.
  int get resultCount => remote ? total : filtered.length;

  Client? byId(int id) {
    for (final c in clients) {
      if (c.id == id) return c;
    }
    return null;
  }

  ClientGroup? groupById(int id) {
    for (final g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  List<Client> get filtered {
    if (remote) return clients;
    final q = query.trim().toLowerCase();
    return clients.where((c) {
      if (groupId != null) {
        if (!c.groupIds.contains(groupId)) return false;
      } else {
        switch (tab) {
          case ClientTab.all:
            break;
          case ClientTab.highPaying:
            if (!c.isHighPaying) return false;
          case ClientTab.furrcrew:
            if (!c.isAppUser) return false;
          case ClientTab.priority:
            if (!c.isPriority) return false;
        }
      }
      if (!filters.matches(c)) return false;
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.phone.contains(q) ||
          c.email.toLowerCase().contains(q) ||
          c.pets.any((p) => p.name.toLowerCase().contains(q));
    }).toList();
  }

  List<Client> get visible => remote ? clients : filtered.take(shown).toList();

  /// All species and breeds across clients, for the filter sheet.
  List<String> get allSpecies =>
      {for (final c in clients) ...c.pets.map((p) => p.species)}.toList()
        ..sort();

  List<String> breedsFor(Set<String> species) => {
    for (final c in clients)
      for (final p in c.pets)
        if (species.isEmpty || species.contains(p.species)) p.breed,
  }.toList()..sort();

  /// Stat tiles (`fetchCustomerStat`), derived from the mock list.
  ({String value, double? growth}) stat(ClientStat s) {
    if (remote) return stats[s] ?? (value: '—', growth: null);
    final now = DateTime.now();
    final p = periods[s] ?? StatPeriod.thisMonth;
    final end = p == StatPeriod.lastMonth
        ? DateTime(now.year, now.month, 1)
        : now;
    final start = DateTime(
      end.year,
      end.month - (p == StatPeriod.lastMonth ? 1 : p.months - 1),
      1,
    );
    bool inRange(DateTime? d) =>
        d != null && !d.isBefore(start) && d.isBefore(end.add(_day));
    switch (s) {
      case ClientStat.total:
        return (value: '${clients.length}', growth: null);
      case ClientStat.newClients:
        final n = clients.where((c) => inRange(c.createdAt)).length;
        return (value: '$n', growth: n == 0 ? -4.0 : 12.5);
      case ClientStat.active:
        final n = clients.where((c) => inRange(c.lastVisit)).length;
        return (value: '$n', growth: 8.3);
      case ClientStat.avgAppointments:
        final total = clients.fold<int>(0, (a, c) => a + c.totalVisits);
        final avg = clients.isEmpty ? 0 : total / clients.length / 6;
        return (value: avg.toStringAsFixed(1), growth: -2.1);
    }
  }

  static const _day = Duration(days: 1);

  ClientsState copyWith({
    List<Client>? clients,
    List<ClientGroup>? groups,
    ClientTab? tab,
    int? groupId,
    bool clearGroup = false,
    String? query,
    ClientFilters? filters,
    ClientFilters? draftFilters,
    Set<int>? selected,
    int? perPage,
    int? shown,
    Map<ClientStat, StatPeriod>? periods,
    int? total,
    bool? hasMore,
    bool? loading,
    String? Function()? error,
    Map<ClientStat, ({String value, double? growth})>? stats,
  }) => ClientsState(
    clients: clients ?? this.clients,
    groups: groups ?? this.groups,
    tab: tab ?? this.tab,
    groupId: clearGroup ? null : (groupId ?? this.groupId),
    query: query ?? this.query,
    filters: filters ?? this.filters,
    draftFilters: draftFilters ?? this.draftFilters,
    selected: selected ?? this.selected,
    perPage: perPage ?? this.perPage,
    shown: shown ?? this.shown,
    periods: periods ?? this.periods,
    remote: remote,
    total: total ?? this.total,
    hasMore: hasMore ?? this.hasMore,
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
    stats: stats ?? this.stats,
  );
}

// ── Store ────────────────────────────────────────────────────────────────

class ClientsStore extends Notifier<ClientsState> {
  String? _workspaceId;
  int _request = 0;
  int _page = 0;
  Timer? _searchDebounce;

  @override
  ClientsState build() {
    final api = ref.watch(clientsApiProvider);
    if (api == null) {
      return ClientsState(clients: _mockClients(), groups: _mockGroups);
    }
    // A workspace switch starts over with that workspace's clients.
    _workspaceId = ref.watch(authStore.select((s) => s.user?.workspaceId));
    ref.onDispose(() => _searchDebounce?.cancel());
    if (_workspaceId != null) {
      Future.microtask(() {
        reload();
        _loadGroups();
        for (final st in ClientStat.values) {
          _loadStat(st);
        }
      });
    }
    return ClientsState(
      clients: const [],
      groups: const [],
      remote: true,
      loading: _workspaceId != null,
    );
  }

  int _nextId = 1000;

  ClientsApi? get _api => ref.read(clientsApiProvider);

  /// First page for the current search, tab and filters.
  Future<void> reload() => _fetch(page: 0);

  Future<void> _fetch({required int page}) async {
    final api = _api;
    final ws = _workspaceId;
    if (api == null || ws == null) return;
    final id = ++_request;
    state = state.copyWith(loading: true, error: () => null);
    try {
      final res = await api.list(
        ws,
        page: page,
        size: state.perPage,
        search: state.query,
        tab: state.tab,
        groupId: state.groupId,
        filters: state.filters,
      );
      // A newer search or tab owns the list; drop stale pages.
      if (!ref.mounted || id != _request) return;
      _page = res.page;
      final merged = page == 0
          ? res.clients
          : [
              ...state.clients,
              for (final c in res.clients)
                if (!state.clients.any((x) => x.id == c.id)) c,
            ];
      state = state.copyWith(
        clients: merged,
        shown: merged.length,
        total: res.total,
        hasMore: res.hasMore,
        loading: false,
      );
    } on ApiException catch (e) {
      if (!ref.mounted || id != _request) return;
      state = state.copyWith(loading: false, error: () => e.message);
    }
  }

  Future<void> _loadGroups() async {
    final api = _api, ws = _workspaceId;
    if (api == null || ws == null) return;
    try {
      final groups = await api.groups(ws);
      if (ref.mounted) state = state.copyWith(groups: groups);
    } on ApiException {
      // No group tabs; the list still works.
    }
  }

  Future<void> _loadStat(ClientStat st) async {
    final api = _api, ws = _workspaceId;
    if (api == null || ws == null) return;
    try {
      final v = await api.stat(
        ws,
        st,
        state.periods[st] ?? StatPeriod.thisMonth,
      );
      if (ref.mounted) state = state.copyWith(stats: {...state.stats, st: v});
    } on ApiException {
      // The tile keeps showing a dash.
    }
  }

  /// Fills in a list row from `/customers/{id}` (pets, addresses,
  /// booking numbers). Returns the error message when it fails.
  Future<String?> loadDetail(int id) async {
    final api = _api, ws = _workspaceId;
    if (api == null || ws == null) return null;
    try {
      final full = await api.detail(ws, id);
      if (!ref.mounted) return null;
      final exists = state.clients.any((c) => c.id == id);
      state = state.copyWith(
        clients: exists
            ? [for (final c in state.clients) c.id == id ? full : c]
            : [...state.clients, full],
      );
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  // List
  void setQuery(String q) {
    state = state.copyWith(query: q, shown: 20);
    if (!state.remote) return;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), reload);
  }

  void setTab(ClientTab t) {
    state = state.copyWith(
      tab: t,
      clearGroup: true,
      query: '',
      shown: state.perPage,
    );
    if (state.remote) reload();
  }

  void setGroupTab(int id) {
    state = state.copyWith(groupId: id, query: '', shown: state.perPage);
    if (state.remote) reload();
  }

  void loadMore() {
    if (!state.remote) {
      state = state.copyWith(shown: state.shown + state.perPage);
    } else if (state.hasMore && !state.loading) {
      _fetch(page: _page + 1);
    }
  }

  void setPerPage(int n) {
    state = state.copyWith(perPage: n, shown: n);
    if (state.remote) reload();
  }

  void setPeriod(ClientStat s, StatPeriod p) {
    state = state.copyWith(periods: {...state.periods, s: p});
    if (state.remote) _loadStat(s);
  }

  /// Pull to refresh: the list from the top and the stat tiles.
  Future<void> refresh() async {
    if (!state.remote) return;
    for (final st in ClientStat.values) {
      _loadStat(st);
    }
    await reload();
  }

  // Selection
  void toggleSelect(int id) {
    final next = {...state.selected};
    next.contains(id) ? next.remove(id) : next.add(id);
    state = state.copyWith(selected: next);
  }

  void selectAllVisible() =>
      state = state.copyWith(selected: {for (final c in state.visible) c.id});

  void clearSelection() => state = state.copyWith(selected: {});

  // Filters
  void openFilters() => state = state.copyWith(draftFilters: state.filters);

  void editDraft(ClientFilters f) => state = state.copyWith(draftFilters: f);

  void applyFilters() {
    state = state.copyWith(filters: state.draftFilters, shown: state.perPage);
    if (state.remote) reload();
  }

  void resetFilters() {
    state = state.copyWith(
      filters: const ClientFilters(),
      draftFilters: const ClientFilters(),
    );
    if (state.remote) reload();
  }

  // Clients
  void _update(int id, Client Function(Client) change) =>
      state = state.copyWith(
        clients: [for (final c in state.clients) c.id == id ? change(c) : c],
      );

  /// Runs [call] on the server when live. Returns its error message, or
  /// null when it worked (or there is no server).
  Future<String?> _remote(
    Future<void> Function(ClientsApi api, String ws) call,
  ) async {
    final api = _api, ws = _workspaceId;
    if (!state.remote || api == null || ws == null) return null;
    try {
      await call(api, ws);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Deletes clients on the server, then drops them from the list and
  /// refreshes the totals. Returns the error message, or null.
  Future<String?> deleteClients(Set<int> ids) async {
    final err = await _remote((api, ws) => api.deleteClients(ws, ids));
    if (err != null || !ref.mounted) return err;
    state = state.copyWith(
      clients: state.clients.where((c) => !ids.contains(c.id)).toList(),
      selected: {},
      total: state.remote ? math.max(0, state.total - ids.length) : null,
    );
    if (state.remote) {
      for (final st in ClientStat.values) {
        _loadStat(st);
      }
    }
    return null;
  }

  /// Create (when [id] is null) or edit a client. Returns the client id.
  int saveClient({
    int? id,
    required String name,
    required String countryCode,
    required String phone,
    String altPhone = '',
    String email = '',
    String gender = '',
    Set<int> groupIds = const {},
  }) {
    if (id != null) {
      _update(
        id,
        (c) => c.copyWith(
          name: name,
          countryCode: countryCode,
          phone: phone,
          altPhone: altPhone,
          email: email,
          gender: gender,
          groupIds: groupIds,
        ),
      );
      return id;
    }
    final newId = _nextId++;
    state = state.copyWith(
      clients: [
        Client(
          id: newId,
          name: name,
          countryCode: countryCode,
          phone: phone,
          altPhone: altPhone,
          email: email,
          gender: gender,
          groupIds: groupIds,
          createdAt: DateTime.now(),
        ),
        ...state.clients,
      ],
    );
    return newId;
  }

  /// Saves the internal note. Returns the error message, or null.
  Future<String?> setNote(int id, String note) async {
    final err = await _remote((api, ws) => api.setNote(ws, id, note));
    if (err == null && ref.mounted) _update(id, (c) => c.copyWith(note: note));
    return err;
  }

  // Groups
  /// Adds each client to the groups (one call per client, like the web).
  Future<String?> addToGroups(Set<int> clientIds, Set<int> groupIds) async {
    final err = await _remote(
      (api, ws) => Future.wait([
        for (final id in clientIds) api.addToGroups(ws, id, groupIds),
      ]),
    );
    if (err != null || !ref.mounted) return err;
    state = state.copyWith(
      clients: [
        for (final c in state.clients)
          clientIds.contains(c.id)
              ? c.copyWith(groupIds: {...c.groupIds, ...groupIds})
              : c,
      ],
      groups: [
        for (final g in state.groups)
          groupIds.contains(g.id) && g.members != null
              ? ClientGroup(
                  id: g.id,
                  name: g.name,
                  color: g.color,
                  members: {...g.members!, ...clientIds},
                )
              : g,
      ],
      selected: {},
    );
    return null;
  }

  /// Create or rename a group and set its members. Returns its id, or
  /// the error message.
  Future<(int?, String?)> saveGroup({
    int? id,
    required String name,
    required Set<int> members,
  }) async {
    int? savedId = id;
    final err = await _remote((api, ws) async {
      savedId = await api.saveGroup(ws, id: id, name: name, members: members);
    });
    if (err != null || !ref.mounted) return (null, err);
    final gid = savedId ?? _nextId++;
    final remote = state.remote;
    final groups = id == null
        ? [
            ...state.groups,
            ClientGroup(
              id: gid,
              name: name,
              members: remote ? {...members} : null,
            ),
          ]
        : [
            for (final g in state.groups)
              g.id == id
                  ? ClientGroup(
                      id: id,
                      name: name,
                      color: g.color,
                      members: remote ? {...members} : null,
                    )
                  : g,
          ];
    state = state.copyWith(
      groups: groups,
      clients: [
        for (final c in state.clients)
          members.contains(c.id)
              ? c.copyWith(groupIds: {...c.groupIds, gid})
              : c.copyWith(groupIds: {...c.groupIds}..remove(gid)),
      ],
    );
    return (gid, null);
  }

  /// Deletes a group; its clients stay. Returns the error message, or null.
  Future<String?> deleteGroup(int id) async {
    final err = await _remote((api, ws) => api.deleteGroup(ws, id));
    if (err != null || !ref.mounted) return err;
    final wasShown = state.groupId == id;
    state = state.copyWith(
      groups: state.groups.where((g) => g.id != id).toList(),
      clients: [
        for (final c in state.clients)
          c.copyWith(groupIds: {...c.groupIds}..remove(id)),
      ],
      tab: ClientTab.all,
      clearGroup: true,
    );
    if (wasShown && state.remote) reload();
    return null;
  }

  // Advance (`AddAdvanceDrawer`): optional clearances settle due invoices.
  void addAdvance(
    int id, {
    required double amount,
    required String source,
    String reference = '',
    String note = '',
    Map<String, double> clearances = const {},
  }) {
    _update(id, (c) {
      final cleared = clearances.values.fold<double>(0, (a, b) => a + b);
      return c.copyWith(
        advances: [
          AdvancePayment(
            id: _nextId++,
            date: DateTime.now(),
            amount: amount,
            source: source,
            reference: reference,
            note: note,
            allocated: cleared,
          ),
          ...c.advances,
        ],
        dueInvoices: [
          for (final d in c.dueInvoices)
            if (d.balance - (clearances[d.number] ?? 0) > 0.009)
              DueInvoice(
                number: d.number,
                date: d.date,
                balance: d.balance - (clearances[d.number] ?? 0),
              ),
        ],
      );
    });
  }

  void deleteAdvance(int clientId, int advanceId) => _update(
    clientId,
    (c) => c.copyWith(
      advances: c.advances.where((a) => a.id != advanceId).toList(),
    ),
  );

  /// Clear past dues: settle the chosen invoices in full.
  void clearDues(int id, Set<String> numbers) => _update(
    id,
    (c) => c.copyWith(
      dueInvoices: c.dueInvoices
          .where((d) => !numbers.contains(d.number))
          .toList(),
    ),
  );

  // Addresses
  /// Saves an address (id 0 = new) and reloads the client, as the web
  /// does. Returns the error message, or null.
  Future<String?> saveAddress(int clientId, Address a) async {
    if (state.remote) {
      final err = await _remote((api, ws) => api.saveAddress(ws, clientId, a));
      return err ?? await loadDetail(clientId);
    }
    _saveAddressLocal(
      clientId,
      a.id == 0
          ? Address(
              id: _nextId++,
              line1: a.line1,
              line2: a.line2,
              city: a.city,
              state: a.state,
              pincode: a.pincode,
              country: a.country,
              primary: a.primary,
            )
          : a,
    );
    return null;
  }

  /// Deletes an address and reloads the client. Returns the error, or null.
  Future<String?> deleteAddress(int clientId, int addressId) async {
    if (state.remote) {
      final err = await _remote(
        (api, ws) => api.deleteAddress(ws, clientId, addressId),
      );
      return err ?? await loadDetail(clientId);
    }
    _deleteAddressLocal(clientId, addressId);
    return null;
  }

  void _saveAddressLocal(int clientId, Address a) => _update(clientId, (c) {
    final exists = c.addresses.any((x) => x.id == a.id);
    var list = exists
        ? [for (final x in c.addresses) x.id == a.id ? a : x]
        : [...c.addresses, a];
    if (a.primary || list.length == 1) {
      list = [for (final x in list) x.copyWith(primary: x.id == a.id)];
    }
    return c.copyWith(addresses: list);
  });

  void _deleteAddressLocal(int clientId, int addressId) =>
      _update(clientId, (c) {
        var list = c.addresses.where((a) => a.id != addressId).toList();
        if (list.isNotEmpty && !list.any((a) => a.primary)) {
          list = [list.first.copyWith(primary: true), ...list.skip(1)];
        }
        return c.copyWith(addresses: list);
      });

  int newId() => _nextId++;

  // Pets
  void addPet(int clientId, Pet p) =>
      _update(clientId, (c) => c.copyWith(pets: [...c.pets, p]));

  void updatePet(int clientId, Pet pet) => _update(
    clientId,
    (c) => c.copyWith(pets: [for (final p in c.pets) p.id == pet.id ? pet : p]),
  );

  void setDeceased(
    int clientId,
    int petId, {
    required bool deceased,
    DateTime? on,
    String notes = '',
  }) => _update(
    clientId,
    (c) => c.copyWith(
      pets: [
        for (final p in c.pets)
          p.id == petId
              ? p.copyWith(
                  deceased: deceased,
                  deceasedOn: on,
                  deceasedNotes: notes,
                )
              : p,
      ],
    ),
  );

  void deletePet(int clientId, int petId) => _update(
    clientId,
    (c) => c.copyWith(pets: c.pets.where((p) => p.id != petId).toList()),
  );

  /// Transfer Ownership: move the pet to another client.
  void transferPet(int fromId, int petId, int toId) {
    final from = state.byId(fromId);
    final pet = from?.pets.where((p) => p.id == petId).firstOrNull;
    if (pet == null || fromId == toId) return;
    state = state.copyWith(
      clients: [
        for (final c in state.clients)
          if (c.id == fromId)
            c.copyWith(pets: c.pets.where((p) => p.id != petId).toList())
          else if (c.id == toId)
            c.copyWith(pets: [...c.pets, pet])
          else
            c,
      ],
    );
  }

  /// Merge Pet: fold [sourcePetId]'s records into [targetPetId] (same
  /// client) and remove the duplicate.
  void mergePet(int clientId, int sourcePetId, int targetPetId) =>
      _update(clientId, (c) {
        final src = c.pets.firstWhere((p) => p.id == sourcePetId);
        return c.copyWith(
          pets: [
            for (final p in c.pets)
              if (p.id == targetPetId)
                Pet(
                  id: p.id,
                  name: p.name,
                  species: p.species,
                  breed: p.breed,
                  sex: p.sex,
                  dob: p.dob,
                  weightKg: p.weightKg,
                  color: p.color,
                  avatar: p.avatar,
                  neutered: p.neutered,
                  microchip: p.microchip.isEmpty ? src.microchip : p.microchip,
                  bloodType: p.bloodType,
                  activityLevel: p.activityLevel,
                  behaviour: p.behaviour,
                  marks: p.marks,
                  heightCm: p.heightCm,
                  temperature: p.temperature,
                  heartRate: p.heartRate,
                  respiratoryRate: p.respiratoryRate,
                  mentation: p.mentation,
                  mucousMembrane: p.mucousMembrane,
                  vaccinations: [...p.vaccinations, ...src.vaccinations],
                  dewormings: [...p.dewormings, ...src.dewormings],
                  labTests: [...p.labTests, ...src.labTests],
                  prescriptions: [...p.prescriptions, ...src.prescriptions],
                  soap: [...p.soap, ...src.soap],
                  documents: [...p.documents, ...src.documents],
                )
              else if (p.id != sourcePetId)
                p,
          ],
        );
      });
}

final clientsStore = NotifierProvider<ClientsStore, ClientsState>(
  ClientsStore.new,
);

/// Per-form scratch values (text fields, toggles) so forms keep no
/// widget state. Keyed by a form id; each form resets its draft on open.
/// (Not auto-dispose: a form seeds the draft before anything watches it.)
class DraftStore extends Notifier<Map<String, Object?>> {
  DraftStore(this.formId);
  final String formId;

  @override
  Map<String, Object?> build() => {};

  void set(String key, Object? value) => state = {...state, key: value};
  void setAll(Map<String, Object?> values) => state = {...state, ...values};
  void reset([Map<String, Object?> values = const {}]) => state = {...values};
}

final draftStore =
    NotifierProvider.family<DraftStore, Map<String, Object?>, String>(
      DraftStore.new,
    );

// ── Mock data ────────────────────────────────────────────────────────────

const _mockGroups = [
  ClientGroup(id: 1, name: 'VIP', color: Color(0xFF7C3AED)),
  ClientGroup(id: 2, name: 'Monthly Grooming', color: Color(0xFF0072ED)),
  ClientGroup(id: 3, name: 'Senior Pets', color: Color(0xFFD97706)),
];

const paymentSources = ['Cash', 'UPI', 'Card', 'Bank Transfer', 'Cheque'];
const genders = ['Male', 'Female', 'Other'];
const speciesOptions = ['Dog', 'Cat', 'Bird', 'Rabbit', 'Other'];
const breedOptions = {
  'Dog': [
    'Labrador Retriever',
    'Golden Retriever',
    'German Shepherd',
    'Beagle',
    'Shih Tzu',
    'Pug',
    'Indie',
  ],
  'Cat': ['Persian', 'Siamese', 'Maine Coon', 'Indian Shorthair'],
  'Bird': ['Budgerigar', 'Cockatiel', 'African Grey'],
  'Rabbit': ['Holland Lop', 'Netherland Dwarf'],
  'Other': ['Mixed'],
};

const avatarColors = [
  Color(0xFFF59E0B),
  Color(0xFF10B981),
  Color(0xFF6366F1),
  Color(0xFFEC4899),
  Color(0xFF0EA5E9),
  Color(0xFF8B5CF6),
  Color(0xFFEF4444),
];

List<Client> _mockClients() {
  final now = DateTime.now();
  DateTime d(int days, [int h = 11]) =>
      DateTime(now.year, now.month, now.day + days, h, days.isEven ? 0 : 30);

  final vaccines = [
    MedicalEntry(
      title: 'DHPPi + Lepto (Booster)',
      date: d(-40),
      due: d(325),
      by: 'Dr. Mehta',
      detail: 'Batch NV-2231 · Left shoulder',
    ),
    MedicalEntry(
      title: 'Anti-Rabies',
      date: d(-200),
      due: d(165),
      by: 'Dr. Mehta',
      detail: 'Batch RB-1190',
    ),
  ];
  final deworm = [
    MedicalEntry(
      title: 'Drontal Plus',
      date: d(-25),
      due: d(65),
      by: 'Dr. Rao',
      detail: '1 tablet · 10 kg',
    ),
  ];
  final labs = [
    MedicalEntry(
      title: 'CBC',
      date: d(-12),
      by: 'In-house lab',
      detail: 'Within normal limits',
    ),
    MedicalEntry(
      title: 'Liver Function Test',
      date: d(-12),
      by: 'In-house lab',
      detail: 'ALT mildly elevated (92 U/L)',
    ),
  ];
  final rx = [
    MedicalEntry(
      title: 'Amoxicillin 250 mg',
      date: d(-12),
      by: 'Dr. Mehta',
      detail: '1 tab twice daily · 7 days',
    ),
    MedicalEntry(
      title: 'Liv-52 Pet drops',
      date: d(-12),
      by: 'Dr. Mehta',
      detail: '2 ml daily · 30 days',
    ),
  ];
  final soap = [
    SoapNote(
      date: d(-12),
      vet: 'Dr. Mehta',
      subjective: 'Reduced appetite for 3 days, mild lethargy.',
      objective: 'Temp 39.4°C, HR 110, mild abdominal discomfort.',
      assessment: 'Suspected gastritis; rule out hepatic involvement.',
      plan: 'CBC + LFT, antibiotics, bland diet, review in 7 days.',
    ),
    SoapNote(
      date: d(-40),
      vet: 'Dr. Mehta',
      subjective: 'Annual check-up and booster due.',
      objective: 'Healthy, BCS 5/9, coat good.',
      assessment: 'Fit for vaccination.',
      plan: 'DHPPi + Lepto booster given.',
    ),
  ];
  final docs = [
    PetDocument(
      name: 'Blood report.pdf',
      date: d(-12),
      kind: 'PDF',
      sizeKb: 412,
    ),
    PetDocument(
      name: 'X-ray chest.jpg',
      date: d(-90),
      kind: 'Image',
      sizeKb: 1830,
    ),
  ];

  Pet pet(
    int id,
    String name,
    String species,
    String breed,
    String sex,
    int ageMonths,
    double kg,
    String color,
    int tint, {
    bool rich = false,
    bool deceased = false,
  }) => Pet(
    id: id,
    name: name,
    species: species,
    breed: breed,
    sex: sex,
    dob: DateTime(now.year, now.month - ageMonths, 14),
    weightKg: kg,
    color: color,
    avatar: avatarColors[tint % avatarColors.length],
    neutered: id.isEven,
    microchip: rich ? '9851 2100 4477 312' : '',
    bloodType: rich ? 'DEA 1.1 +' : '',
    activityLevel: rich ? 'High' : 'Moderate',
    behaviour: rich ? 'Friendly, nervous with nail clipping' : 'Calm',
    marks: rich ? 'White patch on chest' : '',
    heightCm: rich ? 56 : null,
    temperature: rich ? 38.6 : null,
    heartRate: rich ? 96 : null,
    respiratoryRate: rich ? 22 : null,
    mentation: rich ? 'Bright, alert, responsive' : '',
    mucousMembrane: rich ? 'Pink' : '',
    deceased: deceased,
    deceasedOn: deceased ? d(-60) : null,
    deceasedNotes: deceased ? 'Passed peacefully at home.' : '',
    vaccinations: rich ? vaccines : vaccines.take(1).toList(),
    dewormings: rich ? deworm : const [],
    labTests: rich ? labs : const [],
    prescriptions: rich ? rx : const [],
    soap: rich ? soap : soap.skip(1).toList(),
    documents: rich ? docs : const [],
  );

  List<ActivityRow> services(String pet) => [
    ActivityRow(
      invoiceNo: 'INV-1042',
      date: d(-12),
      petName: pet,
      items: ['Consultation', 'CBC', 'Liver Function Test'],
      by: 'Dr. Mehta',
      total: 2150,
      status: 'Due',
    ),
    ActivityRow(
      invoiceNo: 'INV-0988',
      date: d(-40),
      petName: pet,
      items: ['Annual check-up', 'DHPPi + Lepto'],
      by: 'Dr. Mehta',
      total: 1650,
      status: 'Paid',
    ),
    ActivityRow(
      invoiceNo: 'INV-0931',
      date: d(-75),
      petName: pet,
      items: ['Full Groom', 'Nail trim'],
      by: 'Sana',
      total: 1200,
      status: 'Paid',
    ),
  ];

  List<ActivityRow> products(String pet) => [
    ActivityRow(
      invoiceNo: 'INV-1042',
      date: d(-12),
      petName: pet,
      items: ['Amoxicillin 250 mg × 14', 'Liv-52 Pet drops × 1'],
      by: 'Front desk',
      total: 640,
      status: 'Due',
    ),
    ActivityRow(
      invoiceNo: 'INV-0975',
      date: d(-52),
      petName: pet,
      items: ['Royal Canin Adult 3 kg'],
      by: 'Front desk',
      total: 2350,
      status: 'Paid',
    ),
  ];

  List<ActivityRow> labRows(String pet) => [
    ActivityRow(
      invoiceNo: 'LAB-0192',
      date: d(-12),
      petName: pet,
      items: ['CBC', 'Liver Function Test'],
      by: 'In-house lab',
      total: 1550,
      status: 'Paid',
    ),
  ];

  final names = [
    ('Rohan Sharma', 'Male', '98765 43210', 'rohan.sharma@gmail.com'),
    ('Ananya Iyer', 'Female', '99887 66554', 'ananya.iyer@outlook.com'),
    ('Kabir Khan', 'Male', '91234 56780', ''),
    ('Priya Nair', 'Female', '90000 11223', 'priya.nair@yahoo.in'),
    ('Arjun Mehta', 'Male', '98111 22334', 'arjun.m@gmail.com'),
    ('Sneha Kulkarni', 'Female', '97654 32109', ''),
    ('Vikram Singh', 'Male', '93210 98765', 'vikram.singh@gmail.com'),
    ('Meera Pillai', 'Female', '94455 66778', 'meera.p@gmail.com'),
    ('Aditya Rao', 'Male', '95566 77889', ''),
    ('Ishita Das', 'Female', '96677 88990', 'ishita.das@gmail.com'),
    ('Karan Malhotra', 'Male', '97788 99001', 'karan.mal@gmail.com'),
    ('Divya Menon', 'Female', '98899 00112', ''),
    ('Rahul Verma', 'Male', '99900 11223', 'rahul.v@gmail.com'),
    ('Pooja Joshi', 'Female', '90011 22334', 'pooja.joshi@gmail.com'),
    ('Nikhil Gupta', 'Male', '91122 33445', ''),
    ('Tanya Kapoor', 'Female', '92233 44556', 'tanya.k@gmail.com'),
    ('Siddharth Bose', 'Male', '93344 55667', 'sid.bose@gmail.com'),
    ('Riya Chatterjee', 'Female', '94455 66779', ''),
    ('Manish Patel', 'Male', '95566 77880', 'manish.p@gmail.com'),
    ('Neha Reddy', 'Female', '96677 88991', 'neha.reddy@gmail.com'),
    ('Aman Saxena', 'Male', '97788 99002', ''),
    ('Kavya Shetty', 'Female', '98899 00113', 'kavya.s@gmail.com'),
    ('Harsh Agarwal', 'Male', '99900 11224', ''),
    ('Simran Kaur', 'Female', '90011 22335', 'simran.k@gmail.com'),
  ];

  final petSets = <List<Pet> Function(int)>[
    (i) => [
      pet(
        i * 10 + 1,
        'Bruno',
        'Dog',
        'Labrador Retriever',
        'Male',
        50,
        31.5,
        'Yellow',
        i,
        rich: true,
      ),
      pet(
        i * 10 + 2,
        'Misty',
        'Cat',
        'Persian',
        'Female',
        30,
        4.2,
        'White',
        i + 3,
      ),
    ],
    (i) => [
      pet(
        i * 10 + 1,
        'Coco',
        'Dog',
        'Shih Tzu',
        'Female',
        26,
        6.4,
        'Brown & White',
        i,
        rich: true,
      ),
    ],
    (i) => [
      pet(
        i * 10 + 1,
        'Simba',
        'Cat',
        'Indian Shorthair',
        'Male',
        18,
        4.8,
        'Orange',
        i,
      ),
      pet(
        i * 10 + 2,
        'Max',
        'Dog',
        'German Shepherd',
        'Male',
        72,
        34,
        'Black & Tan',
        i + 2,
        rich: true,
      ),
      pet(
        i * 10 + 3,
        'Kiwi',
        'Bird',
        'Budgerigar',
        'Female',
        14,
        0.04,
        'Green',
        i + 4,
      ),
    ],
    (i) => [
      pet(
        i * 10 + 1,
        'Luna',
        'Dog',
        'Beagle',
        'Female',
        40,
        11,
        'Tricolour',
        i,
        rich: true,
      ),
    ],
    (i) => [
      pet(i * 10 + 1, 'Tiger', 'Dog', 'Indie', 'Male', 110, 18, 'Fawn', i),
      pet(
        i * 10 + 2,
        'Shadow',
        'Dog',
        'Pug',
        'Male',
        130,
        8,
        'Black',
        i + 1,
        deceased: true,
      ),
    ],
    (i) => [
      pet(
        i * 10 + 1,
        'Bun',
        'Rabbit',
        'Holland Lop',
        'Female',
        20,
        1.6,
        'Grey',
        i,
      ),
    ],
  ];

  return [
    for (var i = 0; i < names.length; i++)
      () {
        final (name, gender, phone, email) = names[i];
        final pets = petSets[i % petSets.length](i + 1);
        final visits = [4, 14, 26, 8, 2, 31, 11, 6][i % 8];
        final revenue = 1800.0 + (i * 2375) % 42000;
        final hasDue = i % 3 == 0;
        return Client(
          id: 101 + i,
          name: name,
          gender: gender,
          phone: phone,
          email: email,
          altPhone: i % 4 == 0 ? '80000 1${i.toString().padLeft(4, '0')}' : '',
          isAppUser: i % 3 != 1,
          isHighPaying: revenue > 25000,
          isPriority: i % 5 == 0,
          groupIds: {
            if (i % 4 == 0) 1,
            if (i % 3 == 2) 2,
            if (pets.any((p) => p.dob.year < now.year - 7)) 3,
          },
          createdAt: d(-(i * 23 + 3)),
          lastVisit: d(-(i * 3 + 1), 10 + i % 7),
          nextVisit: i % 2 == 0 ? d(i % 9 + 1, 9 + i % 8) : null,
          totalVisits: visits,
          revenue: revenue,
          minRevenue: 350,
          maxRevenue: revenue / 3,
          completed: visits,
          upcoming: i % 2 == 0 ? 1 + i % 3 : 0,
          cancelled: i % 4,
          noShows: i % 3 == 0 ? 1 : 0,
          followUp: i.isEven,
          note: i == 0
              ? 'Prefers morning slots. Bruno is anxious around other dogs, use the side room.'
              : '',
          pets: pets,
          addresses: [
            if (i % 3 != 2)
              Address(
                id: 5000 + i,
                line1: '${12 + i}, Palm Grove Apartments',
                line2: 'Hiranandani Gardens, Powai',
                city: 'Mumbai',
                state: 'Maharashtra',
                pincode: '400076',
                primary: true,
              ),
            if (i == 0)
              const Address(
                id: 4999,
                line1: 'Flat 7B, Sea Breeze',
                line2: 'Carter Road, Bandra West',
                city: 'Mumbai',
                state: 'Maharashtra',
                pincode: '400050',
              ),
          ],
          services: services(pets.first.name),
          products: products(pets.first.name),
          labActivity: i.isEven ? labRows(pets.first.name) : const [],
          consents: [
            ConsentForm(
              title: 'Anaesthesia Consent',
              petName: pets.first.name,
              date: d(-12),
              signed: true,
            ),
            if (i.isEven)
              ConsentForm(
                title: 'Grooming Waiver',
                petName: pets.first.name,
                date: d(-75),
                signed: i % 4 == 0,
              ),
          ],
          advances: [
            if (i % 4 == 1)
              AdvancePayment(
                id: 7000 + i,
                date: d(-20),
                amount: 2000,
                source: 'UPI',
                reference: 'UPI/4471${i}2',
                note: 'Package prepayment',
                allocated: 500,
              ),
          ],
          reminders: [
            Reminder(
              petName: pets.first.name,
              title: 'Deworming due',
              due: d(5 + i % 6),
            ),
            if (i.isEven)
              Reminder(
                petName: pets.first.name,
                title: 'Vaccination booster',
                due: d(30 + i),
              ),
          ],
          dueInvoices: [
            if (hasDue)
              DueInvoice(number: 'INV-1042', date: d(-12), balance: 750),
            if (hasDue && i % 2 == 0)
              DueInvoice(number: 'INV-0921', date: d(-60), balance: 450),
          ],
        );
      }(),
  ];
}
