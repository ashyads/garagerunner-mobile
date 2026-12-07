import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/auth_store.dart';
import '../calendar/calendar_store.dart';
import 'appointments_api.dart';

class AppointmentDetailState {
  const AppointmentDetailState({
    this.detail,
    this.loading = false,
    this.error,
    this.busy,
    this.notes = '',
  });

  final AppointmentDetail? detail;
  final bool loading;

  /// Why the last load failed.
  final String? error;

  /// The action running now ("checkIn", "notes", ...), to show progress.
  final String? busy;

  /// The notes field as typed (200 characters at most).
  final String notes;

  AppointmentDetailState copyWith({
    AppointmentDetail? detail,
    bool? loading,
    String? Function()? error,
    String? Function()? busy,
    String? notes,
  }) => AppointmentDetailState(
    detail: detail ?? this.detail,
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
    busy: busy == null ? this.busy : busy(),
    notes: notes ?? this.notes,
  );
}

/// One appointment, by calendar event id, straight from the API (the web's
/// `BookingDetailsDrawer`). Actions return an error message, or null.
class AppointmentDetailStore extends Notifier<AppointmentDetailState> {
  AppointmentDetailStore(this.eventId);
  final int eventId;

  AppointmentsApi? get _api => ref.read(appointmentsApiProvider);
  String? get _ws => ref.read(authStore).user?.workspaceId;

  @override
  AppointmentDetailState build() {
    Future.microtask(load);
    return const AppointmentDetailState(loading: true);
  }

  Future<void> load() async {
    final api = _api, ws = _ws;
    if (api == null || ws == null) {
      state = state.copyWith(
        loading: false,
        error: () => 'Connect to the internet to see this appointment.',
      );
      return;
    }
    state = state.copyWith(loading: true, error: () => null);
    try {
      final d = await api.detail(ws, eventId);
      if (!ref.mounted) return;
      state = state.copyWith(detail: d, loading: false, notes: d.notes);
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loading: false, error: () => e.message);
    }
  }

  void setNotes(String v) =>
      state = state.copyWith(notes: v.length > 200 ? v.substring(0, 200) : v);

  Future<String?> checkIn() => _status('checkIn', 'CheckedIn');

  Future<String?> cancel() =>
      _status('cancel', 'Cancelled', notes: 'Appointment cancelled by user');

  Future<String?> noShow() => _status('noShow', 'NotVisited');

  /// Moves the appointment to [to] (the web's `RescheduleConfirmation`).
  Future<String?> reschedule(DateTime to) {
    final h = to.hour % 12 == 0 ? 12 : to.hour % 12;
    final time =
        '$h:${to.minute.toString().padLeft(2, '0')} ${to.hour < 12 ? 'AM' : 'PM'}';
    return _status(
      'reschedule',
      'Rescheduled',
      notes: 'Rescheduled to ${to.day}/${to.month}/${to.year} at $time',
      startDate: to,
    );
  }

  Future<String?> undoCheckIn() =>
      _run('undo', (api, ws, id) => api.undoCheckIn(ws, id));

  Future<String?> reopenVisit() =>
      _run('reopen', (api, ws, id) => api.reopenVisit(ws, id));

  Future<String?> saveNotes() =>
      _run('notes', (api, ws, id) => api.saveNotes(ws, id, state.notes.trim()));

  Future<String?> _status(
    String key,
    String status, {
    String? notes,
    DateTime? startDate,
  }) => _run(
    key,
    (api, ws, id) =>
        api.setStatus(ws, id, status, notes: notes, startDate: startDate),
  );

  Future<String?> _run(
    String key,
    Future<void> Function(AppointmentsApi api, String ws, int id) call,
  ) async {
    final api = _api, ws = _ws, d = state.detail;
    if (api == null || ws == null || d == null) {
      return 'You are offline. Try again when connected.';
    }
    if (state.busy != null) return null;
    state = state.copyWith(busy: () => key);
    try {
      await call(api, ws, d.appointmentId);
      if (!ref.mounted) return null;
      state = state.copyWith(busy: () => null);
      await load();
      // The calendar and Home show the new status too.
      ref.read(calendarStore.notifier).refresh();
      return null;
    } on ApiException catch (e) {
      if (ref.mounted) state = state.copyWith(busy: () => null);
      return e.message;
    }
  }
}

final appointmentDetailStore = NotifierProvider.autoDispose
    .family<AppointmentDetailStore, AppointmentDetailState, int>(
      AppointmentDetailStore.new,
    );

/// Checks a calendar booking in through the API (event → appointment id →
/// `PUT /appointments/{id}/status`), then refreshes the calendar. Offline
/// (tests) it only flips the local status. Returns an error, or null.
Future<String?> checkInBooking(WidgetRef ref, int eventId) async {
  final api = ref.read(appointmentsApiProvider);
  final ws = ref.read(authStore).user?.workspaceId;
  final calendar = ref.read(calendarStore.notifier);
  if (api == null || ws == null) {
    calendar.setStatus(eventId, BookingStatus.checkedIn);
    return null;
  }
  try {
    final d = await api.detail(ws, eventId);
    await api.setStatus(ws, d.appointmentId, 'CheckedIn');
    calendar.setStatus(eventId, BookingStatus.checkedIn);
    await calendar.refresh();
    return null;
  } on ApiException catch (e) {
    return e.message;
  }
}
