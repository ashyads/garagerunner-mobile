import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/auth/auth_store.dart';
import 'package:garagerunner_mobile/features/calendar/calendar_api.dart';
import 'package:garagerunner_mobile/features/calendar/calendar_store.dart';
import 'package:garagerunner_mobile/features/settings/attendance_actions.dart';
import 'package:garagerunner_mobile/features/settings/settings_store.dart';
import 'package:garagerunner_mobile/features/shell/nav_access.dart';
import 'package:garagerunner_mobile/features/shell/nav_config.dart';
import 'package:garagerunner_mobile/garage/data/garage_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';

/// devapi shapes (`/api/auth/me`, `/events`, `/members`, `/attendance`),
/// with made-up people.
Map<String, dynamic> userJson({
  List<String> permissions = const ['calendar.view.all', 'settings.view'],
  Map<String, dynamic>? features,
}) => {
  'id': 7,
  'name': 'Asha Verma',
  'phone': '9876543210',
  'workspaceId': 3,
  'logoDocumentId': null,
  'profiles': [
    {'id': 570, 'name': 'Veterinary', 'meta': null},
  ],
  'isAdmin': false,
  'workspaces': [
    {
      'id': 3,
      'name': 'Tail Waggers',
      'status': 'Active',
      'roles': ['Owner'],
      'permissions': permissions,
      'profile': null,
      'subscription': features == null ? null : {'features': features},
    },
  ],
};

String utc(DateTime local) => local
    .toUtc()
    .toIso8601String()
    .replaceFirst('T', ' ')
    .replaceFirst(RegExp(r'\.\d+Z$'), '.0');

Map<String, dynamic> event(int id, DateTime start, String status) => {
  'id': id + 1000,
  'eventId': id,
  'startDate': utc(start),
  'endDate': utc(start.add(const Duration(minutes: 30))),
  'assignedTo': 'Dr. Ravi',
  'pet': {'id': 1, 'name': 'Bruno', 'breed': 'Akita', 'meta': null},
  'services': ['Offline /In clinic Consultation'],
  'invoiceTotal': null,
  'calculatedTotal': 500.0,
  'customer': {'id': 2, 'name': 'WolfeÂ­schlegel Sr'},
  'status': status,
  'memberId': '764',
};

void main() {
  test('events map UTC times, statuses, staff and cleaned names', () {
    final start = DateTime(2026, 12, 7, 16);
    final b = bookingFromJson(event(5, start, 'RecordedVisit'))!;
    expect(b.start, start);
    expect(b.durationMin, 30);
    expect(b.status, BookingStatus.recordedVisit);
    expect(b.status.inClinic, isTrue);
    expect(b.staffId, 764);
    expect(b.price, 500);
    expect(b.clientName, 'Wolfeschlegel Sr');
    expect(bookingStatusOf('NotVisited'), BookingStatus.notVisited);
    expect(bookingStatusOf('CheckedIn'), BookingStatus.checkedIn);
  });

  test('menu follows the GarageRunner roles like the dashboard', () {
    List<String> titles(GarageRole r) => [
      for (final e in visibleMainNav(r)) e.title,
    ];
    expect(titles(GarageRole.admin), [
      'Today',
      'Workshop',
      'Customers',
      'Point of Sale',
      'Inventory',
      'Workspace',
    ]);
    // Mechanics see Today and the Job Board only.
    expect(titles(GarageRole.mechanic), ['Today', 'Workshop']);
    expect(visibleMainNav(GarageRole.mechanic)[1].children, [
      AppDestination.jobCards,
    ]);
    // Service advisors: no Payments, Inventory or Workspace.
    final desk = visibleMainNav(GarageRole.receptionist);
    expect(
      [for (final e in desk) e.title],
      ['Today', 'Workshop', 'Customers', 'Point of Sale'],
    );
    expect(desk[3].children, [
      AppDestination.checkout,
      AppDestination.invoices,
      AppDestination.returns,
    ]);
    expect(
      [for (final e in visibleOthersNav(GarageRole.admin)) e.title],
      ['Refer & Earn', 'Settings', 'Help Center'],
    );
    expect(
      [for (final e in visibleOthersNav(GarageRole.mechanic)) e.title],
      ['Help Center'],
    );
  });

  group('signed in against the API', () {
    late FakeServer server;
    late ProviderContainer c;
    Map<String, dynamic>? today;

    setUp(() async {
      today = null;
      final now = DateTime.now();
      server = FakeServer({
        'GET /api/auth/csrf': csrf,
        'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
        'GET /api/workspaces/3/events': (_) => ok({
          'success': true,
          'data': [
            event(1, DateTime(now.year, now.month, now.day, 10), 'Booked'),
            event(2, DateTime(now.year, now.month, now.day, 12), 'Completed'),
          ],
        }),
        'GET /api/workspaces/3/members': (_) => ok({
          'success': true,
          'data': [
            {'id': 764, 'name': 'Dr. Ravi'},
          ],
        }),
        'GET /api/workspaces/3/notifications/count': (_) =>
            ok({'success': true, 'data': 4}),
        'GET /api/attendance/me': (_) => ok({
          'day': '2026-12-18',
          'checked_in': today != null,
          'minutes': 0,
          'sessions': [?today],
        }),
        'POST /api/attendance/check-in': (o) {
          today = {
            'user_id': 'u1',
            'day': '2026-12-18',
            'in_at': DateTime.now().toUtc().toIso8601String(),
            'out_at': null,
          };
          return ok({
            'sessions': [today],
          });
        },
      });
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await LocalSession(prefs).save('9876543210', user: userJson());
      c = ProviderContainer(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          apiClientProvider.overrideWithValue(client(server)),
        ],
      );
      addTearDown(c.dispose);
    });

    test('calendar loads the week, staff and bell count', () async {
      expect(c.read(calendarStore).loading, isTrue);
      await pumpEventQueue();
      final s = c.read(calendarStore);
      expect(s.loading, isFalse);
      expect(s.dayBookings.map((b) => b.id), [1, 2]);
      expect(s.staffById(764)?.name, 'Dr. Ravi');
      expect(s.notificationCount, 4);
      final q = server.calls
          .firstWhere((o) => o.path.endsWith('/events'))
          .queryParameters;
      expect(q['startDate'], isNot(contains('.')));
      expect(q['size'], 500);
    });

    test('a week already loaded is not fetched again', () async {
      await pumpEventQueue();
      final store = c.read(calendarStore.notifier);
      int fetches() => server.paths.where((p) => p.endsWith('/events')).length;
      store.shiftWeek(1);
      await pumpEventQueue();
      store.shiftWeek(-1);
      await pumpEventQueue();
      expect(fetches(), 2);
      await store.refresh();
      expect(fetches(), 3);
    });

    test('today attendance comes from the server', () async {
      await c.read(authStore.notifier).reloadUser();
      c.read(settingsStore);
      await pumpEventQueue();
      expect(c.read(settingsStore).today(), isNull);
      expect(c.read(canResumeDay), isFalse);

      // What markAttendance does after the location fix.
      final api = c.read(settingsStore.notifier);
      await client(server).post('/api/attendance/check-in', data: {});
      await api.loadToday();
      final day = c.read(settingsStore).today()!;
      expect(day.recordId, 1);
      expect(todayState(day), TodayState.checkedIn);
      expect(
        DateTime.now().difference(day.checkIn!).inMinutes.abs(),
        lessThan(1),
      );
    });
  });
}
