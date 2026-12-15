import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/core/widgets/app_refresh.dart';
import 'package:garagerunner_mobile/garage/customers/customer_detail_screen.dart';
import 'package:garagerunner_mobile/garage/customers/customers_screen.dart';
import 'package:garagerunner_mobile/garage/job_cards/job_cards_screen.dart';
import 'package:garagerunner_mobile/garage/today/today_screen.dart';
import 'package:garagerunner_mobile/garage/vehicles/vehicle_detail_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

void main() {
  final screens = <String, Widget>{
    'Today': const TodayScreen(),
    'Job Board': const JobCardsScreen(),
    'Customers': const CustomersScreen(),
    'Customer details': CustomerDetailScreen(
      customerId:
          sampleGarageData.raw['customers']['CUSTOMERS'][0]['id'] as int,
    ),
    'Vehicle details': VehicleDetailScreen(
      vehicleId: sampleGarageData.raw['customers']['VEHICLES'][0]['id'] as int,
    ),
  };
  for (final MapEntry(key: name, value: screen) in screens.entries) {
    testWidgets('$name pulls down to refresh', (tester) async {
      await initializeDateFormatting('en_IN');
      tester.view.physicalSize = const Size(1084, 2412);
      tester.view.devicePixelRatio = 2.8;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [garageDataOverride],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(body: screen),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppRefresh), findsOneWidget);
      final g = await tester.startGesture(const Offset(190, 420));
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(0, 20));
        await tester.pump();
      }
      expect(find.text('Release to refresh'), findsOneWidget);
      await g.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
