import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_time.dart';
import '../calendar/calendar_api.dart' show bookingStatusOf, cleanText;
import '../calendar/calendar_store.dart' show BookingStatus;
import '../../core/names.dart';

// ── Enums (web `lib/content.tsx`) ─────────────────────────

/// `AppointmentType` and its labels.
enum AppointmentKind {
  newVisit('New', 'New'),
  past('Past', 'Past'),
  followUp('FollowUp', 'Follow-Up'),
  emergency('Emergency', 'Emergency / Priority');

  const AppointmentKind(this.api, this.label);
  final String api;
  final String label;
}

/// `AppointmentChannel` and its labels.
enum AppointmentChannel {
  walkIn('WalkIn', 'Walk In'),
  call('Call', 'Call'),
  furrCrew('FurrCrew', 'FurrCrew'),
  socialMedia('SocialMedia', 'Social Media');

  const AppointmentChannel(this.api, this.label);
  final String api;
  final String label;

  static AppointmentChannel? fromLabel(String? v) {
    final k = (v ?? '').replaceAll(RegExp(r'\s'), '').toLowerCase();
    for (final c in values) {
      if (c.api.toLowerCase() == k ||
          c.label.replaceAll(' ', '').toLowerCase() == k) {
        return c;
      }
    }
    return k == 'furrcrewapp' ? furrCrew : null;
  }
}

// ── Detail (`GET /events/{eventId}`) ──────────────────────

/// What the appointment can do next (`booking.flowStatus`).
class FlowStatus {
  const FlowStatus({
    this.canDoNoShow = false,
    this.canReschedule = false,
    this.canEditBooking = false,
    this.canCancelBooking = false,
    this.canCheckIn = false,
    this.canRecordVisit = false,
    this.canCheckout = false,
    this.canReopenVisit = false,
    this.undoCheckIn = false,
    this.isRecordMarked = false,
    this.isCheckedIn = false,
    this.isCompleted = false,
    this.isCancelled = false,
  });

  factory FlowStatus.fromJson(Map<String, dynamic> j) {
    bool b(String k) => j[k] == true;
    return FlowStatus(
      canDoNoShow: b('canDoNoShow'),
      canReschedule: b('canReschedule'),
      canEditBooking: b('canEditBooking'),
      canCancelBooking: b('canCancelBooking'),
      canCheckIn: b('canCheckIn'),
      canRecordVisit: b('canRecordVisit'),
      canCheckout: b('canCheckout'),
      canReopenVisit: b('canReopenVisit'),
      undoCheckIn: b('undoCheckIn'),
      isRecordMarked: b('isRecordMarked'),
      isCheckedIn: b('isCheckedIn'),
      isCompleted: b('isCompleted'),
      isCancelled: b('isCancelled'),
    );
  }

  final bool canDoNoShow;
  final bool canReschedule;
  final bool canEditBooking;
  final bool canCancelBooking;
  final bool canCheckIn;
  final bool canRecordVisit;
  final bool canCheckout;
  final bool canReopenVisit;
  final bool undoCheckIn;
  final bool isRecordMarked;
  final bool isCheckedIn;
  final bool isCompleted;
  final bool isCancelled;
}

/// One service on an appointment (`booking.details[]`).
class AppointmentLine {
  const AppointmentLine({
    required this.id,
    required this.serviceName,
    required this.quantity,
    required this.amount,
    required this.staffName,
    this.start,
    this.end,
    this.addressNeeded = false,
  });

  final int id;
  final String serviceName;
  final int quantity;
  final double amount;
  final String staffName;
  final DateTime? start;
  final DateTime? end;
  final bool addressNeeded;
}

/// A consent form attached to the appointment, with its signing status.
class AppointmentConsent {
  const AppointmentConsent(this.name, this.status);
  final String name;

  /// "Pending", "Approved" or "Rejected".
  final String status;
}

class AppointmentProduct {
  const AppointmentProduct(this.name, this.sku, this.quantity, this.price);
  final String name;
  final String sku;
  final double quantity;
  final double price;
}

