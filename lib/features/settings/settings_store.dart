import '../../core/api/api_client.dart';
import '../auth/auth_store.dart';
import 'attendance_api.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/location/location_fix.dart' show GeoFix;

/// Settings (the web `/pr/settings` area): roles and permissions, tax
/// accounts (billing entities), subscription and attendance.
///
/// Mock data until the APIs are wired; every action below names the web
/// endpoint it stands in for.

// ── Roles ────────────────────────────────────────────────────────────────

class Permission {
  const Permission(this.id, this.group, this.name);
  final int id;
  final String group;
  final String name;
}

class Role {
  const Role({
    required this.id,
    required this.name,
    required this.permissionIds,
    this.staff = const [],
    this.owner = false,
  });

  final int id;
  final String name;
  final Set<int> permissionIds;

  /// Staff assigned to this role (`fetchWorkspaceRoleMembers`).
  final List<String> staff;

  /// Owner has every permission and cannot be edited.
  final bool owner;

  Role copyWith({String? name, Set<int>? permissionIds}) => Role(
    id: id,
    name: name ?? this.name,
    permissionIds: permissionIds ?? this.permissionIds,
    staff: staff,
    owner: owner,
  );
}

// ── Tax accounts ─────────────────────────────────────────────────────────

/// Payment-mode families a billing entity can collect through
/// (`PaymentSourcesEditor` `SOURCE_SCHEMAS`).
enum SourceType {
  upi('UPI / QR', [('upiId', 'UPI ID e.g. upiid@hdfcbank')]),
  netBanking('Net Banking / NEFT', [
    ('accountNumber', 'Account number'),
    ('ifsc', 'IFSC'),
  ]),
  card('Card / POS', [('terminalOrMid', 'POS terminal / MID')]),
  cheque('Cheque Deposit', [('accountNumber', 'Account number')]),
  cash('Cash', [('counterOrDrawer', 'Counter / drawer')]);

  const SourceType(this.label, this.fields);
  final String label;

  /// (detail key, placeholder).
  final List<(String, String)> fields;
}

class PaymentSource {
  const PaymentSource({
    required this.id,
    required this.type,
    this.nickname = '',
    this.details = const {},
    this.active = true,
    this.saved = false,
  });

  final int id;
  final SourceType type;
  final String nickname;
  final Map<String, String> details;
  final bool active;

  /// Saved sources only allow nickname and active status to change.
  final bool saved;

  PaymentSource copyWith({
    SourceType? type,
    String? nickname,
    Map<String, String>? details,
    bool? active,
    bool? saved,
  }) => PaymentSource(
    id: id,
    type: type ?? this.type,
    nickname: nickname ?? this.nickname,
    details: details ?? this.details,
    active: active ?? this.active,
    saved: saved ?? this.saved,
  );
}

enum InvoiceName { trade, legal }

class BillingEntity {
  const BillingEntity({
    required this.id,
    this.gst = true,
    this.tag = '',
    this.legalName = '',
    this.tradeName = '',
    this.pan = '',
    this.gstin = '',
    this.pinCode = '',
    this.state = '',
    this.address = '',
    this.invoicePrefix = '',
    this.showOnInvoice = InvoiceName.trade,
    this.holder = '',
    this.bankName = '',
    this.accountNumber = '',
    this.ifsc = '',
    this.active = true,
    this.sources = const [],
  });

  final int id;
  final bool gst;
  final String tag;
  final String legalName;
  final String tradeName;
  final String pan;
  final String gstin;
  final String pinCode;
  final String state;
  final String address;
  final String invoicePrefix;
  final InvoiceName showOnInvoice;
  final String holder;
  final String bankName;
  final String accountNumber;
  final String ifsc;
  final bool active;
  final List<PaymentSource> sources;

  /// Name printed on invoices (`getEntityDisplayName`).
  String get displayName {
    final trade = tradeName.isNotEmpty ? tradeName : legalName;
    final name = showOnInvoice == InvoiceName.legal ? legalName : trade;
    return name.isEmpty ? 'Entity' : name;
  }

