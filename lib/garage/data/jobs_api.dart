import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_config.dart';
import 'garage_api.dart';
import 'garage_data.dart';
import 'garage_models.dart';

/// Time in the current stage: "Just now", "30 min", "2 h", "1 day", as the
/// board shows it.
String inStageLabel(String? iso, {DateTime? now}) {
  final at = iso == null ? null : DateTime.tryParse(iso);
  if (at == null) return '';
  final min = (now ?? DateTime.now()).difference(at).inMinutes;
  if (min < 1) return 'Just now';
  if (min < 60) return '$min min';
  final h = min ~/ 60;
  if (h < 24) return '$h h';
  final d = h ~/ 24;
  return '$d day${d == 1 ? '' : 's'}';
}

/// A job card from the API (JobCardOut) as a board card. Its id is the job
/// number, which the API also takes, as on the web.
WorkshopJob jobFromApi(Map<String, dynamic> j) => WorkshopJob(
  id: j['number'] as String,
  jobNo: j['number'] as String,
  vehicle: j['vehicle'] as String? ?? '',
  plate: j['plate'] as String? ?? '',
  customer: j['customer'] as String? ?? '',
  service: j['service'] as String? ?? '',
  inStage: inStageLabel(j['stage_entered_at'] as String?),
  manager: j['manager'] as String?,
  mechanic: j['mechanic'] as String?,
  urgent: j['urgent'] as bool? ?? false,
  note: j['note'] as String?,
);

/// "Today, 9:15 AM", "Yesterday" or "12 Dec", as the list dates rows.
String createdLabel(String? iso, {DateTime? now}) {
  final at = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
  if (at == null) return '';
  final today = now ?? DateTime.now();
  bool same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  if (same(at, today)) return 'Today, ${DateFormat('h:mm a').format(at)}';
  if (same(at, today.subtract(const Duration(days: 1)))) return 'Yesterday';
  return DateFormat('d MMM').format(at);
}

/// A job card from the API as a row on Job Cards (which calls Waiting For
/// Parts "waiting").
JobCard jobCardFromApi(Map<String, dynamic> j) => JobCard(
  id: j['number'] as String,
  vehicle: j['vehicle'] as String? ?? '',
  plate: j['plate'] as String? ?? '',
  customer: j['customer'] as String? ?? '',
  service: j['service'] as String? ?? '',
  manager: (j['manager'] as String?) ?? 'Unassigned',
  estimatedCost: formatInr((j['estimated_cost'] as num?) ?? 0),
  createdAt: createdLabel(j['created_at'] as String?),
  priority: JobPriority.values.asNameMap()[j['priority']] ?? JobPriority.medium,
  status: JobCardStatus.fromStage(
    stageById(j['status'] as String?) ?? JobStage.received,
  ),
);

JobStage? stageById(String? id) {
  for (final s in JobStage.values) {
    if (s.id == id) return s;
  }
  return null;
}

/// `GET /job-cards/board` as the store's board.
Map<JobStage, List<WorkshopJob>> boardFromApi(Object? json) {
  final out = {for (final s in JobStage.values) s: <WorkshopJob>[]};
  final stages = json is Map ? json['stages'] : null;
  if (stages is List) {
    for (final s in stages.whereType<Map>()) {
      final stage = stageById(s['id'] as String?);
      if (stage == null) continue;
      out[stage] = [
        for (final j in (s['jobs'] as List? ?? const []).whereType<Map>())
          jobFromApi(Map<String, dynamic>.from(j)),
      ];
    }
  }
  return out;
}

/// The Today numbers from `GET /dashboard/today`. Money is null for
/// mechanics.
class TodayNumbers {
  const TodayNumbers({
    required this.inWorkshop,
    required this.ready,
    required this.reminders,
    required this.remindersThisWeek,
    this.collected,
    this.collectedYesterday,
    this.unpaidInvoices,
    this.unpaidAmount,
  });

  factory TodayNumbers.fromJson(Object? json) {
    final j = json is Map ? json : const {};
    double? money(String k) => (j[k] as num?)?.toDouble();
    final stages = (j['stages'] as List? ?? const []).whereType<Map>();
    return TodayNumbers(
      inWorkshop: (j['in_workshop'] as num?)?.toInt() ?? 0,
      ready:
          (stages.where((s) => s['id'] == 'ready').firstOrNull?['count']
                  as num?)
              ?.toInt() ??
          0,
      reminders: (j['service_reminders'] as num?)?.toInt() ?? 0,
      remindersThisWeek: (j['reminders_this_week'] as num?)?.toInt() ?? 0,
      collected: money('collected_today'),
      collectedYesterday: money('collected_yesterday'),
      unpaidInvoices: (j['unpaid_invoices'] as num?)?.toInt(),
      unpaidAmount: money('unpaid_amount'),
    );
  }

  final int inWorkshop;
  final int ready;
  final int reminders;
  final int remindersThisWeek;
  final double? collected;
  final double? collectedYesterday;
  final int? unpaidInvoices;
  final double? unpaidAmount;

  /// Change on yesterday, in percent (one decimal); null when nothing was
  /// collected yesterday.
  double? get growth {
    final y = collectedYesterday ?? 0;
    if (y <= 0) return null;
    return (((collected ?? 0) - y) / y * 1000).round() / 10;
  }
}

/// Today's numbers from the server; null on sample data (the screen shows
/// its sample figures).
final todayNumbersProvider = FutureProvider<TodayNumbers?>(
  (ref) => garageRead(
    ref,
    read: (api) => api.get(GarageEndpoints.today, TodayNumbers.fromJson),
    sample: () => null,
  ),
);
