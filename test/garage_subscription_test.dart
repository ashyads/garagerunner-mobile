import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/settings/garage_subscription_screen.dart';

void main() {
  testWidgets('plan, what is included and add-ons', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const GarageSubscriptionScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Growth Plan'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Billing entities'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Premium Print Templates'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('Add (Coming Soon)'), findsNWidgets(2));
    final details = find.text('Show details');
    await tester.ensureVisible(details.at(1));
    await tester.tap(details.at(1));
    await tester.pumpAndSettle();
    expect(find.text('Layouts per document'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
