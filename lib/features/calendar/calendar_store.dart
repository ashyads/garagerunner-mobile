import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';

enum BookingStatus {
  booked('Booked', StatusColors.booked),
  confirmed('Confirmed', StatusColors.confirmed),
  checkedIn('Checked In', StatusColors.checkedIn),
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
      this == rescheduled;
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
  );

  DateTime get end => start.add(Duration(minutes: durationMin));
}

/// The web calendar shows a time grid or the booking list.
enum CalendarView { timeline, list }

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
  });

  final DateTime selectedDate;
  final CalendarView view;
  final List<StaffMember> staff;
  final List<Booking> bookings;
  final int notificationCount;

  /// null = All Staff.
  final int? staffFilter;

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
  }) => CalendarState(
    selectedDate: selectedDate ?? this.selectedDate,
    view: view ?? this.view,
    staff: staff,
    bookings: bookings ?? this.bookings,
    notificationCount: notificationCount,
    staffFilter: staffFilter == null ? this.staffFilter : staffFilter(),
  );
}

/// Calendar = the web dashboard (`CalendarSimple.tsx`) reshaped for a phone.
/// Mock data until `/api/bookings` and the members API are wired.
class CalendarStore extends Notifier<CalendarState> {
  @override
  CalendarState build() {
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

  void selectDate(DateTime d) =>
      state = state.copyWith(selectedDate: dateOnly(d));

  void goToday() => selectDate(DateTime.now());

  /// Moves the selection a week back (-1) or forward (+1).
  void shiftWeek(int weeks) => state = state.copyWith(
    selectedDate: state.selectedDate.add(Duration(days: 7 * weeks)),
  );

  void setView(CalendarView v) => state = state.copyWith(view: v);

  void filterStaff(int? staffId) =>
      state = state.copyWith(staffFilter: () => staffId);

  /// Local only until the booking status API is wired.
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
