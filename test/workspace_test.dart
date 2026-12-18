import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/reports/business_overview_screen.dart';
import 'package:garagerunner_mobile/garage/reports/reports_screen.dart';
import 'package:garagerunner_mobile/garage/services/service_form.dart';
import 'package:garagerunner_mobile/garage/services/services_data.dart';
import 'package:garagerunner_mobile/garage/services/services_screen.dart';
import 'package:garagerunner_mobile/garage/staff/staff_data.dart';
import 'package:garagerunner_mobile/garage/staff/staff_form.dart';
import 'package:garagerunner_mobile/garage/staff/staff_profile_screen.dart';
import 'package:garagerunner_mobile/garage/staff/staff_screen.dart';
import 'package:garagerunner_mobile/garage/today/estimate_data.dart';

import 'support/garage_data.dart';

// The Workspace menu: Service Management, Staff Management and Reports, as
// the dashboard has them.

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
  group('Service Management', () {
    test('a new service is added at the end and reaches checkout', () async {
      final c = _container();
      final before = c.read(servicesStore).length;
      final id = c.read(servicesStore.notifier).nextId();
      expect(id, 'L-08');
      await c.read(servicesStore.notifier).save(isNew: true, {
        'id': id,
        'kind': 'labour',
        'name': 'Wheel Balancing',
        'code': '998714',
        'rate': 400,
        'mrp': 400,
        'gst': 18,
        'ledger': 'gst',
        'category': 'Tyres & Alignment',
        'duration': '30 min',
      });
      final rows = c.read(servicesStore);
      expect(rows.length, before + 1);
      expect(rows.last['name'], 'Wheel Balancing');
      expect(
        c.read(workshopCatalogProvider).any((x) => x.name == 'Wheel Balancing'),
        isTrue,
      );

      await c.read(servicesStore.notifier).toggle(id);
      expect(c.read(servicesStore).last['active'], isFalse);
    });

    testWidgets('lists services, filters by category and adds one', (
      tester,
    ) async {
      final c = await _pump(tester, const ServicesScreen(pushed: true));
      expect(find.text('Service Management'), findsOneWidget);
      expect(find.text('General Service Labour'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('No services match.'), findsOneWidget);

      final ctx = tester.element(find.byType(ServicesScreen));
      openServiceForm(ctx);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Service'));
      await tester.pumpAndSettle();
      expect(find.text('Enter the service name'), findsWidgets);

      await tester.enterText(find.byType(TextField).at(0), 'wheel balancing');
      await tester.enterText(find.byType(TextField).at(2), '400');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Service'));
      await tester.pumpAndSettle();
      expect(c.read(servicesStore).last['name'], 'Wheel Balancing');
    });
  });

  group('Staff Management', () {
    test('new staff get an id, zeroed numbers and a joining entry', () {
      final c = _container();
      final s = c.read(staffStore.notifier).save({
        'name': 'Kiran Bedi',
        'shortName': 'Kiran',
        'phone': staffPhone('9876543210'),
        'role': 'Mechanic',
        'shift': staffShifts.first,
        'weeklyOff': 'Sunday',
        'invite': true,
      });
      expect(s.id, 9);
      expect(s.active, isTrue);
      expect(s.lastLogin, 'Invite sent');
      expect(s.stat('completed'), 0);
      expect(s.activity.single['title'], 'Added to the team');
      expect(s.phone, '+91 98765 43210');

      final at = c.read(staffStore.notifier).remove(s.id);
      expect(c.read(staffStore).any((x) => x.id == s.id), isFalse);
      c.read(staffStore.notifier).restore(s, at);
      expect(c.read(staffStore).last.name, 'Kiran Bedi');
    });

    test('attendance follows the weekly off and future days', () {
      final c = _container();
      final ravi = c.read(staffStore.notifier).byId(4)!;
      final marks = attendanceFor(ravi, 2026, 12, DateTime(2026, 12, 16));
      expect(marks.length, 31);
      expect(marks[16], Mark.upcoming);
      final off = staffDays.indexOf(ravi.weeklyOff);
      for (var d = 0; d < 16; d++) {
        if (DateTime(2026, 12, d + 1).weekday - 1 == off) {
          expect(marks[d], Mark.off);
        }
      }
      // Inactive staff are on leave from 29 Nov.
      final sanjay = c.read(staffStore.notifier).byId(8)!;
      final dec = attendanceFor(sanjay, 2026, 12, DateTime(2026, 12, 16));
      expect(dec.take(16).where((m) => m == Mark.present), isEmpty);
    });

    testWidgets('lists the roster, filters by role and searches', (
      tester,
    ) async {
      await _pump(tester, const StaffScreen(pushed: true));
      expect(find.text('Staff Management'), findsOneWidget);
      expect(find.text('Bhupinder Singh'), findsOneWidget);
      expect(find.text('8 STAFF MEMBERS'), findsOneWidget);

      await tester.ensureVisible(find.text('Inactive').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inactive').first);
      await tester.pumpAndSettle();
      expect(find.text('1 STAFF MEMBER'), findsOneWidget);
      expect(find.text('Sanjay Mehta'), findsOneWidget);

      await tester.ensureVisible(find.text('All').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All').first);
      await tester.pumpAndSettle();
      expect(find.text('8 STAFF MEMBERS'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'pooja');
      await tester.pumpAndSettle();
      expect(find.text('Pooja Rawat'), findsOneWidget);
      expect(find.text('Bhupinder Singh'), findsNothing);
    });

    testWidgets('the form checks the number is not already used', (
      tester,
    ) async {
      final c = await _pump(tester, const StaffFormScreen());
      final taken = c.read(staffStore).first.digits;
      await tester.enterText(find.byType(TextField).at(0), 'kiran bedi');
      await tester.enterText(find.byType(TextField).at(1), taken);
      await tester.pumpAndSettle();
      expect(find.text('Already used by another staff member'), findsOneWidget);
    });

    testWidgets('the profile opens on every section', (tester) async {
      await _pump(tester, const StaffProfileScreen(id: 4));
      expect(find.text('Ravi Shankar'), findsWidgets);
      expect(find.text('Assign Job Card'), findsOneWidget);
      for (final s in [
        'Experience & Documents',
        'Services',
        'Performance',
        'Shift Plan',
        'Attendance',
        'Work History',
        'Permissions',
      ]) {
        await tester.ensureVisible(find.text(s).first);
        await tester.tap(find.text(s).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: s);
      }
      expect(find.textContaining('allowed'), findsOneWidget);
    });

    testWidgets('Mark Leave opens the attendance calendar', (tester) async {
      await _pump(
        tester,
        const StaffProfileScreen(id: 7, section: 'attendance'),
      );
      expect(find.text('Present'), findsWidgets);
      expect(find.text('New Job Card'), findsNothing);
    });
  });

  group('Reports', () {
    testWidgets('Business Overview opens; the rest are Soon', (tester) async {
      await _pump(tester, const ReportsScreen(pushed: true));
      expect(find.text('Business Overview'), findsOneWidget);
      expect(find.text('Soon'), findsWidgets);

      await tester.enterText(find.byType(TextField).first, 'gst');
      await tester.pumpAndSettle();
      expect(find.text('GST Summary'), findsOneWidget);
      expect(find.text('Business Overview'), findsNothing);

      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Business Overview'));
      await tester.pumpAndSettle();
      expect(find.byType(BusinessOverviewScreen), findsOneWidget);
      expect(find.text('Revenue Trend'), findsOneWidget);
    });
  });
}