/// The appointment as the web's `BookingDetailsDrawer` shows it.
class AppointmentDetail {
  const AppointmentDetail({
    required this.eventId,
    required this.appointmentId,
    required this.bookingCode,
    required this.status,
    required this.statusRaw,
    required this.kind,
    required this.channelLabel,
    required this.start,
    required this.end,
    required this.staffName,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.customerEmail,
    required this.customerDue,
    required this.customerNote,
    required this.petId,
    required this.petName,
    required this.petBreed,
    required this.petSpecies,
    required this.lines,
    required this.consents,
    required this.tests,
    required this.products,
    required this.notes,
    required this.address,
    required this.addressLat,
    required this.addressLng,
    required this.flow,
  });

  final int eventId;

  /// The booking's own id: status, notes and the like go to
  /// `/appointments/{appointmentId}`.
  final int appointmentId;

  /// "Appointment ID: #…" (`booking.bookingId`).
  final String bookingCode;
  final BookingStatus status;
  final String statusRaw;
  final String kind;
  final String channelLabel;
  final DateTime? start;
  final DateTime? end;
  final String staffName;
  final int? customerId;
  final String customerName;
  final String customerPhone;
  final String customerEmail;
  final double customerDue;
  final String customerNote;
  final int? petId;
  final String petName;
  final String petBreed;
  final String petSpecies;
  final List<AppointmentLine> lines;
  final List<AppointmentConsent> consents;
  final List<String> tests;
  final List<AppointmentProduct> products;
  final String notes;

  /// Shown only when a service needs the client's address.
  final String address;
  final double? addressLat;
  final double? addressLng;
  final FlowStatus flow;

  bool get isFollowUp => kind.toLowerCase() == 'followup';
  bool get cancelled => flow.isCancelled || statusRaw == 'Cancelled';
  bool get noShow => statusRaw == 'NotVisited';
  bool get completed => statusRaw == 'Completed' || flow.isCompleted;
  bool get checkedIn =>
      flow.isCheckedIn ||
      status == BookingStatus.checkedIn ||
      status == BookingStatus.recordedVisit;
  double get total => lines.fold(0, (s, l) => s + l.amount);
  bool get showAddress =>
      address.isNotEmpty && lines.any((l) => l.addressNeeded);
}

