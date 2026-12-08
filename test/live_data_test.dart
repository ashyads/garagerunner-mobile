import 'package:crew_mobile/core/api/api_client.dart';
import 'package:crew_mobile/core/storage/local_session.dart';
import 'package:crew_mobile/features/auth/auth_store.dart';
import 'package:crew_mobile/features/auth/auth_user.dart';
import 'package:crew_mobile/features/calendar/calendar_api.dart';
import 'package:crew_mobile/features/calendar/calendar_store.dart';
import 'package:crew_mobile/features/settings/attendance_actions.dart';
import 'package:crew_mobile/features/settings/settings_store.dart';
import 'package:crew_mobile/features/shell/nav_access.dart';
import 'package:crew_mobile/features/shell/nav_config.dart';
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

  test('menu follows permissions and plan features like the web', () {
    final plain = AuthUser.fromJson(userJson());
    final titles = [for (final e in visibleMainNav(plain)) e.title];
    // No plan and few permissions (like the dev account without a
    // subscription): no IPD, Inventory, Labs, Clients or Enquiries.
    expect(titles, ['Calendar']);
    expect(
      [for (final e in visibleOthersNav(plain)) e.title],
      ['Settings', 'Help Center'],
    );

    final full = AuthUser.fromJson(
      userJson(
        permissions: [
          'calendar.view.all',
          'clients.manage.all',
          'inventory.stock.view',
          'enquiries.view',
          'treatmentplan.view',
          'service.view.all',
        ],
        features: {
          'inventoryManagement': 2,
          'treatmentPlans': true,
          'enquiriesManagement': true,
        },
      ),
    );
    final nav = visibleMainNav(full);
    expect(
      [for (final e in nav) e.title],
      [
        'Calendar',
        'Clients',
        'Point of Sale',
        'Inventory',
        'Enquiries',
        'Workspace',
      ],
    );
    // Returns needs an inventory plan (1 or 2), like the web.
    expect(nav.firstWhere((e) => e.title == 'Point of Sale').children, [
      AppDestination.returns,
    ]);
    final workspace = nav.firstWhere((e) => e.title == 'Workspace');
    expect(workspace.children, [
      AppDestination.services,
      AppDestination.treatmentPlans,
    ]);

    // The basic inventory plan (1): no Inventory section; its page sits
    // under Point of Sale instead.
    final basic = AuthUser.fromJson(
      userJson(
        permissions: ['inventory.stock.view'],
        features: {'inventoryManagement': 1},
      ),
    );
    final basicNav = visibleMainNav(basic);
    expect(basicNav.any((e) => e.title == 'Inventory'), isFalse);
    expect(basicNav.firstWhere((e) => e.title == 'Point of Sale').children, [
      AppDestination.returns,
      AppDestination.posInventory,
    ]);
  });

  test('while pages are being built, the menu lists every entry', () {
    expect(showEveryMenuEntry, isTrue);
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(
      [for (final e in c.read(mainNavProvider)) e.title],
      [
        'Calendar',
        'IPD',
        'Clients',
        'Point of Sale',
        'Inventory',
        'Enquiries',
        'Workspace',
        'Labs & Reports',
      ],
    );
    expect(
      [for (final e in c.read(othersNavProvider)) e.title],
      ['FurrCrew', 'Settings', 'Help Center'],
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
        'GET /api/workspaces/3/attendance': (_) => ok({
          'success': true,
          'data': {'attendances': [], 'todayAttendance': today},
        }),
        'POST /api/workspaces/3/attendance/check-in': (o) {
          today = {
            'id': 91,
            'checkIn': (o.data as Map)['checkIn'],
            'checkOut': null,
          };
          return ok({'success': true});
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
      await client(server).post(
        '/api/workspaces/3/attendance/check-in',
        data: {'checkIn': DateTime.now().toUtc().toIso8601String()},
      );
      await api.loadToday();
      final day = c.read(settingsStore).today()!;
      expect(day.recordId, 91);
      expect(todayState(day), TodayState.checkedIn);
      expect(
        DateTime.now().difference(day.checkIn!).inMinutes.abs(),
        lessThan(1),
      );
    });
  });
}
