import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/customers/customer_detail_screen.dart';
import 'package:garagerunner_mobile/garage/customers/customer_form.dart';
import 'package:garagerunner_mobile/garage/customers/customers_screen.dart';
import 'package:garagerunner_mobile/garage/data/garage_models.dart';
import 'package:garagerunner_mobile/garage/data/garage_stores.dart';
import 'package:garagerunner_mobile/garage/job_cards/job_card_form.dart';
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

/// The form page's list, not the text fields' own scrollables.
final _form = find
    .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
    .first;

void main() {
  test('sample customers load with their stats and vehicles', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final s = c.read(customersStore);
    expect(s.customers, hasLength(12));
    final rajesh = s.customers.first;
    expect(rajesh.name, 'Rajesh Kumar');
    expect(rajesh.highPaying, isTrue);
    expect(rajesh.groups, ['Fleet']);
    expect(rajesh.stats.due, 4500);
    expect(rajesh.lastVisit?.toString(), '03 Dec 2026, 10:30 AM');
    expect(s.vehiclesOf(rajesh.id), hasLength(2));
    expect(s.vehiclesOf(rajesh.id).first.fuel, 'Diesel');
  });

  testWidgets('Customers lists, filters by tab and searches by plate', (
    tester,
  ) async {
    await _pump(tester, const CustomersScreen());
    expect(find.text('Total Customers'), findsOneWidget);
    expect(find.text('12 CUSTOMERS'), findsOneWidget);

    await tester.tap(find.text('High Paying'));
    await tester.pumpAndSettle();
    expect(find.text('4 CUSTOMERS'), findsOneWidget);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'MH02 FE');
    await tester.pumpAndSettle();
    expect(find.text('1 CUSTOMER'), findsOneWidget);
    expect(find.text('Priya Sharma'), findsOneWidget);

    await tester.tap(find.text('Priya Sharma'));
    await tester.pumpAndSettle();
    expect(find.byType(CustomerDetailScreen), findsOneWidget);
    expect(find.text('Contact Details'), findsOneWidget);

    await tester.tap(find.text('Vehicles (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Tata Nexon EV'), findsOneWidget);
  });

  testWidgets('New Customer needs number, name and gender, then saves', (
    tester,
  ) async {
    final c = await _pump(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => openCustomerForm(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(
      find.text('Add mobile number, name and gender to continue'),
      findsOneWidget,
    );

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '9876501234');
    await tester.enterText(fields.at(1), 'Ravi Teja');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Male'));
    await tester.pumpAndSettle();
    expect(find.text('Ready to save'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Add New Vehicle'),
      300,
      scrollable: _form,
    );
    await tester.tap(find.text('Create Customer'));
    await tester.pumpAndSettle();

    final added = c.read(customersStore).customers.first;
    expect(added.name, 'Ravi Teja');
    expect(added.phone, '+91 98765 01234');
    expect(added.gender, 'Male');
    expect(find.text('Ravi Teja added'), findsOneWidget);
  });

  testWidgets('Create & Start Job Card saves, then opens a job card for them', (
    tester,
  ) async {
    Customer? returned;
    final c = await _pump(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async => returned = await openCustomerForm(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Below Cancel | Create Customer, on its own row
    final cancel = tester.getRect(find.text('Cancel'));
    final start = tester.getRect(find.text('Swipe to Create & Start Job Card'));
    expect(start.top, greaterThan(cancel.bottom));

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '9876501234');
    await tester.enterText(fields.at(1), 'Ravi Teja');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Male'));
    await tester.pumpAndSettle();
    // A tap does nothing: it has to be swiped
    await tester.tap(find.byKey(const ValueKey('swipe-thumb')));
    await tester.pumpAndSettle();
    expect(find.byType(CustomerFormScreen), findsOneWidget);
    // Half way and let go: springs back
    await tester.drag(
      find.byKey(const ValueKey('swipe-thumb')),
      const Offset(120, 0),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CustomerFormScreen), findsOneWidget);
    // All the way: creates and opens the job card
    await tester.drag(
      find.byKey(const ValueKey('swipe-thumb')),
      const Offset(600, 0),
    );
    await tester.pumpAndSettle();

    final added = c.read(customersStore).customers.first;
    expect(added.name, 'Ravi Teja');
    final form = tester.widget<JobCardFormScreen>(
      find.byType(JobCardFormScreen),
    );
    expect(form.customerId, added.id);
    expect(find.byType(CustomerFormScreen), findsNothing);
    expect(returned, isNull);
  });

  testWidgets(
    'Edit Customer and checkout\'s New Customer have no job card button',
    (tester) async {
      await _pump(
        tester,
        Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => openCustomerForm(context, offerJobCard: false),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Swipe to Create & Start Job Card'), findsNothing);
      expect(find.text('Create Customer'), findsOneWidget);
    },
  );
}
