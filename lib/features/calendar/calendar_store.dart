import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../auth/auth_store.dart';
import 'calendar_api.dart';

enum BookingStatus {
  booked('Booked', StatusColors.booked),
  confirmed('Confirmed', StatusColors.confirmed),
  checkedIn('Checked In', StatusColors.checkedIn),
  recordedVisit('Recorded Visit', StatusColors.recordedVisit),
  completed('Completed', StatusColors.completed),
  cancelled('Cancelled', StatusColors.cancelled),
  notVisited('Not Visited', StatusColors.notVisited),
  rescheduled('Rescheduled', StatusColors.rescheduled);

  const BookingStatus(this.label, this.colors);
  final String label;
  final StatusColors colors;

  /// Still to be seen (not finished, cancelled or missed).
  bool get open =>
      this == booked ||
      this == confirmed ||
      this == checkedIn ||
      this == recordedVisit ||
      this == rescheduled;

  /// The pet is at the clinic: checked in, or visit recorded and waiting
  /// for checkout.
  bool get inClinic => this == checkedIn || this == recordedVisit;
}

class StaffMember {
  const StaffMember(this.id, this.name);
  final int id;
  final String name;
}

class Booking {
  const Booking({
    required this.id,
    required this.start,
    required this.durationMin,
    required this.petName,
    required this.petBreed,
    required this.clientName,
    required this.service,
    required this.staffId,
    required this.status,
    required this.price,
    this.cardColor,
  });

  final int id;
  final DateTime start;
  final int durationMin;
  final String petName;
  final String petBreed;
  final String clientName;
  final String service;
  final int staffId;
  final BookingStatus status;
  final int price;

  /// Card colour the server picks for the user's Card Color setting
  /// (appointment, service or category colour); null falls back to the
  /// status tint.
  final Color? cardColor;

  Booking withStatus(BookingStatus s) => Booking(
    id: id,
    start: start,
    durationMin: durationMin,
    petName: petName,
    petBreed: petBreed,
    clientName: clientName,
    service: service,
    staffId: staffId,
    status: s,
    price: price,
    cardColor: cardColor,
  );

  DateTime get end => start.add(Duration(minutes: durationMin));
}

/// The web calendar shows a time grid or the booking list.
enum CalendarView { timeline, list }

/// Saved Calendar View (`CalendarViewMode`). On a phone Day and Week both
/// show the day timeline, as on the web's mobile layout.
enum CalendarViewMode {
  day('Day'),
  week('Week'),
  list('List');

  const CalendarViewMode(this.api);
  final String api;

  CalendarView get view =>
      this == list ? CalendarView.list : CalendarView.timeline;

  static CalendarViewMode of(Object? v) => values.firstWhere(
    (m) => m.api.toLowerCase() == '${v ?? ''}'.toLowerCase(),
    orElse: () => week,
  );
}

/// Card Color (`CalendarColorMode`); the server applies it to `/events`.
enum CalendarColorMode {
  booking('Booking', 'By Appointment Color'),
  service('Service', 'By Service'),
  category('Category', 'By Category');

  const CalendarColorMode(this.api, this.label);
  final String api;
  final String label;

  static CalendarColorMode of(Object? v) => values.firstWhere(
    (m) => m.api.toLowerCase() == '${v ?? ''}'.toLowerCase(),
    orElse: () => booking,
  );
}

/// Calendar settings (`UserViewMeta`), kept on the user as `viewMeta`.
class CalendarPrefs {
  const CalendarPrefs({
    this.slotDuration = 15,
    this.memberId,
    this.viewMode = CalendarViewMode.week,
    this.colorMode = CalendarColorMode.booking,
  });

  factory CalendarPrefs.fromJson(Object? j) {
    final m = j is Map ? j : const {};
    final slot = int.tryParse('${m['slotDuration'] ?? ''}');
    return CalendarPrefs(
      slotDuration: slotDurations.contains(slot) ? slot! : 15,
      memberId: int.tryParse('${m['memberId'] ?? ''}'),
      viewMode: CalendarViewMode.of(m['viewMode']),
      colorMode: CalendarColorMode.of(m['colorMode']),
    );
  }