  BillingEntity copyWith({
    bool? gst,
    String? tag,
    String? legalName,
    String? tradeName,
    String? pan,
    String? gstin,
    String? pinCode,
    String? state,
    String? address,
    String? invoicePrefix,
    InvoiceName? showOnInvoice,
    String? holder,
    String? bankName,
    String? accountNumber,
    String? ifsc,
    bool? active,
    List<PaymentSource>? sources,
  }) => BillingEntity(
    id: id,
    gst: gst ?? this.gst,
    tag: tag ?? this.tag,
    legalName: legalName ?? this.legalName,
    tradeName: tradeName ?? this.tradeName,
    pan: pan ?? this.pan,
    gstin: gstin ?? this.gstin,
    pinCode: pinCode ?? this.pinCode,
    state: state ?? this.state,
    address: address ?? this.address,
    invoicePrefix: invoicePrefix ?? this.invoicePrefix,
    showOnInvoice: showOnInvoice ?? this.showOnInvoice,
    holder: holder ?? this.holder,
    bankName: bankName ?? this.bankName,
    accountNumber: accountNumber ?? this.accountNumber,
    ifsc: ifsc ?? this.ifsc,
    active: active ?? this.active,
    sources: sources ?? this.sources,
  );

  /// Field errors, same rules as the web `validateEntity`.
  Map<String, String> validate() {
    final e = <String, String>{};
    if (legalName.trim().isEmpty) e['legalName'] = 'Legal name is required';
    if (pan.isEmpty) {
      e['pan'] = 'PAN is required';
    } else if (!RegExp(
      r'^[A-Z]{5}[0-9]{4}[A-Z]$',
      caseSensitive: false,
    ).hasMatch(pan)) {
      e['pan'] = 'Invalid PAN format';
    }
    if (gst) {
      if (gstin.isEmpty) {
        e['gstin'] = 'GSTIN is required';
      } else if (!RegExp(
        r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$',
        caseSensitive: false,
      ).hasMatch(gstin)) {
        e['gstin'] = 'Invalid GSTIN format';
      }
    }
    if (pinCode.isEmpty) {
      e['pinCode'] = 'PIN code is required';
    } else if (!RegExp(r'^[0-9]{6}$').hasMatch(pinCode)) {
      e['pinCode'] = 'Must be 6 digits';
    }
    if (address.trim().isEmpty) e['address'] = 'Address is required';
    if (holder.trim().isEmpty) e['holder'] = 'Account holder is required';
    if (bankName.trim().isEmpty) e['bankName'] = 'Bank name is required';
    if (accountNumber.isEmpty) {
      e['accountNumber'] = 'Account number is required';
    } else if (!RegExp(r'^[0-9]{9,20}$').hasMatch(accountNumber)) {
      e['accountNumber'] = 'Must be 9-20 digits';
    }
    if (ifsc.isEmpty) {
      e['ifsc'] = 'IFSC is required';
    } else if (!RegExp(
      r'^[A-Z]{4}0[A-Z0-9]{6}$',
      caseSensitive: false,
    ).hasMatch(ifsc)) {
      e['ifsc'] = 'Invalid IFSC format';
    }
    return e;
  }
}

/// State from a PIN code. The web asks api.postalpincode.in; until the app
/// has an HTTP client this uses India Post's PIN zones (first two digits).
String? stateForPin(String pin) {
  if (!RegExp(r'^[1-9][0-9]{5}$').hasMatch(pin)) return null;
  final p = int.parse(pin.substring(0, 2));
  return switch (p) {
    11 => 'Delhi',
    12 || 13 => 'Haryana',
    14 || 15 || 16 => 'Punjab',
    17 => 'Himachal Pradesh',
    18 || 19 => 'Jammu & Kashmir',
    >= 20 && <= 28 => 'Uttar Pradesh',
    >= 30 && <= 34 => 'Rajasthan',
    >= 36 && <= 39 => 'Gujarat',
    >= 40 && <= 44 => 'Maharashtra',
    >= 45 && <= 48 => 'Madhya Pradesh',
    49 => 'Chhattisgarh',
    50 => 'Telangana',
    >= 51 && <= 53 => 'Andhra Pradesh',
    >= 56 && <= 59 => 'Karnataka',
    >= 60 && <= 64 => 'Tamil Nadu',
    >= 67 && <= 69 => 'Kerala',
    >= 70 && <= 74 => 'West Bengal',
    >= 75 && <= 77 => 'Odisha',
    78 => 'Assam',
    79 => 'North East',
    80 || 81 || 82 || 84 || 85 => 'Bihar',
    83 => 'Jharkhand',
    _ => null,
  };
}

