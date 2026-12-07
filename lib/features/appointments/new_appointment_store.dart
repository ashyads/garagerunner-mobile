import 'dart:async';
import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/auth_store.dart';
import '../calendar/calendar_store.dart';
import '../clients/clients_api.dart';
import '../clients/clients_store.dart';
import 'appointments_api.dart';

/// Appointment colours (`COLORS` in the web's `lib/content.tsx`). The
/// picker shows Auto and the first six, like the web's `maxColors={7}`.
const appointmentColors = <(String, Color)>[
  ('gray', Color(0xFF9CA3AF)),
  ('orange', Color(0xFFFB923C)),
  ('amber', Color(0xFFFBBF24)),
  ('red', Color(0xFFEF4444)),
  ('rose', Color(0xFFF43F5E)),
  ('fuchsia', Color(0xFFC026D3)),
  ('violet', Color(0xFF7C3AED)),
  ('green', Color(0xFF22C55E)),
  ('lime', Color(0xFFA3E635)),
  ('blue', Color(0xFF3B82F6)),
  ('sky', Color(0xFF38BDF8)),
  ('emerald', Color(0xFF047857)),
  ('amber-dark', Color(0xFF92400E)),
  ('purple', Color(0xFF6D28D9)),
];

/// The web's tag choices (`BookingExtra.tsx`).
const appointmentTags = <(String, String)>[
  ('urgent', 'Urgent'),
  ('follow-up', 'Follow-up'),
  ('consultation', 'Consultation'),
  ('treatment', 'Treatment'),
];

/// One service on the new appointment (`CreateBookingServiceItem`).
class ServiceLine {
  const ServiceLine({
    required this.key,
    required this.petId,
    required this.petName,
    required this.service,
    required this.memberId,
    required this.memberName,
    required this.unitPrice,
    required this.unitDuration,
    required this.pause,
    required this.quantity,
    this.addressId,
    this.consentForms = const [],
    this.start,
    this.end,
  });

  final String key;
  final int petId;
  final String petName;
  final ServiceItem service;
  final int memberId;
  final String memberName;
  final double unitPrice;
  final int unitDuration;
  final int pause;
  final int quantity;
  final int? addressId;
  final List<ConsentFormItem> consentForms;
  final DateTime? start;
  final DateTime? end;

  double get price => unitPrice * quantity;
  int get duration => unitDuration * quantity;

  ServiceLine copyWith({int? quantity, DateTime? start, DateTime? end}) =>
      ServiceLine(
        key: key,
        petId: petId,
        petName: petName,
        service: service,
        memberId: memberId,
        memberName: memberName,
        unitPrice: unitPrice,
        unitDuration: unitDuration,
        pause: pause,
        quantity: quantity ?? this.quantity,
        addressId: addressId,
        consentForms: consentForms,
        start: start ?? this.start,
        end: end ?? this.end,
      );
}

/// What [NewAppointmentStore.submit] needs from the screen next.
sealed class SubmitOutcome {
  const SubmitOutcome();
}

class SubmitInvalid extends SubmitOutcome {
  const SubmitInvalid();
}

/// The start is in the past: ask before booking.
class SubmitPastDate extends SubmitOutcome {
  const SubmitPastDate();
}

/// Some team members are busy: ask before booking anyway.
class SubmitConflicts extends SubmitOutcome {
  const SubmitConflicts(this.members);
  final List<AvailabilityConflict> members;
}

class SubmitFailed extends SubmitOutcome {
  const SubmitFailed(this.message);
  final String message;
}

class SubmitDone extends SubmitOutcome {
  const SubmitDone();
}

class NewAppointmentState {
  const NewAppointmentState({
    required this.start,
    this.end,
    this.kind = AppointmentKind.newVisit,
    this.channel = AppointmentChannel.walkIn,
    this.color = 'auto',
    this.tags = const {},
    this.notes = '',
    this.whatsapp = true,
    this.client,
    this.clientLoading = false,
    this.clientError,
    this.lines = const [],
    this.services = const [],
    this.members = const [],
    this.consentForms = const [],
    this.lookupsLoading = false,
    this.lookupsError,
    this.expandedPetId,
    this.petTab = 'details',
    this.alerts = const {},
    this.customerError,
    this.servicesError,
    this.submitting = false,
    this.editingId,
    this.editLoading = false,
  });