  /// Calendar Slot Duration choices, in minutes.
  static const slotDurations = [15, 30, 60];

  final int slotDuration;

  /// null = All Staff.
  final int? memberId;
  final CalendarViewMode viewMode;
  final CalendarColorMode colorMode;

  Map<String, Object?> toJson() => {
    'slotDuration': slotDuration,
    'viewMode': viewMode.api,
    'memberId': memberId,
    'colorMode': colorMode.api,
  };
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

class CalendarState {
  const CalendarState({
    required this.selectedDate,
    required this.view,
    required this.staff,
    required this.bookings,
    required this.notificationCount,
    this.staffFilter,
    this.loading = false,
    this.error,
    this.canView = true,
    this.prefs = const CalendarPrefs(),
  });

  final DateTime selectedDate;
  final CalendarView view;
  final List<StaffMember> staff;
  final List<Booking> bookings;
  final int notificationCount;

  /// null = All Staff.
  final int? staffFilter;

  /// Fetching appointments for the shown week.
  final bool loading;

  /// Why the last fetch failed, shown above the day.
  final String? error;

  /// False without `calendar.view.all` / `calendar.view.assigned`.
  final bool canView;

  /// Saved Calendar Settings: slot size, card colour and the defaults.
  final CalendarPrefs prefs;

  bool get isToday => sameDay(selectedDate, DateTime.now());

  /// Monday of the selected date's week.
  DateTime get weekStart =>
      dateOnly(selectedDate).subtract(Duration(days: selectedDate.weekday - 1));

  List<DateTime> get weekDays => [
    for (var i = 0; i < 7; i++) weekStart.add(Duration(days: i)),
  ];

  Iterable<Booking> get _filtered => staffFilter == null
      ? bookings
      : bookings.where((b) => b.staffId == staffFilter);

  List<Booking> bookingsOn(DateTime day) =>
      _filtered.where((b) => sameDay(b.start, day)).toList()
        ..sort((a, b) => a.start.compareTo(b.start));

  List<Booking> get dayBookings => bookingsOn(selectedDate);

  int countOn(DateTime day) =>
      _filtered.where((b) => sameDay(b.start, day)).length;

  /// Bookings on the selected day for one member (all staff when null),
  /// ignoring the current filter: shown on the staff chips.
  int staffCount(int? staffId) => bookings
      .where(
        (b) =>
            sameDay(b.start, selectedDate) &&
            (staffId == null || b.staffId == staffId),
      )
      .length;

  StaffMember? staffById(int id) {
    for (final s in staff) {
      if (s.id == id) return s;
    }
    return null;
  }

  CalendarState copyWith({
    DateTime? selectedDate,
    CalendarView? view,
    int? Function()? staffFilter,
    List<Booking>? bookings,
    List<StaffMember>? staff,
    int? notificationCount,
    bool? loading,
    String? Function()? error,
    CalendarPrefs? prefs,
  }) => CalendarState(
    selectedDate: selectedDate ?? this.selectedDate,
    view: view ?? this.view,
    staff: staff ?? this.staff,
    bookings: bookings ?? this.bookings,
    notificationCount: notificationCount ?? this.notificationCount,
    staffFilter: staffFilter == null ? this.staffFilter : staffFilter(),
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
    canView: canView,
    prefs: prefs ?? this.prefs,
  );
}

/// Calendar = the web dashboard (`CalendarSimple.tsx`) reshaped for a phone.
/// Appointments, staff and the notification count come from the API, a
/// week at a time; widget tests (no API client) get sample data.
class CalendarStore extends Notifier<CalendarState> {
  /// Weeks (by Monday) already fetched for this workspace.
  final _loaded = <DateTime>{};
  String? _workspaceId;
  int _generation = 0;

