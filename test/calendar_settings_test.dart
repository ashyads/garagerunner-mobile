import 'dart:convert';

import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/auth/auth_store.dart';
import 'package:garagerunner_mobile/features/calendar/calendar_api.dart';
import 'package:garagerunner_mobile/features/calendar/calendar_settings_sheet.dart';
import 'package:garagerunner_mobile/features/calendar/calendar_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show event, userJson;
import 'support/fake_server.dart';

Map<String, dynamic> _body(RequestOptions o) => o.data is String
    ? jsonDecode(o.data as String) as Map<String, dynamic>
    : Map<String, dynamic>.from(o.data as Map);

Future<(ProviderContainer, FakeServer, List<RequestOptions>)> _setUp({
  Map<String, Object?>? viewMeta,
}) async {
  final saved = <RequestOptions>[];
  final user = {...userJson(), 'viewMeta': ?viewMeta};
  final now = DateTime.now();
  final server = FakeServer({
    'GET /api/auth/csrf': csrf,
    'GET /api/auth/me': (_) => ok({'success': true, 'data': user}),
    'GET /api/workspaces/3/events': (_) => ok({
      'success': true,
      'data': [
        {
          ...event(1, DateTime(now.year, now.month, now.day, 10), 'Booked'),
          'cardColor': '#0072ED',
        },
      ],
    }),
    'GET /api/workspaces/3/members': (_) => ok({
      'success': true,
      'data': [
        {'id': 764, 'name': 'Dr. Ravi'},
      ],
    }),
    'GET /api/workspaces/3/notifications/count': (_) =>
        ok({'success': true, 'data': 0}),
    'POST /api/profile/view-meta': (o) {
      saved.add(o);
      return ok({'success': true, 'data': _body(o)});
    },
  });
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await LocalSession(prefs).save('9876543210', user: user);
  final c = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(client(server)),
    ],
  );
  addTearDown(c.dispose);
  c.listen(calendarStore, (_, _) {});
  return (c, server, saved);
}

int _eventFetches(FakeServer s) =>
    s.paths.where((p) => p.endsWith('/events')).length;

void main() {
  test('hex card colours parse; junk is ignored', () {
    expect(hexColor('#0072ED'), const Color(0xFF0072ED));
    expect(hexColor('#07E'), const Color(0xFF0077EE));
    expect(hexColor(null), isNull);
    expect(hexColor('blue'), isNull);
  });

  test('saved view meta opens the calendar as the user left it', () async {
    final (c, _, _) = await _setUp(
      viewMeta: {
        'slotDuration': 30,
        'viewMode': 'List',
        'memberId': 764,
        'colorMode': 'Service',
      },
    );
    await pumpEventQueue();
    final s = c.read(calendarStore);
    expect(s.prefs.slotDuration, 30);
    expect(s.prefs.viewMode, CalendarViewMode.list);
    expect(s.prefs.colorMode, CalendarColorMode.service);
    expect(s.view, CalendarView.list);
    expect(s.staffFilter, 764);
    expect(s.bookings.single.cardColor, const Color(0xFF0072ED));
  });

  test('no view meta falls back to the web defaults', () async {
    final (c, _, _) = await _setUp();
    await pumpEventQueue();
    final s = c.read(calendarStore);
    expect(s.prefs.slotDuration, 15);
    expect(s.prefs.viewMode, CalendarViewMode.week);
    expect(s.prefs.colorMode, CalendarColorMode.booking);
    expect(s.view, CalendarView.timeline);
    expect(s.staffFilter, isNull);
  });

  test(
    'saving posts the web payload, updates the user and recolours',
    () async {
      final (c, server, saved) = await _setUp();
      await pumpEventQueue();
      final before = _eventFetches(server);

      final err = await c
          .read(calendarStore.notifier)
          .saveSettings(
            const CalendarPrefs(
              slotDuration: 60,
              memberId: 764,
              viewMode: CalendarViewMode.list,
              colorMode: CalendarColorMode.category,
            ),
          );
      await pumpEventQueue();

      expect(err, isNull);
      expect(_body(saved.single), {
        'slotDuration': 60,
        'viewMode': 'List',
        'memberId': 764,
        'colorMode': 'Category',
      });
      final s = c.read(calendarStore);
      expect(s.view, CalendarView.list);
      expect(s.staffFilter, 764);
      expect(s.prefs.slotDuration, 60);
      expect(
        c.read(authStore).user?.raw['viewMeta'],
        containsPair('colorMode', 'Category'),
      );
      // The server picks card colours, so the week is fetched again.
      expect(_eventFetches(server), before + 1);

      // Same colouring again: nothing to refetch.
      await c
          .read(calendarStore.notifier)
          .saveSettings(
            const CalendarPrefs(colorMode: CalendarColorMode.category),
          );
      await pumpEventQueue();
      expect(_eventFetches(server), before + 1);
      expect(c.read(calendarStore).staffFilter, isNull);
    },
  );

  testWidgets('the sheet picks every setting inline and saves', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    late ProviderContainer c;
    late List<RequestOptions> saved;
    await tester.runAsync(() async {
      (c, _, saved) = await _setUp();
      await pumpEventQueue();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => openCalendarSettings(context, ref),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Calendar Settings'), findsOneWidget);
    // The action we want taken sits on the right of Cancel.
    expect(
      tester.getCenter(find.text('Save Changes')).dx,
      greaterThan(tester.getCenter(find.text('Cancel')).dx),
    );

    await tester.tap(find.text('60 Min'));
    await tester.pump();
    await tester.ensureVisible(find.text('Dr. Ravi'));
    await tester.tap(find.text('Dr. Ravi'));
    await tester.pump();
    await tester.ensureVisible(find.text('Day'));
    await tester.tap(find.text('Day'));
    await tester.pump();
    await tester.ensureVisible(find.text('By Service'));
    await tester.tap(find.text('By Service'));
    await tester.pump();

    await tester.tap(find.text('Save Changes'));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    expect(_body(saved.single), {
      'slotDuration': 60,
      'viewMode': 'Day',
      'memberId': 764,
      'colorMode': 'Service',
    });
    expect(find.text('Calendar Settings'), findsNothing);
    final s = c.read(calendarStore);
    expect(s.view, CalendarView.timeline);
    expect(s.staffFilter, 764);
  });
}
