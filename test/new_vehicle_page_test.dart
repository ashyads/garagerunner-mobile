import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/data/garage_models.dart';
import 'package:garagerunner_mobile/garage/data/garage_stores.dart';
import 'package:garagerunner_mobile/garage/vehicles/new_vehicle_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

void main() {
  testWidgets('New Vehicle page: owner, then the vehicle, then Create', (
    tester,
  ) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(container.dispose);
    Vehicle? saved;
    var closed = false;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    saved = await openNewVehicle(context);
                    closed = true;
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // As the web's phone view: one page, the owner first, then the cards
    expect(find.byType(NewVehicleScreen), findsOneWidget);
    for (final t in ['OWNER', 'VEHICLE', 'VEHICLE INFORMATION']) {
      expect(find.text(t, skipOffstage: false), findsOneWidget);
    }
    expect(find.text('Add New Customer'), findsOneWidget);
    expect(
      find.text('Add owner, vehicle type, registration and make to continue'),
      findsOneWidget,
    );

    // Create with nothing filled: stays, and says what's missing
    await tester.tap(find.text('Create Vehicle'));
    await tester.pumpAndSettle();
    expect(find.text('Pick the owner'), findsOneWidget);
    expect(closed, isFalse);

    final owner = container.read(customersStore).customers.first;
    final before = container.read(customersStore).vehiclesOf(owner.id).length;
    await tester.tap(find.text('Select customer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(owner.name).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('vehicles on file'), findsOneWidget);
    expect(find.text('Add New Customer'), findsNothing);

    await tester.ensureVisible(find.text('SUV'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SUV'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Eg. MH12AB1234'),
      'MH12AB4321',
    );
    await tester.ensureVisible(find.text('Select make'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select make'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hyundai').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Select model'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select model'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Creta').last);
    await tester.pumpAndSettle();
    expect(find.text('Ready to save'), findsOneWidget);
    // The last card, as on the web
    await tester.scrollUntilVisible(
      find.text('CO-OWNER'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Add Co-Owner'), findsOneWidget);

    await tester.tap(find.text('Create Vehicle'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(find.byType(NewVehicleScreen), findsNothing);
    expect(saved?.model, 'Creta');
    expect(saved?.customerId, owner.id);
    expect(
      container.read(customersStore).vehiclesOf(owner.id).length,
      before + 1,
    );
  });
}