AppointmentDetail appointmentFromEvent(Map<String, dynamic> e) {
  final b = _map(e['booking']);
  final customer = _map(b['customer']).isNotEmpty
      ? _map(b['customer'])
      : _map(e['customer']);
  final pet = _map(b['pet']);
  final address = _map(b['address']);
  final details = _maps(b['details']);
  final statusRaw = _str(b['status']).isNotEmpty
      ? _str(b['status'])
      : _str(e['status']);
  final staff = titleName(_str(_map(b['teamMember'])['name']));
  final tests = [
    for (final t
        in (_list(e['labRequestTemplateNames']).isNotEmpty
            ? _list(e['labRequestTemplateNames'])
            : _list(b['labRequestTemplateNames'])))
      cleanText('$t'),
  ];
  final addressText = _str(address['fullAddress']).isNotEmpty
      ? _str(address['fullAddress'])
      : [
          address['line1'],
          address['city'],
          address['state'],
          address['pincode'],
          address['country'],
        ].map(_str).where((s) => s.isNotEmpty).join(', ');
  return AppointmentDetail(
    eventId: _int(e['id']) ?? 0,
    appointmentId: _int(b['id']) ?? _int(e['modelId']) ?? 0,
    bookingCode: _str(b['bookingId']),
    status: bookingStatusOf(statusRaw),
    statusRaw: statusRaw,
    kind: _str(b['type']),
    channelLabel: _str(b['appointmentModeLabel']).isNotEmpty
        ? _str(b['appointmentModeLabel'])
        : (AppointmentChannel.fromLabel(_str(b['channel']))?.label ??
              'Walk In'),
    start: parseApiTime(b['startDate']) ?? parseApiTime(e['startDate']),
    end: parseApiTime(b['endDate']) ?? parseApiTime(e['endDate']),
    staffName: cleanText(staff),
    customerId: _int(customer['id']),
    customerName: titleName(_str(customer['name'])),
    customerPhone: _str(customer['phone']),
    customerEmail: _str(customer['email']),
    customerDue: _num(e['customerDueAmount']) ?? 0,
    customerNote: [
      b['customerNote'],
      b['otherCustomerNote'],
    ].map(_str).where((s) => s.isNotEmpty).join(' '),
    petId: _int(pet['id']),
    petName: titleName(_str(pet['name'])),
    petBreed: titleName(_str(_map(pet['breed'])['name'])),
    petSpecies: titleName(_str(pet['type'])),
    lines: [
      for (final d in details)
        () {
          final service = _map(d['service']);
          final base = _num(service['duration']) ?? 30;
          final duration = _num(d['duration']) ?? base;
          final qty =
              _int(d['quantity']) ??
              (duration / (base == 0 ? 30 : base)).round().clamp(1, 99);
          final price = _num(d['price']) ?? 0;
          final member = titleName(_str(_map(d['teamMember'])['name']));
          return AppointmentLine(
            id: _int(d['id']) ?? 0,
            serviceName: titleName(_str(service['name'])),
            quantity: qty,
            amount: _num(d['totalPrice']) ?? price * qty,
            staffName: cleanText(member.isNotEmpty ? member : staff),
            start: parseApiTime(d['startDate']),
            end: parseApiTime(d['endDate']),
            addressNeeded: _map(service['meta'])['isAddressNeeded'] == true,
          );
        }(),
    ],
    consents: [
      for (final f in _maps(b['consentForms']))
        AppointmentConsent(
          _str(_map(f['consentForm'])['name']).isNotEmpty
              ? _str(_map(f['consentForm'])['name'])
              : 'Unknown Form',
          _str(f['status']),
        ),
    ],
    tests: tests,
    products: [
      for (final p in _maps(b['products']))
        AppointmentProduct(
          titleName(_str(_map(p['product'])['name'])),
          _str(_map(p['product'])['sku']),
          _num(p['quantity']) ?? 0,
          _num(p['price']) ?? 0,
        ),
    ],
    notes: _str(b['notes']).isNotEmpty ? _str(b['notes']) : _str(e['notes']),
    address: addressText,
    addressLat: _num(address['lat']),
    addressLng: _num(address['lng']),
    flow: FlowStatus.fromJson(_map(b['flowStatus'])),
  );
}

// ── Edit form ─────────────────────────────────────────────

/// An appointment loaded into the edit form (the web's edit page).
class EditableBooking {
  const EditableBooking({
    required this.customerId,
    required this.kind,
    required this.channel,
    required this.start,
    required this.notes,
    required this.colorHex,
    required this.tags,
    required this.lines,
  });

  final int? customerId;
  final AppointmentKind kind;
  final AppointmentChannel channel;
  final DateTime? start;
  final String notes;
  final String colorHex;
  final List<String> tags;
  final List<EditableLine> lines;
}

/// One booked service, priced per unit like the web's edit form.
class EditableLine {
  const EditableLine({
    required this.service,
    required this.petId,
    required this.petName,
    required this.memberId,
    required this.memberName,
    required this.unitPrice,
    required this.unitDuration,
    required this.pause,
    required this.quantity,
    required this.addressId,
    required this.consentForms,
  });

  final ServiceItem service;
  final int petId;
  final String petName;
  final int memberId;
  final String memberName;
  final double unitPrice;
  final int unitDuration;
  final int pause;
  final int quantity;
  final int? addressId;
  final List<ConsentFormItem> consentForms;
}