// ── Subscription ─────────────────────────────────────────────────────────

class PlanFeature {
  const PlanFeature(this.label, this.value);
  final String label;
  final String value;
}

class Addon {
  const Addon({
    required this.id,
    required this.name,
    required this.description,
    required this.cost,
    required this.cycle,
    required this.type,
    this.features = const [],
  });

  final int id;
  final String name;
  final String description;
  final int cost;

  /// '/ mo', '/ yr' or 'One Time'.
  final String cycle;
  final String type;
  final List<PlanFeature> features;
}

class Subscription {
  const Subscription({
    required this.plan,
    required this.cost,
    required this.cycle,
    required this.status,
    required this.start,
    required this.expiry,
    required this.features,
    required this.addons,
  });

  final String plan;
  final int cost;
  final String cycle;
  final String status;
  final DateTime start;
  final DateTime expiry;
  final List<PlanFeature> features;
  final List<Addon> addons;

  int get daysLeft => expiry.difference(DateTime.now()).inDays;
}

// ── Attendance ───────────────────────────────────────────────────────────

enum DayStatus {
  present('Present'),
  partial('Partial'),
  onLeave('On Leave'),
  absent('Absent');

  const DayStatus(this.label);
  final String label;
}

class AttendanceDay {
  const AttendanceDay({
    required this.status,
    this.checkIn,
    this.checkOut,
    this.checkInAt,
    this.checkOutAt,
    this.recordId,
  });
  final DayStatus status;

  /// The server's attendance row id (needed to check out).
  final int? recordId;
  final DateTime? checkIn;
  final DateTime? checkOut;

  /// Where the check-in / check-out happened (captured in the app).
  final GeoFix? checkInAt;
  final GeoFix? checkOutAt;
}

enum LeaveStatus { pending, approved, rejected, revoked }

class LeaveRequest {
  const LeaveRequest({
    required this.id,
    required this.start,
    required this.end,
    required this.allDay,
    required this.reason,
    required this.status,
  });

  final int id;

  /// Date (and time when not [allDay]).
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String reason;
  final LeaveStatus status;

  bool get multipleDays => !_sameDay(start, end);

  /// Still counts on the calendar (not rejected or revoked).
  bool get live =>
      status == LeaveStatus.pending || status == LeaveStatus.approved;

  bool covers(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    return !d.isBefore(s) && !d.isAfter(e);
  }

  LeaveRequest copyWith({LeaveStatus? status}) => LeaveRequest(
    id: id,
    start: start,
    end: end,
    allDay: allDay,
    reason: reason,
    status: status ?? this.status,
  );
}

class TeamMember {
  const TeamMember(this.id, this.name, this.role, this.status);
  final int id;
  final String name;
  final String role;
  final DayStatus status;
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

// ── State ────────────────────────────────────────────────────────────────

enum TaxStep { splash, list }

class SettingsState {
  const SettingsState({
    required this.userRole,
    required this.permissions,
    required this.roles,
    this.roleQuery = '',
    required this.taxStep,
    required this.entities,
    this.maxEntities = 2,
    required this.subscription,
    required this.month,
    required this.days,
    required this.leaves,
    required this.team,
    this.teamQuery = '',
  });

  /// Role of the signed-in user in this workspace.
  final String userRole;
  final List<Permission> permissions;
  final List<Role> roles;
  final String roleQuery;
  final TaxStep taxStep;
  final List<BillingEntity> entities;

  /// 2 with the plan's taxation support, else 1.
  final int maxEntities;
  final Subscription subscription;

  /// First day of the month shown in the attendance calendar.
  final DateTime month;
  final Map<DateTime, AttendanceDay> days;
  final List<LeaveRequest> leaves;
  final List<TeamMember> team;
  final String teamQuery;

  bool get isOwner => userRole == 'Owner';

  Map<String, List<Permission>> get permissionGroups {
    final g = <String, List<Permission>>{};
    for (final p in permissions) {
      (g[p.group] ??= []).add(p);
    }
    return g;
  }