  final DateTime start;

  /// When the last service ends; null before any service is added.
  final DateTime? end;
  final AppointmentKind kind;
  final AppointmentChannel channel;

  /// A name from [appointmentColors], or "auto".
  final String color;
  final Set<String> tags;
  final String notes;
  final bool whatsapp;

  final Client? client;
  final bool clientLoading;
  final String? clientError;
  final List<ServiceLine> lines;

  final List<ServiceItem> services;
  final List<TeamMember> members;
  final List<ConsentFormItem> consentForms;
  final bool lookupsLoading;
  final String? lookupsError;

  /// The pet whose details are open in the client card.
  final int? expandedPetId;

  /// "details" or "alerts".
  final String petTab;

  /// Medical alerts by pet id; null while loading.
  final Map<int, List<MedicalAlert>?> alerts;

  final String? customerError;
  final String? servicesError;
  final bool submitting;

  /// The appointment being edited; null when booking a new one.
  final int? editingId;

  /// The appointment being edited is still loading.
  final bool editLoading;
  bool get editing => editingId != null;

  /// Living pets: deceased ones can't be booked.
  List<Pet> get pets => [
    for (final p in client?.sortedPets ?? const <Pet>[])
      if (!p.deceased) p,
  ];

  double get subtotal => lines.fold(0, (s, l) => s + l.price);
  double get total => subtotal;

  NewAppointmentState copyWith({
    DateTime? start,
    DateTime? Function()? end,
    AppointmentKind? kind,
    AppointmentChannel? channel,
    String? color,
    Set<String>? tags,
    String? notes,
    bool? whatsapp,
    Client? Function()? client,
    bool? clientLoading,
    String? Function()? clientError,
    List<ServiceLine>? lines,
    List<ServiceItem>? services,
    List<TeamMember>? members,
    List<ConsentFormItem>? consentForms,
    bool? lookupsLoading,
    String? Function()? lookupsError,
    int? Function()? expandedPetId,
    String? petTab,
    Map<int, List<MedicalAlert>?>? alerts,
    String? Function()? customerError,
    String? Function()? servicesError,
    bool? submitting,
    bool? editLoading,
  }) => NewAppointmentState(
    start: start ?? this.start,
    end: end == null ? this.end : end(),
    kind: kind ?? this.kind,
    channel: channel ?? this.channel,
    color: color ?? this.color,
    tags: tags ?? this.tags,
    notes: notes ?? this.notes,
    whatsapp: whatsapp ?? this.whatsapp,
    client: client == null ? this.client : client(),
    clientLoading: clientLoading ?? this.clientLoading,
    clientError: clientError == null ? this.clientError : clientError(),
    lines: lines ?? this.lines,
    services: services ?? this.services,
    members: members ?? this.members,
    consentForms: consentForms ?? this.consentForms,
    lookupsLoading: lookupsLoading ?? this.lookupsLoading,
    lookupsError: lookupsError == null ? this.lookupsError : lookupsError(),
    expandedPetId: expandedPetId == null ? this.expandedPetId : expandedPetId(),
    petTab: petTab ?? this.petTab,
    alerts: alerts ?? this.alerts,
    customerError: customerError == null ? this.customerError : customerError(),
    servicesError: servicesError == null ? this.servicesError : servicesError(),
    submitting: submitting ?? this.submitting,
    editingId: editingId,
    editLoading: editLoading ?? this.editLoading,
  );
}

/// Now, rounded up to the next quarter hour (`getNextRoundedValue(15)`).
DateTime nextQuarterHour([DateTime? from]) {
  final now = from ?? DateTime.now();
  final mins = ((now.hour * 60 + now.minute) / 15).ceil() * 15;
  return DateTime(now.year, now.month, now.day).add(Duration(minutes: mins));
}

