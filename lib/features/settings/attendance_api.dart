import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_config.dart';
import '../../core/api/api_client.dart';
import '../../core/api/api_time.dart';

/// Today's attendance row on the server.
class AttendanceRecord {
  const AttendanceRecord({required this.id, this.checkIn, this.checkOut});

  factory AttendanceRecord.fromJson(Map<String, dynamic> j) => AttendanceRecord(
    id: int.tryParse('${j['id']}') ?? 0,
    checkIn: parseApiTime(j['checkIn']),
    checkOut: parseApiTime(j['checkOut']),
  );

  final int id;
  final DateTime? checkIn;
  final DateTime? checkOut;
}

/// Check-in / check-out, as the web header's `AttendanceQuickAction.tsx`.
class AttendanceApi {
  const AttendanceApi(this._api);

  final ApiClient _api;

  Future<AttendanceRecord?> today(String workspaceId) async {
    final day = apiDate(DateTime.now());
    final res = await _api.get(
      Endpoints.attendance(workspaceId),
      query: {'startDate': day, 'endDate': day},
    );
    final data = res is Map ? res['data'] : null;
    if (data is! Map) return null;
    final today = data['todayAttendance'];
    if (today is Map) {
      return AttendanceRecord.fromJson(Map<String, dynamic>.from(today));
    }
    for (final a in (data['attendances'] as List?) ?? const []) {
      if (a is Map && a['entryDate'] == day) {
        return AttendanceRecord.fromJson(Map<String, dynamic>.from(a));
      }
    }
    return null;
  }

  Future<void> checkIn(String workspaceId) => _api.post(
    Endpoints.attendanceCheckIn(workspaceId),
    data: {'checkIn': DateTime.now().toUtc().toIso8601String()},
  );

  Future<void> checkOut(String workspaceId, int recordId) => _api.post(
    Endpoints.attendanceCheckOut(workspaceId, recordId),
    data: {'checkOut': DateTime.now().toUtc().toIso8601String()},
  );
}

final attendanceApiProvider = Provider<AttendanceApi?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : AttendanceApi(api);
});