EditableBooking editableFromJson(Map<String, dynamic> b) {
  final pet = _map(b['pet']);
  final staff = _map(b['teamMember']);
  final consents = [
    for (final f in _maps(b['consentForms']))
      if (_int(_map(f['consentForm'])['id']) case final id?)
        ConsentFormItem(id, cleanText(_str(_map(f['consentForm'])['name']))),
  ];
  final type = _str(b['type']);
  return EditableBooking(
    customerId: _int(_map(b['customer'])['id']),
    kind:
        AppointmentKind.values
            .where((k) => k.api.toLowerCase() == type.toLowerCase())
            .firstOrNull ??
        AppointmentKind.newVisit,
    channel:
        AppointmentChannel.fromLabel(_str(b['channel'])) ??
        AppointmentChannel.walkIn,
    start: parseApiTime(b['startDate']),
    notes: _str(b['notes']),
    colorHex: _str(_map(b['event'])['color']),
    tags: [for (final t in _list(_map(b['meta'])['tags'])) '$t'],
    lines: [
      for (final d in _maps(b['details']))
        if (_int(_map(d['service'])['id']) case final serviceId?)
          () {
            final service = _map(d['service']);
            final member = _map(d['teamMember']);
            final qty = (_int(d['quantity']) ?? 1).clamp(1, 99);
            final duration = _int(d['duration']) ?? 30;
            return EditableLine(
              service: ServiceItem(
                id: serviceId,
                name: titleName(_str(service['name'])),
                price: _num(service['price']) ?? 0,
                duration: _int(service['duration']) ?? duration,
                pauseDuration: _int(service['pauseDuration']) ?? 0,
                isBasic: _map(service['meta'])['isBasic'] == true,
                addressNeeded: _map(service['meta'])['isAddressNeeded'] == true,
              ),
              petId: _int(pet['id']) ?? 0,
              petName: titleName(_str(pet['name'])),
              memberId: _int(member['id']) ?? _int(staff['id']) ?? 0,
              memberName: titleName(
                _str(member['name']).isNotEmpty
                    ? _str(member['name'])
                    : _str(staff['name']),
              ),
              unitPrice: _num(d['price']) ?? 0,
              // The web keeps the line's total minutes; store per unit.
              unitDuration: (duration / qty).round(),
              pause: _int(d['pauseDuration']) ?? 0,
              quantity: qty,
              addressId: _int(_map(b['address'])['id']),
              consentForms: consents,
            );
          }(),
    ],
  );
}

/// The device's IANA zone for the edit API's `tz`. Flutter only knows the
/// abbreviation, so the clinic zone (India) is named outright.
String deviceTimeZone() {
  final now = DateTime.now();
  return now.timeZoneOffset == const Duration(hours: 5, minutes: 30)
      ? 'Asia/Kolkata'
      : now.timeZoneName;
}

// ── Booking form lookups ──────────────────────────────────

/// A bookable service (`/services`).
class ServiceItem {
  const ServiceItem({
    required this.id,
    required this.name,
    required this.price,
    required this.duration,
    required this.pauseDuration,
    this.isBasic = false,
    this.addressNeeded = false,
    this.memberIds = const [],
  });

  final int id;
  final String name;

  /// After any running discount (`getEffectivePrice`).
  final double price;
  final int duration;
  final int pauseDuration;
  final bool isBasic;
  final bool addressNeeded;

  /// `service.members`: who can perform it when no member lists it.
  final List<int> memberIds;
}

/// A team member and the services they perform, with their own prices.
class TeamMember {
  const TeamMember({
    required this.id,
    required this.name,
    this.servicePrices = const {},
    this.memberPrice,
    this.canBook = true,
  });

  final int id;
  final String name;

  /// Service id → this member's price (null: the service's own price).
  final Map<int, double?> servicePrices;
  final double? memberPrice;
  final bool canBook;

  bool performs(int serviceId) => servicePrices.containsKey(serviceId);

  /// The web's `getPriceForMember`.
  double priceFor(int serviceId, double fallback) =>
      servicePrices[serviceId] ?? memberPrice ?? fallback;
}

class ConsentFormItem {
  const ConsentFormItem(this.id, this.name);
  final int id;
  final String name;
}

/// A vaccination or deworming due (`/pets/services/{id}/medical-alerts`).
class MedicalAlert {
  const MedicalAlert(this.label, this.date);
  final String label;
  final DateTime? date;
}

