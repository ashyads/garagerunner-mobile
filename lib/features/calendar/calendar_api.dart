import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_config.dart';
import '../../core/api/api_client.dart';
import '../../core/api/api_time.dart';
import 'calendar_store.dart';
import '../../core/names.dart';

/// Calendar endpoints used by the web dashboard (`CalendarSimple.tsx`,
/// `useCalendarEventsStore.ts`, `membersApi.ts`, `notificationsApi.ts`).
class CalendarApi {
  const CalendarApi(this._api);

  final ApiClient _api;

  /// Appointments starting in [from, to), local days. The API takes and
  /// returns UTC.
  Future<List<Booking>> events(
    String workspaceId,
    DateTime from,
    DateTime to,
  ) async {
    final res = await _api.get(
      Endpoints.events(workspaceId),
      query: {
        'startDate': _utc(from),
        'endDate': _utc(to),
        'page': 0,
        'size': 500,
      },
    );
    return [for (final e in _list(res)) ?bookingFromJson(e)];
  }

  Future<List<StaffMember>> members(String workspaceId) async {
    final res = await _api.get(Endpoints.members(workspaceId));
    return [
      for (final m in _list(res))
        if (int.tryParse('${m['id']}') case final id?)
          StaffMember(id, titleName('${m['name'] ?? ''}')),
    ];
  }

  Future<int> notificationCount(String workspaceId) async {
    final res = await _api.get(Endpoints.notificationsCount(workspaceId));
    final data = res is Map ? res['data'] : null;
    return data is num ? data.toInt() : 0;
  }

  /// Saves the calendar settings (`updateViewMeta`). The server colours
  /// `/events` cards by [CalendarPrefs.colorMode] from then on.
  Future<void> saveViewMeta(CalendarPrefs p) =>
      _api.post(Endpoints.viewMeta, data: p.toJson());

  /// "2026-12-06T18:30:00", as the web sends it.
  static String _utc(DateTime local) =>
      local.toUtc().toIso8601String().split('.').first;

  static List<Map<String, dynamic>> _list(Object? res) {
    final data = res is Map ? res['data'] : null;
    return [
      for (final e in (data is List ? data : const []))
        if (e is Map) Map<String, dynamic>.from(e),
    ];
  }
}

/// One `/events` row as a [Booking]; null when it has no usable time.
Booking? bookingFromJson(Map<String, dynamic> e) {
  final start = parseApiTime(e['startDate']);
  if (start == null) return null;
  final end = parseApiTime(e['endDate']);
  final pet = e['pet'] is Map ? e['pet'] as Map : const {};
  final customer = e['customer'] is Map ? e['customer'] as Map : const {};
  final services = e['services'] is List ? e['services'] as List : const [];
  final total = e['invoiceTotal'] ?? e['calculatedTotal'];
  return Booking(
    id:
        int.tryParse('${e['eventId'] ?? e['id']}') ??
        start.millisecondsSinceEpoch,
    start: start,
    durationMin: end == null
        ? 30
        : end.difference(start).inMinutes.clamp(5, 24 * 60),
    petName: titleName('${pet['name'] ?? ''}'),
    petBreed: titleName('${pet['breed'] ?? ''}'),
    clientName: titleName('${customer['name'] ?? ''}'),
    service: services.map((s) => titleName('$s')).join(', '),
    staffId: int.tryParse('${e['memberId'] ?? ''}') ?? 0,
    status: bookingStatusOf(e['status']),
    price: total is num ? total.round() : 0,
    cardColor: hexColor(e['cardColor'] ?? _eventMap(e)['cardColor']),
  );
}

Map _eventMap(Map<String, dynamic> e) =>
    e['event'] is Map ? e['event'] as Map : const {};

/// "#0072ED" / "#07E" → a colour; null when missing or not hex.
Color? hexColor(Object? v) {
  var h = '${v ?? ''}'.trim().replaceFirst('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  if (h.length != 6) return null;
  final n = int.tryParse(h, radix: 16);
  return n == null ? null : Color(0xFF000000 | n);
}

/// API status ("Booked", "CheckedIn", "NotVisited", ...) → [BookingStatus].
BookingStatus bookingStatusOf(Object? v) {
  final k = '${v ?? ''}'.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  return switch (k) {
    'confirmed' => BookingStatus.confirmed,
    'checkedin' => BookingStatus.checkedIn,
    'recordedvisit' => BookingStatus.recordedVisit,
    'completed' => BookingStatus.completed,
    'cancelled' || 'canceled' => BookingStatus.cancelled,
    'notvisited' || 'noshow' => BookingStatus.notVisited,
    'rescheduled' => BookingStatus.rescheduled,
    _ => BookingStatus.booked,
  };
}

/// Drops soft hyphens, including ones double-encoded as "Â­", which
/// some names on the server contain.
String cleanText(String s) => s.replaceAll('Â­', '').replaceAll('­', '').trim();

final calendarApiProvider = Provider<CalendarApi?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : CalendarApi(api);
});
