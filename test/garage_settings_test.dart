import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/help/help_screen.dart';
import 'package:garagerunner_mobile/garage/services/services_data.dart';
import 'package:garagerunner_mobile/garage/settings/business_data.dart';
import 'package:garagerunner_mobile/garage/settings/entity_form.dart';
import 'package:garagerunner_mobile/garage/settings/garage_settings_home.dart';
import 'package:garagerunner_mobile/garage/settings/garage_settings_screen.dart';
import 'package:garagerunner_mobile/garage/settings/security_screen.dart';

import 'support/garage_data.dart';

// Settings, as the dashboard's phone view has it: the home with its
// groups, Garage Settings tabs, billing entities and Security.

ProviderContainer _container() {
  final c = ProviderContainer(overrides: [garageDataOverride]);
  addTearDown(c.dispose);
  return c;
}

Future<ProviderContainer> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(1084, 2412);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final c = _container();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(theme: AppTheme.light, home: home),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

void main() {
  test('hours, entities and vehicle types read like the web', () {
    final c = _container();
    final biz = c.read(businessStore);
    expect(hoursSummary(hoursOf(biz)), '6 days open · Sun closed');
    expect(time12('19:30'), '7:30 PM');
    expect(time12('09:00'), '9 AM');
    expect(activeEntities(biz).map((e) => e.name), [
      'Auto Procure',
      'Auto Procure Services',
    ]);
    expect(gstState(biz, '06GCVPK9364Q1Z5'), 'Haryana');
    expect(gstinRe.hasMatch('06GCVPK9364Q1Z5'), isTrue);

    c.read(businessStore.notifier).removeEntity('exempt');
    expect(activeEntities(c.read(businessStore)).length, 1);
    // The service form only offers active entities.
    expect(c.read(serviceOptionsProvider).entities.length, 1);
    // The firm keeps the removed one so past invoices keep its details.
    expect(c.read(garageFirmProvider).ledgers.length, 2);

    c.read(businessStore.notifier).setVehicleTypes(['Sedan']);
    expect(c.read(serviceOptionsProvider).vehicleTypes, ['Sedan']);
  });

  testWidgets('home lists the groups, searches and marks Soon', (tester) async {
    await _pump(tester, const GarageSettingsHome(pushed: true));
    expect(find.text('Auto Procure'), findsOneWidget);
    expect(find.text('Business Profile'), findsOneWidget);
    expect(find.text('2 entities · GST + No GST'), findsOneWidget);
    expect(find.text('6 days open · Sun closed'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'password');
    await tester.pumpAndSettle();
    expect(find.text('Security'), findsOneWidget);
    expect(find.text('Business Profile'), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Try GST, hours, staff or password'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'tally');
    await tester.pumpAndSettle();
    expect(find.text('Soon'), findsOneWidget);

    // Help & Support opens; it is no longer marked Soon.
    await tester.enterText(find.byType(TextField).first, 'help');
    await tester.pumpAndSettle();
    expect(find.text('FAQs · Contact support'), findsOneWidget);
    expect(find.text('Soon'), findsNothing);
    await tester.tap(find.text('Help & Support'));
    await tester.pumpAndSettle();
    expect(find.byType(HelpScreen), findsOneWidget);
  });

  testWidgets('business profile saves, and shows Save only when changed', (
    tester,
  ) async {
    final c = await _pump(tester, const GarageSettingsScreen());
    expect(find.text('Save Changes'), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'sharma auto works');
    await tester.pumpAndSettle();
    expect(find.text('Save Changes'), findsOneWidget);

    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(c.read(garageProfileProvider).name, 'Sharma Auto Works');
    expect(c.read(garageFirmProvider).name, 'Sharma Auto Works');
    expect(find.text('Save Changes'), findsNothing);
  });

  testWidgets('every tab opens', (tester) async {
    await _pump(tester, const GarageSettingsScreen());
    for (final t in GarageTab.values) {
      await tester.ensureVisible(find.text(t.label).first);
      await tester.tap(find.text(t.label).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: t.label);
    }
    expect(find.text('Business Hours'), findsOneWidget);
  });

  testWidgets('vehicle types: add, no duplicates, remove', (tester) async {
    final c = await _pump(
      tester,
      const GarageSettingsScreen(tab: GarageTab.vehicles),
    );
    await tester.enterText(find.byType(TextField).first, 'sedan');
    await tester.pumpAndSettle();
    expect(find.text('Already in the list'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'compact suv');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(vehicleTypesOf(c.read(businessStore)).last, 'Compact Suv');

    await tester.tap(find.byTooltip('Remove Compact Suv'));
    await tester.pumpAndSettle();
    expect(
      vehicleTypesOf(c.read(businessStore)),
      isNot(contains('Compact Suv')),
    );
  });

  testWidgets('hours copy Monday and save', (tester) async {
    final c = await _pump(
      tester,
      const GarageSettingsScreen(tab: GarageTab.hours),
    );
    // Close Monday, then copy it to the weekdays.
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy Mon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    final hours = hoursOf(c.read(businessStore));
    expect(hours.take(5).every((h) => !h.isOpen), isTrue);
    expect(hours[5].isOpen, isTrue);
  });

  testWidgets('entity form checks the GSTIN and prefix', (tester) async {
    final c = _container();
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final second = activeEntities(c.read(businessStore))[1];
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: EntityFormScreen(entity: second.m, isNew: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Edit Auto Procure Services'), findsOneWidget);

    // Same prefix as the primary entity.
    final prefix = find.widgetWithText(TextField, 'APS/');
    await tester.scrollUntilVisible(
      prefix,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(prefix, 'AP/');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Entity'));
    await tester.pumpAndSettle();
    expect(
      find.text("Must differ from the other entity's prefix"),
      findsOneWidget,
    );

    await tester.enterText(find.widgetWithText(TextField, 'AP/'), 'APX/');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Entity'));
    await tester.pumpAndSettle();
    expect(activeEntities(c.read(businessStore))[1].invoicePrefix, 'APX/');
  });

  testWidgets('security: turn on two-step, sign out others', (tester) async {
    await _pump(tester, const SecurityScreen());
    expect(find.text('Turn on two-step login'), findsOneWidget);
    await tester.tap(find.text('Turn On'));
    await tester.pumpAndSettle();
    expect(find.text('Your account is well protected'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Sign Out Others'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Sign Out Others'));
    await tester.pumpAndSettle();
    expect(find.text('Signed-In Devices · 1'), findsOneWidget);
  });

  testWidgets('change password needs all rules and a match', (tester) async {
    await _pump(tester, const ChangePasswordScreen());
    expect(find.text('Enter your current password'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'old');
    await tester.enterText(fields.at(1), 'weak');
    await tester.pumpAndSettle();
    expect(find.text('Meet all the password rules'), findsOneWidget);
    await tester.enterText(fields.at(1), 'Str0ng!pass');
    await tester.enterText(fields.at(2), 'Str0ng!pass');
    await tester.pumpAndSettle();
    expect(find.text('Ready to save'), findsOneWidget);
  });
}
