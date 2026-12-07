import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:crew_mobile/core/theme/app_theme.dart';
import 'package:crew_mobile/features/home/home_screen.dart';
import 'package:crew_mobile/features/calendar/calendar_screen.dart';
import 'package:crew_mobile/features/calendar/calendar_store.dart';
import 'package:crew_mobile/features/home/home_store.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  testWidgets('home renders without errors', (tester) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: HomeScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Add Client opens the New Client form.
    await tester.tap(find.text('Add Client'));
    await tester.pumpAndSettle();
    expect(find.text('Add a pet parent to your clinic'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // More → Create New → New Client opens the same form.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Client'));
    await tester.pumpAndSettle();
    expect(find.text('Add a pet parent to your clinic'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Pull to refresh at the top of Home.
    final pull = await tester.startGesture(
      tester.getCenter(find.byType(ListView).first),
    );
    await pull.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(find.text('Pull to refresh'), findsOneWidget);
    await pull.moveBy(const Offset(0, 260));
    await tester.pump();
    expect(find.text('Release to refresh'), findsOneWidget);
    await pull.up();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Refreshing…'), findsOneWidget);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
  });

  testWidgets('up next swipes between bookings, with dots', (tester) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    final now = DateTime.now();
    Booking booking(int id, String pet) => Booking(
      id: id,
      start: now.add(Duration(hours: id)),
      durationMin: 30,
      petName: pet,
      petBreed: 'Beagle',
      clientName: 'Client $id',
      service: 'Checkup',
      staffId: 1,
      status: BookingStatus.confirmed,
      price: 500,
    );
    Widget app(List<Booking> upcoming) => ProviderScope(
      overrides: [
        todaySummary.overrideWithValue(
          TodaySummary(
            total: upcoming.length,
            done: 0,
            inClinic: 0,
            left: upcoming.length,
            revenue: 0,
            upcoming: upcoming,
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: HomeScreen()),
      ),
    );

    await tester.pumpWidget(
      app([booking(1, 'Bruno'), booking(2, 'Milo'), booking(3, 'Coco')]),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('Bruno · Checkup'), findsWidgets);

    // Swipe right to left to the next booking.
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1500);
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('Milo · Checkup').first).dx,
      closeTo(tester.getCenter(find.byType(PageView)).dx, 60),
    );

    // One booking: a plain card, no pager or dots.
    await tester.pumpWidget(app([booking(1, 'Bruno')]));
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsNothing);
  });

  testWidgets('calendar renders in both views', (tester) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CalendarScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.list));
    await tester.pumpAndSettle();
    // Offline sample day: the list cards render without overflow.
    expect(tester.takeException(), isNull);
    expect(find.text('PRICE'), findsWidgets);
  });
}