/// A team member the availability check flagged.
class AvailabilityConflict {
  const AvailabilityConflict({
    required this.name,
    required this.overlapping,
    required this.blocked,
    required this.outOfShift,
  });

  final String name;
  final bool overlapping;
  final bool blocked;
  final bool outOfShift;
}

// ── API ───────────────────────────────────────────────────

/// Appointment endpoints, as the web's `appointmentsApi.ts`,
/// `useCalendarEventsStore.ts`, `servicesApi.ts`, `membersApi.ts` and
/// `consentFormsApi.ts` call them.
class AppointmentsApi {
  const AppointmentsApi(this._api);

  final ApiClient _api;

  String _ws(String ws) => '/api/workspaces/$ws';

  Future<AppointmentDetail> detail(String ws, int eventId) async {
    final res = _ok(await _api.get('${_ws(ws)}/events/$eventId'));
    final data = res['data'];
    if (data is! Map) throw const ApiException('Appointment not found.');
    return appointmentFromEvent(Map<String, dynamic>.from(data));
  }

  /// Check in, cancel, no-show or reschedule (with [startDate]).
  Future<void> setStatus(
    String ws,
    int appointmentId,
    String status, {
    String? notes,
    DateTime? startDate,
  }) async {
    _ok(
      await _api.put(
        '${_ws(ws)}/appointments/$appointmentId/status',
        data: {
          'status': status,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
          // `selectedDate.toISOString()` on the web.
          if (startDate != null)
            'startDate': startDate.toUtc().toIso8601String(),
        },
      ),
    );
  }

  Future<void> undoCheckIn(String ws, int appointmentId) async {
    _ok(await _api.get('${_ws(ws)}/appointments/$appointmentId/undo-checkin'));
  }

  Future<void> reopenVisit(String ws, int appointmentId) async {
    _ok(
      await _api.post(
        '${_ws(ws)}/appointments/$appointmentId/visit/reopen',
        data: {'remarks': 'Repoened Record Visit'},
      ),
    );
  }

  Future<void> saveNotes(String ws, int appointmentId, String notes) async {
    _ok(
      await _api.put(
        '${_ws(ws)}/appointments/$appointmentId/notes',
        data: {'notes': notes},
      ),
    );
  }

  Future<List<ServiceItem>> services(String ws, {String search = ''}) async {
    final res = await _api.get(
      '${_ws(ws)}/services',
      query: {
        if (search.trim().isNotEmpty) 'search': search.trim(),
        'size': 1000,
      },
    );
    final data = res is Map ? res['data'] : res;
    return [for (final s in _maps(data)) ?_service(s)];
  }

  /// Members who can be booked; with [serviceId], those for that service.
  Future<List<TeamMember>> members(String ws, {int? serviceId}) async {
    final res = await _api.get(
      '${_ws(ws)}/members',
      query: {'serviceId': ?serviceId},
    );
    return [
      for (final m in _maps(res is Map ? res['data'] : null))
        if (_int(m['id']) case final id?)
          TeamMember(
            id: id,
            name: titleName(_str(m['name'])),
            memberPrice: _num(m['memberPrice']),
            canBook: m['canBook'] != false,
            servicePrices: {
              for (final s in _maps(m['services']))
                // A null price is kept: the member performs it at the service price.
                // ignore: use_null_aware_elements
                if (_int(s['id']) case final sid?) sid: _num(s['price']),
            },
          ),
    ];
  }

  Future<List<ConsentFormItem>> consentForms(String ws) async {
    final res = await _api.get('${_ws(ws)}/consent-forms');
    return [
      for (final f in _maps(res is Map ? res['data'] : null))
        if (_int(f['id']) case final id?)
          ConsentFormItem(id, cleanText(_str(f['name']))),
    ];
  }

  Future<List<MedicalAlert>> medicalAlerts(int petId) async {
    final res = await _api.get('/api/pets/services/$petId/medical-alerts');
    final data = res is Map ? res['data'] : res;
    return [
      for (final a in _maps(data))
        MedicalAlert(switch (_str(a['type'])) {
          'VACCINATION' => 'Vaccination Due',
          'DEWORMING' => 'Deworming Due',
          final t => t,
        }, parseApiTime(a['entryDate'])),
    ];
  }

