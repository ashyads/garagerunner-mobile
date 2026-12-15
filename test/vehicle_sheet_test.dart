import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/customers/customer_form.dart';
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
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('New Vehicle'), findsOneWidget);

    await tester.tap(find.text('SUV'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Eg. MH12AB1234'),
      'MH12AB1234',
    );
    await tester.tap(find.text('Select make'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hyundai').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select model'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Creta').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Vehicle'));
    await tester.pumpAndSettle();

    expect(find.text('New Vehicle'), findsNothing);
    expect(find.textContaining('Creta'), findsWidgets);
  });
}
