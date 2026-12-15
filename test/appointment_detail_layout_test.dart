import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/core/widgets/pinned_bar.dart';
import 'package:garagerunner_mobile/features/appointments/appointment_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson, utc;
import 'support/fake_server.dart';

/// `/events/{id}` with a booking long enough to scroll (made-up people).
Map<String, dynamic> detailJson(DateTime start) => {
  'id': 1,
  'modelId': 55,
  'startDate': utc(start),
  'endDate': utc(start.add(const Duration(hours: 1))),
  'status': 'Booked',
  'customerDueAmount': 300,
  'labRequestTemplateNames': ['CBC', 'LFT'],
  'booking': {
    'id': 55,
    'bookingId': 'AP-1042',
    'status': 'Booked',
    'type': 'New',
    'channel': 'WalkIn',
    'customerNote': 'Bruno gets anxious around cats.',
    'teamMember': {'name': 'Dr. Ravi'},
    'customer': {
      'id': 2,
      'name': 'Meera Iyer',
      'phone': '9000000001',
      'email': 'meera@example.com',
    },
    'pet': {
      'id': 1,
      'name': 'Bruno',
      'type': 'Dog',
      'breed': {'name': 'Akita'},
    },
    'details': [
      for (var i = 0; i < 4; i++)
        {
          'id': i,
          'price': 500,
          'quantity': 1,
          'service': {'id': 100 + i, 'name': 'Service $i', 'duration': 30},
          'startDate': utc(start.add(Duration(minutes: 30 * i))),
          'endDate': utc(start.add(Duration(minutes: 30 * i + 30))),
        },
    ],
    'flowStatus': {'canEditBooking': true},
    'consentForms': [
      {
        'status': 'Pending',
        'consentForm': {'name': 'Anaesthesia consent'},
      },
    ],
  },
};

Future<void> _pumpDetail(WidgetTester tester) async {
  await initializeDateFormatting('en_IN');
  tester.view.physicalSize = const Size(1084, 2412);
  tester.view.devicePixelRatio = 2.8;
  addTearDown(tester.view.reset);

  final server = FakeServer({
    'GET /api/auth/csrf': csrf,
    'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
    'GET /api/workspaces/3/events/1': (_) =>
        ok({'success': true, 'data': detailJson(DateTime(2026, 12, 7, 10))}),
    'GET /api/workspaces/3/appointments/55': (_) => ok({
      'success': true,
      'data': detailJson(DateTime(2026, 12, 7, 10))['booking'],
    }),
  });
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await LocalSession(prefs).save('9876543210', user: userJson());

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(client(server)),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const AppointmentDetailScreen(eventId: 1),
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
  await tester.pumpAndSettle();
  expect(find.text('Meera Iyer'), findsWidgets);
}

Future<void> _settleAsync(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the last field scrolls clear of the pinned action bar', (
    tester,
  ) async {
    await _pumpDetail(tester);

    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await tester.pumpAndSettle();

    final bar = tester.getRect(find.byType(PinnedActionBar));
    final field = tester.getRect(find.byType(TextField).last);
    expect(field.bottom, lessThanOrEqualTo(bar.top));
  });

  testWidgets('Edit Appointment opens the form drawer, pre-filled', (
    tester,
  ) async {
    await _pumpDetail(tester);
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Appointment'));
    await _settleAsync(tester);
    expect(find.text('EDITING APPOINTMENT'), findsOneWidget);
    expect(find.text('Update Appointment'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