  /// Null when everyone is free; otherwise who is not, and why.
  Future<List<AvailabilityConflict>?> checkAvailability(
    String ws,
    Map<String, dynamic> body,
  ) async {
    final res = _ok(
      await _api.post('${_ws(ws)}/appointments/check-availability', data: body),
    );
    final data = _map(res['data']);
    if (data['isAvailable'] != false) return null;
    return [
      for (final m in _maps(data['members']))
        if (m['isAvailable'] != true)
          AvailabilityConflict(
            name: titleName(_str(m['name'])),
            overlapping: m['overlappingAppointment'] == true,
            blocked: m['blockedTime'] == true,
            outOfShift: m['outOfShift'] == true,
          ),
    ];
  }

  Future<void> create(String ws, Map<String, dynamic> body) async {
    _ok(await _api.post('${_ws(ws)}/appointments', data: body));
  }

  /// One appointment as the edit form needs it (`GET /appointments/{id}`).
  Future<EditableBooking> editable(String ws, int appointmentId) async {
    final res = _ok(await _api.get('${_ws(ws)}/appointments/$appointmentId'));
    final data = res['data'];
    if (data is! Map) throw const ApiException('Appointment not found.');
    return editableFromJson(Map<String, dynamic>.from(data));
  }

  /// Saves an edited appointment (`POST /appointments/{id}/edit`).
  Future<void> edit(
    String ws,
    int appointmentId,
    Map<String, dynamic> body,
  ) async {
    _ok(
      await _api.post(
        '${_ws(ws)}/appointments/$appointmentId/edit',
        data: body,
      ),
    );
  }

  /// The API sometimes answers 200 with `success: false`.
  static Map<String, dynamic> _ok(Object? res) {
    final m = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
    if (m['success'] == false) {
      throw ApiException(
        _str(m['message']).isNotEmpty
            ? _str(m['message'])
            : 'Something went wrong.',
      );
    }
    return m;
  }

  static ServiceItem? _service(Map<String, dynamic> s) {
    final id = _int(s['id']);
    if (id == null) return null;
    final price = _num(s['price']) ?? 0;
    final meta = _map(s['meta']);
    return ServiceItem(
      id: id,
      name: titleName(_str(s['name'])),
      price: _effectivePrice(price, _map(s['discount'])),
      duration: _int(s['duration']) ?? 30,
      pauseDuration: _int(s['pauseDuration']) ?? 0,
      isBasic: meta['isBasic'] == true,
      addressNeeded: meta['isAddressNeeded'] == true,
      memberIds: [for (final m in _maps(s['members'])) ?_int(m['id'])],
    );
  }

  /// `getEffectivePrice`: a running flat or percentage discount.
  static double _effectivePrice(double price, Map<String, dynamic> d) {
    if (d.isEmpty) return price;
    final now = DateTime.now();
    final from = DateTime.tryParse(_str(d['startsAt']));
    final to = DateTime.tryParse(_str(d['endsAt']));
    if (from == null || to == null || now.isBefore(from) || now.isAfter(to)) {
      return price;
    }
    final v = _num(d['price']) ?? 0;
    return switch (_str(d['type'])) {
      'flat' => v,
      'percentage' => price - price * v / 100,
      _ => price,
    };
  }
}

/// "2026-12-06T18:30:00.000" (UTC, no zone): the web's `toUTC`.
String apiUtc(DateTime local) {
  final s = local.toUtc().toIso8601String();
  return s.endsWith('Z') ? s.substring(0, s.length - 1) : s;
}

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

List<Object?> _list(Object? v) => v is List ? v : const [];

List<Map<String, dynamic>> _maps(Object? v) => [
  for (final e in _list(v))
    if (e is Map) Map<String, dynamic>.from(e),
];

String _str(Object? v) => v == null ? '' : '$v'.trim();

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

double? _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

final appointmentsApiProvider = Provider<AppointmentsApi?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : AppointmentsApi(api);
});
