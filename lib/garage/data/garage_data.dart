import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The GarageRunner dashboard's sample data (`garagerunner-dashboard/src/data`),
/// exported to `assets/data/garage_sample.json` by `tool/sample_data`.
///
/// The dashboard has no backend yet and runs on these records; the app shows
/// the same ones so both read alike. Swap this for API calls once the
/// GarageRunner backend serves them.
class GarageData {
  GarageData(this.raw)
    : garage = GarageProfile.fromJson(
        (raw['business'] as Map)['GARAGE'] as Map<String, dynamic>,
      ),
      jobs = {
        for (final stage in JobStage.values)
          stage: [
            for (final j
                in (((raw['workshop'] as Map)['JOBS'] as Map)[stage.id]
                        as List? ??
                    const []))
              WorkshopJob.fromJson(j as Map<String, dynamic>),
          ],
      };

  /// Every exported module, by file name (`customers`, `checkout`, ...).
  final Map<String, dynamic> raw;

  final GarageProfile garage;

  /// The Job Board's sample jobs, by stage (`JOBS` in `workshop.ts`).
  final Map<JobStage, List<WorkshopJob>> jobs;

  static const asset = 'assets/data/garage_sample.json';

  static GarageData parse(String json) =>
      GarageData(jsonDecode(json) as Map<String, dynamic>);

  static Future<GarageData> load() async =>
      parse(await rootBundle.loadString(asset));
}

/// Loaded in `main` before the first frame and overridden there.
final garageDataProvider = Provider<GarageData>(
  (_) => throw UnimplementedError('garageDataProvider is set in main'),
);

/// The workshop (`GARAGE` in `business.ts`).
class GarageProfile {
  const GarageProfile({
    required this.name,
    required this.phone,
    required this.email,
    required this.city,
  });

  factory GarageProfile.fromJson(Map<String, dynamic> j) => GarageProfile(
    name: j['name'] as String,
    phone: j['phone'] as String,
    email: j['email'] as String,
    city: ((j['address'] as Map?)?['city'] as String?) ?? '',
  );

  final String name;
  final String phone;
  final String email;
  final String city;
}

/// The signed-in person as the dashboard shows them (`ROLE_NAME` /
/// `ROLE_LABEL` in `config/navigation.ts`). Until GarageRunner sign-in is
/// wired up the app acts as the dashboard's demo owner.
class GarageUser {
  const GarageUser({required this.name, required this.role});

  final String name;
  final GarageRole role;

  /// Front desk and management see money (`canSeeMoney` on Today).
  bool get canSeeMoney => role != GarageRole.mechanic;
}

enum GarageRole {
  admin('Owner'),
  manager('Workshop manager'),
  mechanic('Mechanic'),
  receptionist('Service advisor');

  const GarageRole(this.label);
  final String label;
}

final garageUserProvider = Provider<GarageUser>(
  (_) => const GarageUser(name: 'Bhupinder Singh', role: GarageRole.admin),
);

// ── Workshop (workshop.ts) ─────────────────────────────────

enum JobStage {
  received('received', 'Checked In', 'Waiting for inspection'),
  inProgress('in-progress', 'In The Bay', 'Work under way'),
  estimateReady(
    'estimate-ready',
    'Estimate Ready',
    'Waiting for customer approval',
  ),
  waitingParts(
    'waiting-parts',
    'Waiting For Parts',
    'Approved, parts on order',
  ),
  ready('ready', 'Ready For Pickup', 'Customer to collect'),
  delivered('delivered', 'Delivered Today', 'Closed out');

  const JobStage(this.id, this.title, this.hint);

  final String id;
  final String title;
  final String hint;

  /// A job moves one stage at a time, plus Estimate Ready ↔ Ready For
  /// Pickup for a job that needs no parts (`canMove`).
  bool canMoveTo(JobStage to) {
    if (to == this) return false;
    if ((index - to.index).abs() <= 1) return true;
    return (this == estimateReady && to == ready) ||
        (this == ready && to == estimateReady);
  }
}

class WorkshopJob {
  const WorkshopJob({
    required this.id,
    required this.jobNo,
    required this.vehicle,
    required this.plate,
    required this.customer,
    required this.service,
    required this.inStage,
    this.manager,
    this.mechanic,
    this.urgent = false,
    this.note,
  });

  factory WorkshopJob.fromJson(Map<String, dynamic> j) => WorkshopJob(
    id: j['id'] as String,
    jobNo: j['jobNo'] as String,
    vehicle: j['vehicle'] as String,
    plate: j['plate'] as String,
    customer: j['customer'] as String,
    service: j['service'] as String,
    inStage: j['inStage'] as String,
    manager: j['manager'] as String?,
    mechanic: j['mechanic'] as String?,
    urgent: j['urgent'] as bool? ?? false,
    note: j['note'] as String?,
  );

  final String id;
  final String jobNo;
  final String vehicle;
  final String plate;
  final String customer;
  final String service;

  /// Time spent in the current stage ("30 min", "1 day", "Just now").
  final String inStage;

  /// Manager the car is assigned to; null is Unassigned.
  final String? manager;
  final String? mechanic;
  final bool urgent;

  /// Short note shown on the card, e.g. which part is awaited.
  final String? note;

  WorkshopJob copyWith({
    String? inStage,
    String? service,
    String? manager,
    bool clearManager = false,
    bool? urgent,
    String? note,
  }) => WorkshopJob(
    id: id,
    jobNo: jobNo,
    vehicle: vehicle,
    plate: plate,
    customer: customer,
    service: service ?? this.service,
    inStage: inStage ?? this.inStage,
    manager: clearManager ? null : (manager ?? this.manager),
    mechanic: mechanic,
    urgent: urgent ?? this.urgent,
    note: note ?? this.note,
  );
}

/// "MH12AB1234" or "MH-12-AB-1234" → "MH 12 AB 1234" (`formatPlate`).
String formatPlate(String raw) {
  final compact = raw.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  final m = RegExp(
    r'^([A-Z]{2})(\d{1,2})([A-Z]{0,3})(\d{1,4})$',
  ).firstMatch(compact);
  if (m == null) return raw.toUpperCase();
  return [
    m[1],
    m[2],
    m[3],
    m[4],
  ].where((p) => p != null && p.isNotEmpty).join(' ');
}
