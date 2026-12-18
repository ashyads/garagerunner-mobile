import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_config.dart';
import '../../core/api/api_time.dart';
import '../../core/location/location_fix.dart';
import '../../garage/data/garage_api.dart';

/// Today's attendance on the server: when the day started and, once the
/// last session is closed, when it ended.
class AttendanceRecord {
  const AttendanceRecord({required this.id, this.checkIn, this.checkOut});

  /// From `GET /attendance/me` (a day of check-in sessions).
  factory AttendanceRecord.fromDay(Map<String, dynamic> j) {
    final sessions = [
      for (final s in (j['sessions'] as List?) ?? const [])
        if (s is Map) Map<String, dynamic>.from(s),
    ];
    if (sessions.isEmpty) return const AttendanceRecord(id: 0);
    final open = sessions.any((s) => s['out_at'] == null);
    return AttendanceRecord(
      id: sessions.length,
      checkIn: parseApiTime(sessions.first['in_at']),
      checkOut: open ? null : parseApiTime(sessions.last['out_at']),
    );
  }

  final int id;
  final DateTime? checkIn;
  final DateTime? checkOut;
}

/// Check-in / check-out for the person signed in, with where they are.
class AttendanceApi {
  const AttendanceApi(this._api);

  final GarageApi _api;

  static Map<String, dynamic> _body(GeoFix? at) => {
    'location': at == null
        ? null
        : {'lat': at.lat, 'lng': at.lng, 'accuracy': at.accuracy},
  };

  static AttendanceRecord _day(Object? json) => AttendanceRecord.fromDay(
    json is Map ? Map<String, dynamic>.from(json) : const {},
  );

  Future<AttendanceRecord?> today() async {
    final r = await _api.get(GarageEndpoints.attendanceMe, _day);
    return r.checkIn == null ? null : r;
  }

  Future<AttendanceRecord> checkIn(GeoFix? at) =>
      _api.post(GarageEndpoints.checkIn, _body(at), _day);

  Future<AttendanceRecord> checkOut(GeoFix? at) =>
      _api.post(GarageEndpoints.checkOut, _body(at), _day);
}

/// Null in a sample session, which keeps attendance on the phone.
final attendanceApiProvider = Provider<AttendanceApi?>((ref) {
  final api = ref.watch(garageApiProvider);
  return api == null ? null : AttendanceApi(api);
});