  @override
  CalendarState build() {
    final api = ref.watch(calendarApiProvider);
    if (api == null) return _sample();

    // Only a workspace switch or a permission change starts over, not
    // every `/me` reload.
    _workspaceId = ref.watch(authStore.select((s) => s.user?.workspaceId));
    final canView = ref.watch(
      authStore.select(
        (s) =>
            s.user?.canAny(['calendar.view.all', 'calendar.view.assigned']) ??
            false,
      ),
    );
    _loaded.clear();
    _generation++;
    // Read, not watched: saving settings updates the user too, and must
    // not start the calendar over.
    final prefs = CalendarPrefs.fromJson(
      ref.read(authStore).user?.raw['viewMeta'],
    );
    final first = CalendarState(
      selectedDate: dateOnly(DateTime.now()),
      view: prefs.viewMode.view,
      staffFilter: prefs.memberId,
      prefs: prefs,
      staff: const [],
      bookings: const [],
      notificationCount: 0,
      loading: canView && _workspaceId != null,
      canView: canView,
    );
    if (canView && _workspaceId != null) {
      Future.microtask(() => _loadAll(api, first.weekStart));
    }
    return first;
  }

  Future<void> _loadAll(CalendarApi api, DateTime week) async {
    final ws = _workspaceId;
    if (ws == null) return;
    final gen = _generation;
    // Staff and the bell count are extras: the calendar still works
    // without them.
    api.members(ws).then((staff) {
      if (ref.mounted && gen == _generation) {
        state = state.copyWith(staff: staff);
      }
    }, onError: (_) {});
    api.notificationCount(ws).then((n) {
      if (ref.mounted && gen == _generation) {
        state = state.copyWith(notificationCount: n);
      }
    }, onError: (_) {});
    await _loadWeek(week);
  }

  /// Fetches the week starting [monday] unless it is already here.
  Future<void> _loadWeek(DateTime monday, {bool force = false}) async {
    final api = ref.read(calendarApiProvider);
    final ws = _workspaceId;
    if (api == null || ws == null || !state.canView) return;
    if (!force && _loaded.contains(monday)) return;
    _loaded.add(monday);
    final gen = _generation;
    final end = monday.add(const Duration(days: 7));
    state = state.copyWith(loading: true, error: () => null);
    try {
      final week = await api.events(ws, monday, end);
      if (!ref.mounted || gen != _generation) return;
      bool inWeek(Booking b) =>
          !b.start.isBefore(monday) && b.start.isBefore(end);
      state = state.copyWith(
        loading: false,
        bookings: [...state.bookings.where((b) => !inWeek(b)), ...week],
      );
    } on ApiException catch (e) {
      if (!ref.mounted || gen != _generation) return;
      _loaded.remove(monday);
      state = state.copyWith(loading: false, error: () => e.message);
    }
  }

  /// Pull to refresh: the shown week again, and the bell count.
  Future<void> refresh() async {
    final api = ref.read(calendarApiProvider);
    final ws = _workspaceId;
    if (api != null && ws != null) {
      api.notificationCount(ws).then((n) {
        if (ref.mounted) state = state.copyWith(notificationCount: n);
      }, onError: (_) {});
    }
    await _loadWeek(state.weekStart, force: true);
  }

