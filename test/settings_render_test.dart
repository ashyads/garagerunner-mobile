import 'package:garagerunner_mobile/core/app_info.dart';
import 'package:garagerunner_mobile/core/location/location_fix.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/clients/clients_store.dart'
    show draftStore;
import 'package:garagerunner_mobile/features/settings/profile_store.dart';
import 'package:garagerunner_mobile/features/settings/settings_screen.dart';
import 'package:garagerunner_mobile/features/settings/settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  late ProviderContainer container;
  GeoFix? fix = const GeoFix(12.97160, 77.59460, 12);

  Future<void> boot(WidgetTester tester) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [
        appVersionProvider.overrideWithValue(const AppVersion('1.0.0', '1')),
        locationFixProvider.overrideWithValue((_) async => fix),
      ],
    );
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
    await tester.drag(find.text('Subscription'), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Version 1.0 (1)'), findsOneWidget);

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
    expect(find.textContaining('12.97160, 77.59460'), findsOneWidget);
    expect(container.read(settingsStore).today()?.checkInAt?.lat, 12.97160);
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

  testWidgets('my profile: tabs, edit, services and leave approval', (
    tester,
  ) async {
    await boot(tester);
    await tester.tap(find.text('My Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Personal information'), findsOneWidget);
    expect(find.text('Dr. Meera Rao'), findsWidgets);

    // Edit Information saves through the store.
    await tester.tap(find.text('Edit Information'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Dr. Meera Rao'),
      'Dr. Meera R. Rao',
    );
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(container.read(profileStore).profile.name, 'Dr. Meera R. Rao');

    // Every tab renders.
    for (final t in [
      'Education',
      'Shift Plan',
      'Attendance',
      'Work History',
      'Permissions',
      'Overview',
    ]) {
      container.read(draftStore('my-profile').notifier).set('tab', t);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    // Work history switches kind.
    container
        .read(draftStore('my-profile').notifier)
        .set('tab', 'Work History');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inventory'));
    await tester.pumpAndSettle();
    expect(find.textContaining('HP-1048'), findsOneWidget);

    // Leave history: approve the pending request.
    container.read(draftStore('my-profile').notifier).set('tab', 'Attendance');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Request History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve').first);
    await tester.pumpAndSettle();
    expect(
      container
          .read(settingsStore)
          .leaves
          .where((l) => l.status == LeaveStatus.pending),
      isEmpty,
    );
    Navigator.of(tester.element(find.text('Leave(s) History'))).pop();
    await tester.pumpAndSettle();

    // Picked photos render; a missing file falls back gracefully.
    container.read(profileStore.notifier)
      ..setPhoto('missing/photo.jpg')
      ..addGalleryImages(['missing/a.jpg', 'missing/b.jpg']);
    container.read(draftStore('my-profile').notifier).set('tab', 'Overview');
    await tester.pumpAndSettle();
    expect(container.read(profileStore).profile.gallery.length, 5);
    expect(container.read(profileStore).profile.hasPhoto, isTrue);

    // Connected service toggle.
    container.read(profileStore.notifier).toggleService(4, true);
    await tester.pumpAndSettle();
    expect(
      container.read(profileStore).services.firstWhere((s) => s.id == 4).active,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('no location, no check-in', (tester) async {
    fix = null;
    addTearDown(() => fix = const GeoFix(12.97160, 77.59460, 12));
    await boot(tester);
    await tester.tap(find.text('Attendance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check-In (Today)'));
    await tester.pumpAndSettle();
    expect(container.read(settingsStore).today(), isNull);
    expect(find.text('Check-In (Today)'), findsOneWidget);
  });
}
