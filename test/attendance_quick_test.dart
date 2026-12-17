import 'package:garagerunner_mobile/core/location/location_fix.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/settings/attendance_actions.dart';
import 'package:garagerunner_mobile/features/settings/settings_store.dart';
import 'package:garagerunner_mobile/features/shell/app_shell.dart';
import 'package:garagerunner_mobile/features/shell/navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

/// The running timer ticks every second, so these tests pump fixed steps
/// instead of waiting to settle.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  late ProviderContainer container;

  Future<void> boot(WidgetTester tester) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [
        garageDataOverride,
        locationFixProvider.overrideWithValue(
          (_) async => const GeoFix(12.9716, 77.5946, 10),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const AppShell()),
      ),
    );
    await settle(tester);
  }

  testWidgets('Today check-in pill: check in, timer, check out', (
    tester,
  ) async {
    await boot(tester);

    // The pill's row opens the attendance sheet.
    await tester.tap(find.text("You Haven't Checked In"));
    await settle(tester);
    expect(find.text("You haven't checked in today"), findsOneWidget);

    await tester.tap(find.text('Check-In'));
    await settle(tester);
    expect(container.read(settingsStore).today()?.checkInAt, isNotNull);
    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.textContaining('Since ')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: sheet,
        matching: find.textContaining(RegExp(r'^\d\d:\d\d:\d\d$')),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Check-Out'));
    await settle(tester);
    expect(find.text('Already Checked Out'), findsOneWidget);
    expect(
      todayState(container.read(settingsStore).today()),
      TodayState.checkedOut,
    );
    expect(find.textContaining('You worked'), findsOneWidget);
    final firstIn = container.read(settingsStore).today()!.checkIn;

    // Checked out by mistake: undo it, keeping the original check-in.
    // (The pill behind the sheet offers it too.)
    await tester.tap(
      find.descendant(of: sheet, matching: find.text('Check In Again')),
    );
    await settle(tester);
    final day = container.read(settingsStore).today()!;
    expect(todayState(day), TodayState.checkedIn);
    expect(day.checkIn, firstIn);
    expect(day.checkInAt, isNotNull);
    expect(find.text('Check-Out'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('side menu pill checks in and out', (tester) async {
    await boot(tester);
    openMenu();
    await settle(tester);
    expect(find.text('Not checked in'), findsOneWidget);

    await tester.tap(find.text('Check in'));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.textContaining('Checked in · '),
      ),
      findsOneWidget,
    );
    expect(find.text('Check out'), findsOneWidget);

    await tester.tap(find.text('Check out'));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.textContaining('Checked out at '),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