  List<Role> get visibleRoles {
    final q = roleQuery.trim().toLowerCase();
    return q.isEmpty
        ? roles
        : roles.where((r) => r.name.toLowerCase().contains(q)).toList();
  }

  Role? roleById(int id) => roles.where((r) => r.id == id).firstOrNull;

  BillingEntity? entityById(int id) =>
      entities.where((e) => e.id == id).firstOrNull;

  AttendanceDay? today() => days[dateOnly(DateTime.now())];

  List<LeaveRequest> leavesOn(DateTime day) =>
      leaves.where((l) => l.covers(day)).toList();

  /// Present / absent / partial / on-leave counts for [month].
  Map<DayStatus, int> get monthStats {
    final out = {for (final s in DayStatus.values) s: 0};
    days.forEach((d, a) {
      if (d.year == month.year && d.month == month.month) {
        out[a.status] = out[a.status]! + 1;
      }
    });
    return out;
  }

  List<TeamMember> get visibleTeam {
    final q = teamQuery.trim().toLowerCase();
    return q.isEmpty
        ? team
        : team.where((m) => m.name.toLowerCase().contains(q)).toList();
  }

  SettingsState copyWith({
    String? userRole,
    List<Role>? roles,
    String? roleQuery,
    TaxStep? taxStep,
    List<BillingEntity>? entities,
    DateTime? month,
    Map<DateTime, AttendanceDay>? days,
    List<LeaveRequest>? leaves,
    String? teamQuery,
  }) => SettingsState(
    userRole: userRole ?? this.userRole,
    permissions: permissions,
    roles: roles ?? this.roles,
    roleQuery: roleQuery ?? this.roleQuery,
    taxStep: taxStep ?? this.taxStep,
    entities: entities ?? this.entities,
    maxEntities: maxEntities,
    subscription: subscription,
    month: month ?? this.month,
    days: days ?? this.days,
    leaves: leaves ?? this.leaves,
    team: team,
    teamQuery: teamQuery ?? this.teamQuery,
  );
}

class SettingsStore extends Notifier<SettingsState> {
  int _nextId = 9000;
  int newId() => _nextId++;

  @override
  SettingsState build() {
    // A workspace switch starts over with that workspace's attendance.
    ref.watch(authStore.select((s) => s.user?.workspaceId));
    if (ref.watch(attendanceApiProvider) != null) {
      Future.microtask(loadToday);
    }
    return _mock();
  }