  CalendarState _sample() {
    final now = DateTime.now();
    DateTime at(int dayOffset, int h, int m) =>
        DateTime(now.year, now.month, now.day + dayOffset, h, m);

    var id = 0;
    Booking b(
      DateTime start,
      int min,
      String pet,
      String breed,
      String client,
      String service,
      int staff,
      BookingStatus status,
      int price,
    ) => Booking(
      id: ++id,
      start: start,
      durationMin: min,
      petName: pet,
      petBreed: breed,
      clientName: client,
      service: service,
      staffId: staff,
      status: status,
      price: price,
    );

    const s = BookingStatus.values;
    final booked = s[0], confirmed = s[1], checkedIn = s[2];
    final completed = s[3], cancelled = s[4], notVisited = s[5];
    final rescheduled = s[6];

    return CalendarState(
      selectedDate: dateOnly(now),
      view: CalendarView.timeline,
      notificationCount: 3,
      staff: const [
        StaffMember(1, 'Dr. Meera Rao'),
        StaffMember(2, 'Sana Khan'),
        StaffMember(3, 'Dr. Arvind Shah'),
      ],
      bookings: [
        b(
          at(0, 9, 0),
          30,
          'Bruno',
          'Labrador',
          'Rohan Mehta',
          'General Consultation',
          1,
          completed,
          600,
        ),
        b(
          at(0, 9, 30),
          45,
          'Pepper',
          'Indie',
          'Kavya Menon',
          'Bath & Brush',
          2,
          completed,
          900,
        ),
        b(
          at(0, 11, 0),
          45,
          'Luna',
          'Persian Cat',
          'Ananya Iyer',
          'Vaccination',
          1,
          checkedIn,
          1200,
        ),
        b(
          at(0, 11, 15),
          30,
          'Oreo',
          'Pug',
          'Sahil Gupta',
          'Ear Cleaning',
          3,
          confirmed,
          500,
        ),
        b(
          at(0, 14, 15),
          60,
          'Coco',
          'Shih Tzu',
          'Kabir Singh',
          'Full Grooming',
          2,
          booked,
          1800,
        ),
        b(
          at(0, 16, 0),
          30,
          'Rocky',
          'German Shepherd',
          'Aditi Joshi',
          'X-Ray',
          3,
          cancelled,
          1500,
        ),
        b(
          at(0, 17, 45),
          30,
          'Max',
          'Beagle',
          'Priya Nair',
          'Deworming',
          1,
          confirmed,
          450,
        ),
        b(
          at(1, 10, 0),
          30,
          'Simba',
          'Golden Retriever',
          'Arjun Das',
          'Follow-up',
          1,
          booked,
          400,
        ),
        b(
          at(1, 12, 30),
          60,
          'Bella',
          'Cocker Spaniel',
          'Isha Verma',
          'Full Grooming',
          2,
          confirmed,
          1800,
        ),
        b(
          at(2, 16, 30),
          45,
          'Misty',
          'Siamese Cat',
          'Neha Kapoor',
          'Dental Cleaning',
          1,
          rescheduled,
          2500,
        ),
        b(
          at(3, 11, 0),
          30,
          'Leo',
          'Indie',
          'Manav Shah',
          'Vaccination',
          3,
          booked,
          800,
        ),
        b(
          at(-1, 12, 0),
          30,
          'Tiger',
          'Indie',
          'Vikram Rao',
          'General Consultation',
          1,
          notVisited,
          600,
        ),
        b(
          at(-1, 15, 0),
          45,
          'Daisy',
          'Maltese',
          'Rhea Pillai',
          'Haircut',
          2,
          completed,
          1100,
        ),
      ],
    );
  }

  void selectDate(DateTime d) {
    state = state.copyWith(selectedDate: dateOnly(d));
    _loadWeek(state.weekStart);
  }

  void goToday() => selectDate(DateTime.now());

  /// Moves the selection a week back (-1) or forward (+1).
  void shiftWeek(int weeks) =>
      selectDate(state.selectedDate.add(Duration(days: 7 * weeks)));

  void setView(CalendarView v) => state = state.copyWith(view: v);

  void filterStaff(int? staffId) =>
      state = state.copyWith(staffFilter: () => staffId);

  /// Calendar Settings → Save Changes (`handleSaveSettings`): applies the
  /// view, staff and slot size, saves them on the server and the user,
  /// and refetches the weeks when the card colouring changed (the server
  /// picks `cardColor`). Returns the error message, or null.
  Future<String?> saveSettings(CalendarPrefs p) async {
    final api = ref.read(calendarApiProvider);
    if (api != null) {
      try {
        await api.saveViewMeta(p);
      } on ApiException catch (e) {
        return e.message;
      }
      if (!ref.mounted) return null;
    }
    final recolour = p.colorMode != state.prefs.colorMode;
    state = state.copyWith(
      prefs: p,
      view: p.viewMode.view,
      staffFilter: () => p.memberId,
    );
    if (api != null) {
      await ref.read(authStore.notifier).mergeViewMeta(p.toJson());
      if (!ref.mounted) return null;
      if (recolour) {
        _loaded.clear();
        _loadWeek(state.weekStart, force: true);
      }
    }
    return null;
  }

  /// Mirrors a status the appointment screen already saved on the
  /// server, so the calendar updates without a refetch.
  void setStatus(int bookingId, BookingStatus status) => state = state.copyWith(
    bookings: [
      for (final b in state.bookings)
        b.id == bookingId ? b.withStatus(status) : b,
    ],
  );
}

final calendarStore = NotifierProvider<CalendarStore, CalendarState>(
  CalendarStore.new,
);