/// New Appointment (`app/pr/appointments/create` + `useCreateBookingStore`),
/// against the live API only.
class NewAppointmentStore extends Notifier<NewAppointmentState> {
  int _clientRequest = 0;
  int _uid = 0;

  AppointmentsApi? get _api => ref.read(appointmentsApiProvider);
  ClientsApi? get _clients => ref.read(clientsApiProvider);
  String? get _ws => ref.read(authStore).user?.workspaceId;

  @override
  NewAppointmentState build() => NewAppointmentState(start: nextQuarterHour());

  /// Fresh form; [date] keeps the time of day it carries (a calendar slot)
  /// unless it is midnight, and [customerId] preselects a client.
  void open({DateTime? date, int? customerId}) {
    var start = nextQuarterHour();
    if (date != null) {
      start = date.hour == 0 && date.minute == 0
          ? DateTime(date.year, date.month, date.day, start.hour, start.minute)
          : date;
    }
    state = NewAppointmentState(start: start, lookupsLoading: true);
    _loadLookups();
    if (customerId != null) selectClient(customerId);
  }

  /// Loads appointment [appointmentId] into the form for editing (the
  /// web's `appointments/edit/[id]`). Returns an error, or null.
  Future<String?> openEdit(int appointmentId) async {
    state = NewAppointmentState(
      start: nextQuarterHour(),
      lookupsLoading: true,
      editingId: appointmentId,
      editLoading: true,
    );
    final api = _api, ws = _ws;
    if (api == null || ws == null) {
      state = state.copyWith(
        editLoading: false,
        lookupsLoading: false,
        lookupsError: () => 'Connect to the internet to edit appointments.',
      );
      return 'Connect to the internet to edit appointments.';
    }
    try {
      final lookups = _loadLookups();
      final b = await api.editable(ws, appointmentId);
      await lookups;
      if (!ref.mounted) return null;
      if (b.customerId != null) await selectClient(b.customerId!);
      if (!ref.mounted) return null;
      ConsentFormItem known(ConsentFormItem f) =>
          state.consentForms.where((c) => c.id == f.id).firstOrNull ?? f;
      final lines = [
        for (final l in b.lines)
          ServiceLine(
            key: newKey(),
            petId: l.petId,
            petName: l.petName,
            // The live service (discounts, members) when it still exists.
            service:
                state.services.where((x) => x.id == l.service.id).firstOrNull ??
                l.service,
            memberId: l.memberId,
            memberName: l.memberName,
            unitPrice: l.unitPrice,
            unitDuration: l.unitDuration,
            pause: l.pause,
            quantity: l.quantity,
            addressId: l.addressId,
            consentForms: [for (final f in l.consentForms) known(f)],
          ),
      ];
      final start = b.start ?? state.start;
      final scheduled = _schedule(start, lines);
      state = state.copyWith(
        start: start,
        lines: scheduled,
        end: () => _endOf(start, scheduled),
        kind: b.kind,
        channel: b.channel,
        notes: b.notes,
        color: _colorName(b.colorHex),
        tags: b.tags.toSet(),
        editLoading: false,
      );
      return null;
    } on ApiException catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(editLoading: false, lookupsError: () => e.message);
      return e.message;
    }
  }

  /// `getColorNameByHex`; unknown colours stay on Auto.
  static String _colorName(String hex) {
    final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    if (v == null) return 'auto';
    return appointmentColors
            .where((c) => (c.$2.toARGB32() & 0xFFFFFF) == v)
            .firstOrNull
            ?.$1 ??
        'auto';
  }

  Future<void> _loadLookups() async {
    final api = _api, ws = _ws;
    if (api == null || ws == null) {
      state = state.copyWith(
        lookupsLoading: false,
        lookupsError: () => 'Connect to the internet to book appointments.',
      );
      return;
    }
    try {
      final results = await Future.wait([
        api.services(ws),
        api.members(ws),
        // Consent forms are optional: a failure just hides them.
        api.consentForms(ws).catchError((_) => <ConsentFormItem>[]),
      ]);
      if (!ref.mounted) return;
      state = state.copyWith(
        services: results[0] as List<ServiceItem>,
        members: results[1] as List<TeamMember>,
        consentForms: results[2] as List<ConsentFormItem>,
        lookupsLoading: false,
        lookupsError: () => null,
      );
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        lookupsLoading: false,
        lookupsError: () => e.message,
      );
    }
  }

  Future<void> retryLookups() async {
    state = state.copyWith(lookupsLoading: true, lookupsError: () => null);
    await _loadLookups();
  }

  // ── When ───────────────────────────────────────────────

  void setDay(DateTime day) => _setStart(
    DateTime(
      day.year,
      day.month,
      day.day,
      state.start.hour,
      state.start.minute,
    ),
  );

  void setStartTime(int hour, int minute) => _setStart(
    DateTime(
      state.start.year,
      state.start.month,
      state.start.day,
      hour,
      minute,
    ),
  );

  void _setStart(DateTime start) {
    final lines = _schedule(start, state.lines);
    state = state.copyWith(
      start: start,
      lines: lines,
      end: () => _endOf(start, lines),
    );
  }

  void setKind(AppointmentKind k) => state = state.copyWith(kind: k);

  // ── Client ─────────────────────────────────────────────

  Future<void> selectClient(int id) async {
    final api = _clients, ws = _ws;
    if (api == null || ws == null) return;
    final changed = state.client?.id != id;
    final req = ++_clientRequest;
    state = state.copyWith(
      clientLoading: true,
      clientError: () => null,
      customerError: () => null,
      // A different client starts the services over (the web does too).
      lines: changed ? const [] : null,
      end: changed ? () => null : null,
      expandedPetId: changed ? () => null : null,
      petTab: changed ? 'details' : null,
    );
    try {
      final c = await api.detail(ws, id);
      if (!ref.mounted || req != _clientRequest) return;
      state = state.copyWith(client: () => c, clientLoading: false);
    } on ApiException catch (e) {
      if (!ref.mounted || req != _clientRequest) return;
      state = state.copyWith(
        clientLoading: false,
        clientError: () => e.message,
      );
    }
  }

  void clearClient() {
    _clientRequest++;
    state = state.copyWith(
      client: () => null,
      clientLoading: false,
      clientError: () => null,
      lines: const [],
      end: () => null,
      expandedPetId: () => null,
    );
  }

  void togglePet(int petId) {
    final open = state.expandedPetId == petId;
    state = state.copyWith(
      expandedPetId: () => open ? null : petId,
      petTab: 'details',
    );
  }

  Future<void> setPetTab(int petId, String tab) async {
    state = state.copyWith(petTab: tab);
    if (tab != 'alerts' || state.alerts.containsKey(petId)) return;
    final api = _api;
    if (api == null) return;
    state = state.copyWith(alerts: {...state.alerts, petId: null});
    try {
      final list = await api.medicalAlerts(petId);
      if (ref.mounted) {
        state = state.copyWith(alerts: {...state.alerts, petId: list});
      }
    } on ApiException {
      if (ref.mounted) {
        state = state.copyWith(alerts: {...state.alerts, petId: const []});
      }
    }
  }

  // ── Services ───────────────────────────────────────────

  /// Members who can do [serviceId] (`getAssignableMembersForService`).
  List<TeamMember> membersFor(ServiceItem service, List<TeamMember> members) {
    final bookable = [
      for (final m in members)
        if (m.canBook) m,
    ];
    final mapped = [
      for (final m in bookable)
        if (m.performs(service.id)) m,
    ];
    if (mapped.isNotEmpty) return mapped;
    if (service.memberIds.isNotEmpty) {
      final listed = [
        for (final m in bookable)
          if (service.memberIds.contains(m.id)) m,
      ];
      if (listed.isNotEmpty) return listed;
    }
    return bookable;
  }

  /// Team members for one service (`/members?serviceId=`); the full list
  /// when that fails.
  Future<List<TeamMember>> fetchMembers(int serviceId) async {
    final api = _api, ws = _ws;
    if (api == null || ws == null) return state.members;
    try {
      final list = await api.members(ws, serviceId: serviceId);
      return list.isEmpty ? state.members : list;
    } on ApiException {
      return state.members;
    }
  }

  /// Adds a service, or replaces the one with [replaceKey]. Returns why it
  /// can't be added, or null.
  String? saveLine(ServiceLine line, {String? replaceKey}) {
    final others = [
      for (final l in state.lines)
        if (l.key != replaceKey) l,
    ];
    final duplicate = others.any(
      (l) =>
          l.petId == line.petId &&
          l.memberId == line.memberId &&
          l.service.id == line.service.id,
    );
    if (duplicate) {
      return 'This service already exists for the same pet and team member!';
    }
    if (line.service.isBasic &&
        others.any((l) => l.service.isBasic && l.petId == line.petId)) {
      return 'Multiple basic services cannot be booked for the same pet in a '
          'single appointment. Please create separate appointments for each '
          'basic service.';
    }
    final next = [
      for (final l in state.lines)
        if (l.key == replaceKey) line else l,
      if (replaceKey == null || !state.lines.any((l) => l.key == replaceKey))
        line,
    ];
    _setLines(next);
    return null;
  }

  String newKey() => 'line-${++_uid}';

  void removeLine(String key) => _setLines([
    for (final l in state.lines)
      if (l.key != key) l,
  ]);

  void setQuantity(String key, int quantity) => _setLines([
    for (final l in state.lines)
      l.key == key ? l.copyWith(quantity: quantity.clamp(1, 20)) : l,
  ]);

  void _setLines(List<ServiceLine> lines) {
    final scheduled = _schedule(state.start, lines);
    state = state.copyWith(
      lines: scheduled,
      end: () => _endOf(state.start, scheduled),
      servicesError: () => null,
    );
  }

  /// `getNextAvailableTimeSlot`, one service after another: a service
  /// waits for its team member and its pet to be free.
  static List<ServiceLine> _schedule(DateTime start, List<ServiceLine> lines) {
    final placed = <ServiceLine>[];
    for (final l in lines) {
      var at = start;
      final sorted = [...placed]..sort((a, b) => a.start!.compareTo(b.start!));
      for (final p in sorted) {
        bool overlaps(DateTime t) =>
            !t.isBefore(p.start!) && t.isBefore(p.end!);
        if (p.memberId == l.memberId && overlaps(at)) at = p.end!;
        if (p.petId == l.petId && overlaps(at)) at = p.end!;
      }
      final end = at.add(Duration(minutes: l.duration + l.pause));
      placed.add(l.copyWith(start: at, end: end));
    }
    return placed;
  }

  static DateTime? _endOf(DateTime start, List<ServiceLine> lines) {
    if (lines.isEmpty) return null;
    return lines.map((l) => l.end!).reduce((a, b) => a.isAfter(b) ? a : b);
  }

  // ── Extras ─────────────────────────────────────────────

  void setChannel(AppointmentChannel c) => state = state.copyWith(channel: c);
  void setColor(String c) => state = state.copyWith(color: c);
  void setNotes(String v) => state = state.copyWith(notes: v);
  void setWhatsapp(bool v) => state = state.copyWith(whatsapp: v);

  void toggleTag(String tag) {
    final tags = {...state.tags};
    if (!tags.remove(tag)) tags.add(tag);
    state = state.copyWith(tags: tags);
  }

  // ── Create ─────────────────────────────────────────────

  /// Validates, asks about a past start and busy team members (through
  /// the outcome), then books. Call again with the flags once confirmed.
  Future<SubmitOutcome> submit({
    bool pastConfirmed = false,
    bool skipAvailability = false,
  }) async {
    if (state.submitting) return const SubmitInvalid();
    final noClient = state.client == null;
    final noLines = state.lines.isEmpty;
    state = state.copyWith(
      customerError: () => noClient ? 'Please select a customer.' : null,
      servicesError: () => noLines ? 'Please add at least one service.' : null,
    );
    if (noClient || noLines) return const SubmitInvalid();
    if (!pastConfirmed && state.start.isBefore(DateTime.now())) {
      return const SubmitPastDate();
    }
    final api = _api, ws = _ws;
    if (api == null || ws == null) {
      return const SubmitFailed('You are offline. Try again when connected.');
    }
    state = state.copyWith(submitting: true);
    try {
      if (!skipAvailability) {
        final busy = await api.checkAvailability(ws, _body(perUnit: false));
        if (busy != null) {
          if (ref.mounted) state = state.copyWith(submitting: false);
          return SubmitConflicts(busy);
        }
      }
      final id = state.editingId;
      if (id == null) {
        await api.create(ws, _body(perUnit: true));
      } else {
        // The web's edit body: no WhatsApp flag, plus the device zone.
        final body = _body(perUnit: true)
          ..remove('sendWhatsappConfirmation')
          ..['tz'] = deviceTimeZone();
        await api.edit(ws, id, body);
      }
      if (!ref.mounted) return const SubmitDone();
      state = state.copyWith(submitting: false);
      ref.read(calendarStore.notifier).refresh();
      return const SubmitDone();
    } on ApiException catch (e) {
      if (ref.mounted) state = state.copyWith(submitting: false);
      return SubmitFailed(e.message);
    }
  }

  /// The web sends unit prices when booking and line totals when checking
  /// availability ([perUnit]).
  Map<String, dynamic> _body({required bool perUnit}) {
    final s = state;
    return {
      'customerId': s.client!.id,
      'type': s.kind.api,
      'startDate': apiUtc(s.start),
      'endDate': apiUtc(s.end ?? s.start),
      'channel': s.channel.api,
      'notes': s.notes,
      'color': _colorHex(s.color),
      'tags': s.tags.toList(),
      'details': [
        for (final l in s.lines)
          {
            'teamMemberId': l.memberId,
            'serviceId': l.service.id,
            'petId': l.petId,
            'price': perUnit ? l.unitPrice : l.price,
            'duration': l.duration,
            'pauseDuration': l.pause,
            'quantity': l.quantity,
            'startDate': apiUtc(l.start!),
            'endDate': apiUtc(l.end!),
            'addressId': l.addressId,
            'consentFormIds': [for (final f in l.consentForms) f.id],
          },
      ],
      'products': const <Object>[],
      'sendWhatsappConfirmation': s.whatsapp,
    };
  }

  /// `getColorHexByName`: "auto" picks one at random.
  static String _colorHex(String name) {
    final match = appointmentColors.where((c) => c.$1 == name).firstOrNull;
    final color =
        match?.$2 ??
        appointmentColors[Random().nextInt(appointmentColors.length)].$2;
    final rgb = color.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
}