  /// Today's check-in / check-out from the server.
  Future<void> loadToday() async {
    final api = ref.read(attendanceApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    if (api == null || ws == null) return;
    try {
      final r = await api.today(ws);
      if (ref.mounted) syncToday(r);
    } on ApiException {
      // Keep what is shown; the next open tries again.
    }
  }

  /// Puts the server's record in today's slot. [at] is where this phone
  /// just checked in or out (the server doesn't store it); places
  /// already captured today are kept.
  void syncToday(AttendanceRecord? r, {GeoFix? at}) {
    final d = dateOnly(DateTime.now());
    final days = {...state.days};
    final cur = days[d];
    if (r == null || r.checkIn == null) {
      days.remove(d);
    } else {
      final out = r.checkOut != null;
      days[d] = AttendanceDay(
        status: out ? DayStatus.present : DayStatus.partial,
        checkIn: r.checkIn,
        checkOut: r.checkOut,
        checkInAt: !out && at != null ? at : cur?.checkInAt,
        checkOutAt: out ? (at ?? cur?.checkOutAt) : null,
        recordId: r.id,
      );
    }
    state = state.copyWith(days: days);
  }

  // Roles (`rolesApi`).
  void setRoleQuery(String q) => state = state.copyWith(roleQuery: q);

  /// `updateRolePermissions`.
  void saveRolePermissions(int roleId, Set<int> ids) => state = state.copyWith(
    roles: [
      for (final r in state.roles)
        r.id == roleId ? r.copyWith(permissionIds: {...ids}) : r,
    ],
  );

  /// `createRole` (the web's "Request Custom Role").
  int createRole(String name, Set<int> ids) {
    final id = newId();
    state = state.copyWith(
      roles: [
        ...state.roles,
        Role(id: id, name: name.trim(), permissionIds: {...ids}),
      ],
    );
    return id;
  }

  // Tax accounts (`fetchTaxSetup` / `saveTaxSetup`).
  void startTaxSetup() => state = state.copyWith(taxStep: TaxStep.list);

  /// Adds or replaces [e]; new sources become saved (locked) like the web
  /// does after a save.
  void saveEntity(BillingEntity e) {
    final saved = e.copyWith(
      sources: [for (final s in e.sources) s.copyWith(saved: true)],
    );
    final exists = state.entities.any((x) => x.id == e.id);
    state = state.copyWith(
      taxStep: TaxStep.list,
      entities: exists
          ? [for (final x in state.entities) x.id == e.id ? saved : x]
          : [...state.entities, saved],
    );
  }

  void toggleEntityActive(int id) => state = state.copyWith(
    entities: [
      for (final e in state.entities)
        e.id == id ? e.copyWith(active: !e.active) : e,
    ],
  );

  // Attendance (`/attendance`, `/leave-requests`).
  void shiftMonth(int by) => state = state.copyWith(
    month: DateTime(state.month.year, state.month.month + by),
  );

  /// `POST /attendance/check-in`, with where it happened.
  void checkIn(GeoFix at) {
    final now = DateTime.now();
    state = state.copyWith(
      days: {
        ...state.days,
        dateOnly(now): AttendanceDay(
          status: DayStatus.partial,
          checkIn: now,
          checkInAt: at,
        ),
      },
    );
  }

  /// `POST /attendance/check-out`, with where it happened.
  void checkOut(GeoFix at) {
    final now = DateTime.now();
    final d = dateOnly(now);
    final cur = state.days[d];
    state = state.copyWith(
      days: {
        ...state.days,
        d: AttendanceDay(
          status: DayStatus.present,
          checkIn: cur?.checkIn ?? now,
          checkInAt: cur?.checkInAt,
          checkOut: now,
          checkOutAt: at,
        ),
      },
    );
  }

  /// Undo today's check-out (checked out by mistake): the day carries on
  /// from the original check-in time and place.
  void resumeDay() {
    final d = dateOnly(DateTime.now());
    final cur = state.days[d];
    if (cur?.checkIn == null || cur?.checkOut == null) return;
    state = state.copyWith(
      days: {
        ...state.days,
        d: AttendanceDay(
          status: DayStatus.partial,
          checkIn: cur!.checkIn,
          checkInAt: cur.checkInAt,
        ),
      },
    );
  }

  void requestLeave({
    required DateTime start,
    required DateTime end,
    required bool allDay,
    required String reason,
  }) => state = state.copyWith(
    leaves: [
      ...state.leaves,
      LeaveRequest(
        id: newId(),
        start: start,
        end: end.isBefore(start) ? start : end,
        allDay: allDay,
        reason: reason.trim(),
        status: LeaveStatus.pending,
      ),
    ],
  );

  void revokeLeave(int id) => setLeaveStatus(id, LeaveStatus.revoked);

  /// Owner approves or rejects from Leave(s) History
  /// (`PATCH /leave-requests/:id`).
  void setLeaveStatus(int id, LeaveStatus status) => state = state.copyWith(
    leaves: [
      for (final l in state.leaves) l.id == id ? l.copyWith(status: status) : l,
    ],
  );

  void setTeamQuery(String q) => state = state.copyWith(teamQuery: q);

  /// Owner sees the team table; staff see their own month. Lets the app
  /// show both until roles come from the API.
  void setUserRole(String role) => state = state.copyWith(userRole: role);
}

final settingsStore = NotifierProvider<SettingsStore, SettingsState>(
  SettingsStore.new,
);

// ── Mock data ────────────────────────────────────────────────────────────

const _permissionNames = <String, List<String>>{
  'Dashboard': ['View dashboard', 'View client metrics'],
  'Calendar': ['Create appointments', 'Create enquiries from calendar'],
  'Appointments': [
    'View SOAP notes',
    'View prescriptions',
    'Edit prescriptions',
    'View vaccinations',
    'Edit vaccinations',
    'View deworming',
    'Edit deworming',
  ],
  'Clients': [
    'Create clients',
    'Delete clients',
    'Create client groups',
    'View pet profiles',
    'View documents',
    'View receipts',
    'Edit receipts',
  ],
  'Checkout': [
    'Manage services',
    'Edit services',
    'Manage products',
    'Edit discounts',
    'Edit due amounts',
    'Edit comments',
  ],
  'Invoices': [
    'View invoices',
    'Create invoices',
    'Edit invoices',
    'Delete invoices',
  ],
  'Inventory': [
    'View stock',
    'Manage products',
    'View suppliers',
    'View categories',
    'Create categories',
    'Edit categories',
    'Delete items',
    'Export inventory',
  ],
  'Services & Plans': [
    'Create services',
    'Delete services',
    'Manage service categories',
    'View treatment plans',
    'Create treatment plans',
    'Edit treatment plans',
  ],
  'Labs': [
    'View lab tests',
    'Create lab requests',
    'View lab reports',
    'View lab pricing',
  ],
  'Reports': [
    'Sales reports',
    'Financial reports',
    'Clinical reports',
    'Service reports',
    'Enquiry reports',
  ],
  'Enquiries': ['View enquiries', 'Create enquiries', 'View enquiry status'],
  'FurrCrew': ['View clinic profile', 'Edit clinic profile', 'View payouts'],
  'Staff': ['View staff permissions', 'Deactivate staff'],
  'Settings': [
    'View settings',
    'View account',
    'Manage account',
    'View roles',
    'Manage roles',
    'View tax rates',
    'View subscription',
    'Manage FurrCrew settings',
  ],
};

SettingsState _mock() {
  var id = 1;
  final permissions = [
    for (final e in _permissionNames.entries)
      for (final n in e.value) Permission(id++, e.key, n),
  ];
  Set<int> groups(List<String> names) => {
    for (final p in permissions)
      if (names.contains(p.group)) p.id,
  };
  Set<int> named(List<String> names) => {
    for (final p in permissions)
      if (names.contains(p.name)) p.id,
  };

  final now = DateTime.now();
  final month = DateTime(now.year, now.month);
  final days = <DateTime, AttendanceDay>{};
  for (var d = 1; d < now.day; d++) {
    final day = DateTime(now.year, now.month, d);
    if (day.weekday == DateTime.sunday) continue;
    final status = d % 9 == 0
        ? DayStatus.partial
        : d % 13 == 0
        ? DayStatus.absent
        : DayStatus.present;
    if (status == DayStatus.absent) {
      days[day] = const AttendanceDay(status: DayStatus.absent);
      continue;
    }
    days[day] = AttendanceDay(
      status: status,
      checkIn: day.add(Duration(hours: 9, minutes: 2 + d % 25)),
      checkOut: status == DayStatus.present
          ? day.add(Duration(hours: 18, minutes: 5 + d % 40))
          : day.add(const Duration(hours: 13, minutes: 30)),
    );
  }

  return SettingsState(
    userRole: 'Owner',
    permissions: permissions,
    roles: [
      Role(
        id: 1,
        name: 'Owner',
        permissionIds: {for (final p in permissions) p.id},
        staff: const ['Dr. Meera Rao'],
        owner: true,
      ),
      Role(
        id: 2,
        name: 'Admin',
        permissionIds: groups([
          'Dashboard',
          'Calendar',
          'Clients',
          'Checkout',
          'Invoices',
          'Inventory',
          'Reports',
          'Enquiries',
          'Staff',
        ]),
        staff: const ['Rahul Verma'],
      ),
      Role(
        id: 3,
        name: 'Veterinarian',
        permissionIds: {
          ...groups(['Calendar', 'Appointments', 'Labs']),
          ...named(['View pet profiles', 'View documents', 'View dashboard']),
        },
        staff: const ['Dr. Arjun Nair', 'Dr. Kavya Iyer'],
      ),
      Role(
        id: 4,
        name: 'Receptionist',
        permissionIds: {
          ...groups(['Calendar', 'Enquiries']),
          ...named([
            'Create clients',
            'View pet profiles',
            'Manage services',
            'View invoices',
            'Create invoices',
          ]),
        },
        staff: const ['Sneha Patil', 'Imran Khan'],
      ),
      Role(
        id: 5,
        name: 'Groomer',
        permissionIds: named([
          'Create appointments',
          'View pet profiles',
          'Manage services',
        ]),
        staff: const ['Pooja Desai'],
      ),
    ],
    taxStep: TaxStep.list,
    entities: const [
      BillingEntity(
        id: 1,
        tag: 'Clinic',
        legalName: 'Happy Paws Veterinary Services LLP',
        tradeName: 'Happy Paws Vet Clinic',
        pan: 'AAKFH1234C',
        gstin: '29AAKFH1234C1Z5',
        pinCode: '560038',
        state: 'Karnataka',
        address: '12, 100 Feet Road, Indiranagar, Bengaluru',
        invoicePrefix: 'HP-',
        holder: 'Happy Paws Veterinary Services LLP',
        bankName: 'HDFC Bank',
        accountNumber: '50100234567891',
        ifsc: 'HDFC0001234',
        sources: [
          PaymentSource(
            id: 1,
            type: SourceType.upi,
            nickname: 'HDFC QR – Front desk',
            details: {'upiId': 'happypaws@hdfcbank'},
            saved: true,
          ),
          PaymentSource(
            id: 2,
            type: SourceType.card,
            nickname: 'Pine Labs POS',
            details: {'terminalOrMid': 'PL-882190'},
            saved: true,
          ),
          PaymentSource(
            id: 3,
            type: SourceType.cash,
            nickname: 'Reception drawer',
            saved: true,
          ),
        ],
      ),
    ],
    subscription: Subscription(
      plan: 'Growth Plan',
      cost: 2999,
      cycle: '/ month',
      status: 'ACTIVE',
      start: DateTime(now.year, now.month - 3, 12),
      expiry: DateTime(now.year, now.month + 9, 12),
      features: const [
        PlanFeature('Clinic branches', '1'),
        PlanFeature('Staff members', '10'),
        PlanFeature('Appointments', 'Unlimited'),
        PlanFeature('Inventory management', 'Advanced'),
        PlanFeature('IPD management', 'Yes'),
        PlanFeature('Taxation support', 'Yes'),
        PlanFeature('Partner role management', 'Advanced'),
        PlanFeature('SMS credits', '500 / month'),
        PlanFeature('FurrCrew listing', 'Yes'),
        PlanFeature('Lab integrations', 'Yes'),
      ],
      addons: const [
        Addon(
          id: 1,
          name: 'Extra Staff Seats',
          description: '5 more staff logins for your workspace.',
          cost: 499,
          cycle: '/ mo',
          type: 'SEATS',
          features: [PlanFeature('Staff members', '+5')],
        ),
        Addon(
          id: 2,
          name: 'WhatsApp Reminders',
          description: 'Automated vaccine and visit reminders on WhatsApp.',
          cost: 299,
          cycle: '/ mo',
          type: 'MESSAGING',
          features: [
            PlanFeature('WhatsApp messages', '1,000 / month'),
            PlanFeature('Reminder templates', 'Yes'),
          ],
        ),
      ],
    ),
    month: month,
    days: days,
    leaves: [
      LeaveRequest(
        id: 1,
        start: DateTime(now.year, now.month, 1).add(const Duration(days: 4)),
        end: DateTime(now.year, now.month, 1).add(const Duration(days: 5)),
        allDay: true,
        reason: 'Family function',
        status: LeaveStatus.approved,
      ),
      LeaveRequest(
        id: 2,
        start: dateOnly(now).add(const Duration(days: 6)),
        end: dateOnly(now).add(const Duration(days: 6)),
        allDay: true,
        reason: 'Vet conference',
        status: LeaveStatus.pending,
      ),
    ],
    team: const [
      TeamMember(1, 'Dr. Meera Rao', 'Owner', DayStatus.present),
      TeamMember(2, 'Rahul Verma', 'Admin', DayStatus.present),
      TeamMember(3, 'Dr. Arjun Nair', 'Veterinarian', DayStatus.partial),
      TeamMember(4, 'Dr. Kavya Iyer', 'Veterinarian', DayStatus.onLeave),
      TeamMember(5, 'Sneha Patil', 'Receptionist', DayStatus.present),
      TeamMember(6, 'Imran Khan', 'Receptionist', DayStatus.absent),
      TeamMember(7, 'Pooja Desai', 'Groomer', DayStatus.present),
    ],
  );
}
