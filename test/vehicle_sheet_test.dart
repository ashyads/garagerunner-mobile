import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/customers/customer_form.dart';
import 'package:garagerunner_mobile/garage/data/garage_stores.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

void main() {
  testWidgets('New Customer: Add New Vehicle opens the sheet and saves', (
    tester,
  ) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [garageDataOverride],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const CustomerFormScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final add = find.text('Add New Vehicle');
    await tester.scrollUntilVisible(
      add,
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(add);
    // To the end of the form, so the button clears the pinned bar
    await tester.drag(
      find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The New Vehicle page, with the customer being typed as its owner
    expect(find.text('New Vehicle'), findsOneWidget);
    expect(find.text('New customer · saved with them'), findsOneWidget);
    expect(find.text('Select customer'), findsNothing);
    expect(
      find.text('VEHICLE INFORMATION', skipOffstage: false),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('SUV'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SUV'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Eg. MH12AB1234'),
      'MH12AB1234',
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
    await tester.tap(find.text('Create Vehicle'));
    await tester.pumpAndSettle();

    expect(find.text('New Vehicle'), findsNothing);
    expect(find.textContaining('Creta'), findsWidgets);
  });

  test('A new vehicle keeps its details and co-owner', () async {
    await initializeDateFormatting('en_IN');
    final container = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(container.dispose);
    final store = container.read(customersStore.notifier);
    final owner = container.read(customersStore).customers.first;

    final v = await store.addVehicle(
      customerId: owner.id,
      plate: 'MH12ZZ0001',
      make: 'Honda',
      model: 'City',
      type: 'Sedan',
      details: const {'fuel': 'Petrol', 'odometer': '42000', 'colour': ''},
      coOwner: const {
        'name': 'Asha',
        'phone': '9876543210',
        'email': '',
        'relation': 'Spouse',
      },
    );

    expect(v.odometer, 42000);
    expect(v.raw['fuel'], 'Petrol');
    expect(v.raw.containsKey('colour'), isFalse);
    final co = v.raw['coOwner'] as Map;
    expect(co['name'], 'Asha');
    expect(co['phone'], '+91 98765 43210');
    expect(co['relation'], 'Spouse');

    // Removing the co-owner on edit drops it from the record.
    final edited = await store.updateVehicle(
      v.id,
      plate: v.plate,
      make: v.make,
      model: v.model,
      type: 'Sedan',
    );
    expect(edited.raw.containsKey('coOwner'), isFalse);
  });
}