final newAppointmentStore =
    NotifierProvider.autoDispose<NewAppointmentStore, NewAppointmentState>(
      NewAppointmentStore.new,
    );

// ── Client search (the web's `ClientPicker`) ──────────────

class ClientSearchState {
  const ClientSearchState({
    this.query = '',
    this.results = const [],
    this.loading = false,
    this.error,
  });

  final String query;
  final List<Client> results;
  final bool loading;
  final String? error;
}

class ClientSearchStore extends Notifier<ClientSearchState> {
  Timer? _debounce;
  int _request = 0;

  @override
  ClientSearchState build() {
    ref.onDispose(() => _debounce?.cancel());
    Future.microtask(() => _search(''));
    return const ClientSearchState(loading: true);
  }

  void setQuery(String q) {
    state = ClientSearchState(query: q, results: state.results, loading: true);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    final api = ref.read(clientsApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    if (api == null || ws == null) {
      state = ClientSearchState(
        query: q,
        error: 'Connect to the internet to find clients.',
      );
      return;
    }
    final req = ++_request;
    try {
      final page = await api.list(ws, page: 0, size: 20, search: q);
      if (!ref.mounted || req != _request) return;
      state = ClientSearchState(query: q, results: page.clients);
    } on ApiException catch (e) {
      if (!ref.mounted || req != _request) return;
      state = ClientSearchState(query: q, error: e.message);
    }
  }
}

final clientSearchStore =
    NotifierProvider.autoDispose<ClientSearchStore, ClientSearchState>(
      ClientSearchStore.new,
    );
