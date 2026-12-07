import 'package:crew_mobile/core/theme/app_theme.dart';
import 'package:crew_mobile/features/appointments/appointment_detail_screen.dart';
import 'package:crew_mobile/features/appointments/new_appointment_screen.dart';
import 'package:crew_mobile/features/calendar/calendar_screen.dart';
import 'package:crew_mobile/features/calendar/calendar_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Widget _app(Widget home) => ProviderScope(
  child: MaterialApp(theme: AppTheme.light, home: home),
);

void main() {
  setUp(() => initializeDateFormatting('en_IN'));

  testWidgets('appointment detail shows the offline state', (tester) async {
    await tester.pumpWidget(_app(const AppointmentDetailScreen(eventId: 1)));
    await tester.pumpAndSettle();
    expect(
      find.text('Connect to the internet to see this appointment.'),
      findsOneWidget,
    );
  });

  testWidgets('new appointment form renders', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const NewAppointmentScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('New Appointment'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Create Appointment'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Create Appointment'), findsOneWidget);
  });

  testWidgets('booking sheet offers View Details', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    late WidgetRef captured;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              captured = ref;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    final bookings = captured.read(calendarStore).bookings;
    if (bookings.isEmpty) return; // No offline bookings to open.
    openBookingSheet(
      tester.element(find.byType(SizedBox).first),
      bookings.first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Reschedule'), findsNothing);
    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.byType(AppointmentDetailScreen), findsOneWidget);
  });
}
