import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/core/widgets/pinned_bar.dart';
import 'package:garagerunner_mobile/garage/vehicles/vehicle_detail_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

void main() {
  testWidgets('vehicle page ends above New Job Card / Checkout', (
    tester,
  ) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    tester.view.padding = const FakeViewPadding(
      top: 30 * 2.8,
      bottom: 48 * 2.8,
    );
    addTearDown(tester.view.reset);
    final first = sampleGarageData.raw['customers']['VEHICLES'][0]['id'] as int;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [garageDataOverride],
        child: MaterialApp(
          theme: AppTheme.light,
          home: VehicleDetailScreen(vehicleId: first),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New Job Card'), findsWidgets);
    expect(find.text('Checkout'), findsOneWidget);

    final list = find.byType(Scrollable).first;
    for (var i = 0; i < 3; i++) {
      await tester.fling(list, const Offset(0, -6000), 4000);
      await tester.pumpAndSettle();
    }
    // The history's last entry.
    final bottom = tester.getRect(find.byType(IntrinsicHeight).last).bottom;
    final barTop = tester.getRect(find.byType(PinnedActionBar)).top;
    expect(bottom, lessThanOrEqualTo(barTop));
  });
}
