import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/data/garage_stores.dart';
import 'package:garagerunner_mobile/garage/job_cards/job_card_form.dart';
import 'package:garagerunner_mobile/garage/vehicles/vehicle_detail_screen.dart';
import 'package:garagerunner_mobile/garage/vehicles/vehicles_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

Future<ProviderContainer> _pump(WidgetTester tester, Widget home) async {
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
        home: Scaffold(body: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('All Vehicles filters by type, searches and opens a vehicle', (
    tester,
  ) async {
    final c = await _pump(tester, const VehiclesScreen());
    final all = c.read(customersStore).vehicles;
    expect(find.text('Total Vehicles'), findsOneWidget);
    expect(find.text('${all.length} VEHICLES'), findsOneWidget);

    final bikes = all.where((v) => v.type == 'Bike').length;
    await tester.tap(find.text('Bikes'));
    await tester.pumpAndSettle();
    expect(find.text('$bikes VEHICLE${bikes == 1 ? '' : 'S'}'), findsOneWidget);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Vikram');
    await tester.pumpAndSettle();
    expect(find.text('2 VEHICLES'), findsOneWidget);

    await tester.tap(find.text('Kia Seltos'));
    await tester.pumpAndSettle();
    expect(find.byType(VehicleDetailScreen), findsOneWidget);
    // The pet-page hero: name, owner link, facts; then the details.
    expect(find.text('Kia Seltos'), findsOneWidget);
    expect(find.text('Vikram Joshi'), findsNWidgets(2));
    expect(find.text('Odometer'), findsOneWidget);
    expect(find.text('OWNER'), findsOneWidget);
    expect(find.text('Last Service'), findsNothing);
    expect(find.text('Checkout'), findsOneWidget);
    expect(find.text('Renewals'), findsOneWidget);
    expect(find.text('Vehicle Details'), findsOneWidget);
    expect(find.text('Service History'), findsOneWidget);
    expect(find.text('New Job Card'), findsNWidgets(2));

    // ⋮ → Edit Vehicle: the sheet opens filled in and saves changes.
    await tester.tap(find.byIcon(LucideIcons.ellipsisVertical));
    await tester.pumpAndSettle();
    expect(find.text('Checkout'), findsNWidgets(2));
    await tester.tap(find.text('Edit Vehicle'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Save Changes'), findsOneWidget);
    expect(find.text('Seltos'), findsWidgets);
    final colour = find.widgetWithText(TextField, 'Eg. Pearl White');
    await tester.ensureVisible(colour);
    await tester.enterText(colour, 'Glacier White');
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(find.text('Save Changes'), findsNothing);
    final v = c
        .read(customersStore)
        .vehicles
        .firstWhere((v) => v.name == 'Kia Seltos');
    expect(v.colour, 'Glacier White');
    expect(find.textContaining('Glacier White'), findsOneWidget);

    // New Job Card from the vehicle picks its owner and the vehicle.
    await tester.tap(find.text('New Job Card').last);
    await tester.pumpAndSettle();
    final form = tester.state<ConsumerState<JobCardFormScreen>>(
      find.byType(JobCardFormScreen),
    );
    expect(form.mounted, isTrue);
    expect(find.text('Add a concern or service to continue'), findsOneWidget);
  });
}
