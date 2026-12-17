import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/location/location_fix.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/settings/attendance_actions.dart';
import 'package:garagerunner_mobile/features/settings/settings_store.dart';
import 'package:garagerunner_mobile/garage/data/garage_data.dart';
import 'package:garagerunner_mobile/garage/data/job_board_store.dart';
import 'package:garagerunner_mobile/garage/today/today_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

void main() {
  test('jobs move one stage at a time, and undo puts them back', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final store = c.read(jobBoardStore.notifier);
    final job = c.read(jobBoardStore)[JobStage.received]!.first;

    // Two stages ahead is out of reach.
    expect(store.move(job, JobStage.estimateReady), isNull);
    final undo = store.move(job, JobStage.inProgress)!;
    final moved = c.read(jobBoardStore)[JobStage.inProgress]!.first;
    expect(moved.id, job.id);
    expect(moved.inStage, 'Just now');
    expect(
      c.read(jobBoardStore)[JobStage.received]!.any((j) => j.id == job.id),
      isFalse,
    );

    undo();
    expect(c.read(jobBoardStore)[JobStage.received]!.first.id, job.id);
    expect(
      c.read(jobBoardStore)[JobStage.inProgress]!.any((j) => j.id == job.id),
      isFalse,
    );

    // The one skip: Estimate Ready ↔ Ready For Pickup.
    expect(JobStage.estimateReady.canMoveTo(JobStage.ready), isTrue);
    expect(JobStage.ready.canMoveTo(JobStage.estimateReady), isTrue);
    expect(JobStage.received.canMoveTo(JobStage.ready), isFalse);
    expect(formatPlate('MH-12-AB-1234'), 'MH 12 AB 1234');
    expect(formatPlate('MH12AB1234'), 'MH 12 AB 1234');
  });

  testWidgets('Today shows the key numbers and moves a job from the board', (
    tester,
  ) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: TodayScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Workshop Today'), findsOneWidget);
    expect(find.text('Auto Procure'), findsOneWidget);
    expect(find.text('In the Workshop'), findsOneWidget);
    expect(find.text('Collected Today'), findsOneWidget);
    expect(find.text('Unpaid Invoices'), findsOneWidget);
    expect(find.text('Service Reminders'), findsOneWidget);

    // Opens on the first stage with work: Checked In.
    expect(find.text('Move to Bay'), findsWidgets);
    expect(find.text('Honda City'), findsOneWidget);
    await tester.ensureVisible(find.text('Move to Bay').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to Bay').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.read(jobBoardStore)[JobStage.inProgress]!.first.jobNo, 'JC-2041');
    expect(find.textContaining('JC-2041 moved to In The Bay'), findsOneWidget);
    // Undo counts down from 4.
    expect(
      find.descendant(of: find.byType(SnackBar), matching: find.text('4')),
      findsOneWidget,
    );
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(c.read(jobBoardStore)[JobStage.received]!.first.jobNo, 'JC-2041');
    expect(find.text('Undo'), findsNothing);

    // Left alone, the Undo bar closes itself after 4 seconds.
    await tester.ensureVisible(find.text('Move to Bay').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to Bay').first);
    // Frames every 100 ms, as on a phone.
    Future<void> wait(int ms) async {
      for (var e = 0; e < ms; e += 100) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await wait(2500);
    expect(
      find.descendant(of: find.byType(SnackBar), matching: find.text('2')),
      findsOneWidget,
    );
    await wait(2000);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    expect(c.read(jobBoardStore)[JobStage.inProgress]!.first.jobNo, 'JC-2041');
    c
        .read(jobBoardStore.notifier)
        .move(
          c.read(jobBoardStore)[JobStage.inProgress]!.first,
          JobStage.received,
        );
    await tester.pumpAndSettle();

    // The move sheet lists every stage and locks the out-of-reach ones.
    await tester.ensureVisible(find.byTooltip('Move to another stage').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move to another stage').first);
    await tester.pumpAndSettle();
    expect(find.text('Move JC-2041'), findsOneWidget);
    expect(find.text('Now'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the check-in pill reads like the dashboard\'s', (tester) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: TodayScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("You Haven't Checked In"), findsOneWidget);
    expect(find.text('Location needed to check in'), findsOneWidget);
    expect(find.text('Check In'), findsOneWidget);

    // Once the app may use the location, the line goes away
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => call.method == 'checkPermissionStatus' ? 1 : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        null,
      ),
    );
    c.invalidate(locationAllowed);
    await tester.pumpAndSettle();
    expect(find.text('Location needed to check in'), findsNothing);
    expect(find.text("You Haven't Checked In"), findsOneWidget);

    const here = GeoFix(28.4, 77.0, 10);
    c.read(settingsStore.notifier).checkIn(here);
    await tester.pump();
    expect(find.text("You're On Duty"), findsOneWidget);
    expect(find.textContaining('Since '), findsOneWidget);
    expect(find.text('Check Out'), findsOneWidget);

    c.read(settingsStore.notifier).checkOut(here);
    await tester.pump();
    expect(find.text('Checked Out'), findsOneWidget);
    expect(find.text('0m on duty today'), findsOneWidget);
    // Offline, a check-out can be undone
    await tester.tap(find.text('Check In Again'));
    await tester.pump();
    expect(find.text("You're On Duty"), findsOneWidget);

    // Unmount so the on-duty timer stops
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
