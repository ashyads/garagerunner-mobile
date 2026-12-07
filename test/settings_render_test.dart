import 'package:crew_mobile/core/theme/app_theme.dart';
import 'package:crew_mobile/features/settings/settings_screen.dart';
import 'package:crew_mobile/features/settings/settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  late ProviderContainer container;

  Future<void> boot(WidgetTester tester) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('settings home, roles and subscription', (tester) async {
    await boot(tester);
    for (final t in [
      'Account Settings',
      'Role Management',
      'Tax Rate Management',
      'Subscription',
      'Help & Support',
    ]) {
      expect(find.text(t), findsOneWidget);
    }

    // Roles: list, then create a custom role.
    await tester.tap(find.text('Role Management'));
    await tester.pumpAndSettle();
    expect(find.text('Veterinarian'), findsOneWidget);
    final before = container.read(settingsStore).roles.length;
    await tester.tap(find.text('Request Custom Role'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Nurse');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Role'));
    await tester.pumpAndSettle();
    // No permissions picked yet: blocked.
    expect(container.read(settingsStore).roles.length, before);
    await back(tester);
    await back(tester);

    // Subscription.
    await tester.tap(find.text('Subscription'));
    await tester.pumpAndSettle();
    expect(find.text('Growth Plan'), findsOneWidget);
    await tester.drag(find.text('Growth Plan'), const Offset(0, -1500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show details').first);
    await tester.pumpAndSettle();
    expect(find.text('Hide details'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax accounts list and editor validation', (tester) async {
    await boot(tester);
    await tester.tap(find.text('Tax Rate Management'));
    await tester.pumpAndSettle();
    expect(find.text('Tax Accounts'), findsOneWidget);
    expect(find.text('Happy Paws Vet Clinic'), findsOneWidget);

    await tester.tap(find.text('Mark Inactive'));
    await tester.pumpAndSettle();
    expect(container.read(settingsStore).entities.first.active, isFalse);

    await tester.tap(find.text('Add Entity'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save & Finish'));
    await tester.pumpAndSettle();
    expect(find.text('Legal name is required'), findsOneWidget);
    expect(container.read(settingsStore).entities.length, 1);

    // PIN fills the state.
    await tester.enterText(
      find.widgetWithText(TextFormField, '560001'),
      '400001',
    );
    await tester.pumpAndSettle();
    expect(find.text('Maharashtra'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('attendance check-in, out and team', (tester) async {
    await boot(tester);
    await tester.tap(find.text('Attendance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check-In (Today)'));
    await tester.pumpAndSettle();
    expect(find.text('Check-Out (Today)'), findsOneWidget);
    await tester.tap(find.text('Check-Out (Today)'));
    await tester.pumpAndSettle();
    expect(find.text('Checked Out'), findsOneWidget);

    await tester.tap(find.text('Request Leave(s)'));
    await tester.pumpAndSettle();
    final leaves = container.read(settingsStore).leaves.length;
    await tester.tap(find.text('Submit Request'));
    await tester.pumpAndSettle();
    expect(container.read(settingsStore).leaves.length, leaves + 1);

    await tester.tap(find.text('Team'));
    await tester.pumpAndSettle();
    expect(find.text('Rahul Verma'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
