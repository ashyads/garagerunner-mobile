import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/data/garage_data.dart';
import 'package:garagerunner_mobile/garage/data/garage_models.dart';
import 'package:garagerunner_mobile/garage/data/garage_stores.dart';
import 'package:garagerunner_mobile/garage/data/job_board_store.dart';
import 'package:garagerunner_mobile/garage/job_cards/job_card_detail_screen.dart';
import 'package:garagerunner_mobile/garage/job_cards/job_card_form.dart';
import 'package:garagerunner_mobile/garage/job_cards/job_cards_screen.dart';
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
  test('sample records load, and new job cards get the next number', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final data = c.read(garageDataProvider);
    expect(c.read(jobCardsStore), hasLength(7));
    expect(data.services.map((s) => s.short), contains('Brake Service'));
    expect(data.jobManagers, isNotEmpty);
    expect(data.channels, contains('Walk-in'));
    expect(formatInr(124500), '₹1,24,500');

    final store = c.read(jobCardsStore.notifier);
    expect(store.nextNo(), 'JC-008');
    final card = store.create(
      vehicle: 'Hyundai Creta',
      plate: 'HR 26 DQ 5551',
      customer: 'Rajesh Kumar',
      service: 'Brake Service',
      manager: 'Unassigned',
      estimatedCost: '₹800',
      priority: JobPriority.medium,
    );
    expect(card.id, 'JC-008');
    expect(card.status, JobCardStatus.received);
    expect(c.read(jobCardsStore).first.id, 'JC-008');
  });

  testWidgets('Job Cards filters by status and search', (tester) async {
    final c = await _pump(tester, const JobCardsScreen());
    expect(find.text('Open Job Cards'), findsOneWidget);
    expect(find.text('7 JOB CARDS'), findsOneWidget);

    // One card is Checked In (received).
    await tester.tap(find.text('Checked In').first);
    await tester.pumpAndSettle();
    expect(find.text('1 JOB CARD'), findsOneWidget);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    final first = c.read(jobCardsStore).first;
    await tester.enterText(find.byType(TextField), first.id);
    await tester.pumpAndSettle();
    expect(find.text('1 JOB CARD'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('No job cards match'), findsOneWidget);
  });

  testWidgets('New Job Card needs an owner, vehicle and work, then opens', (
    tester,
  ) async {
    final c = await _pump(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => openJobCardForm(context, customerId: 1002),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Priya Sharma has one vehicle on file, so it's picked for her.
    expect(find.text('Priya Sharma'), findsWidgets);
    expect(find.text('Add a concern or service to continue'), findsOneWidget);

    // Services are picked in a sheet, with the total and Add Service below.
    final add = find.text('Add Services');
    await tester.scrollUntilVisible(add, 300, scrollable: _form);
    await tester.pumpAndSettle();
    expect(find.text('Brake Service'), findsNothing);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('No services picked'), findsOneWidget);
    // Add Service does nothing until a service is ticked.
    await tester.tap(find.text('Add Service'));
    await tester.pumpAndSettle();
    expect(find.text('No services picked'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'brake');
    await tester.pumpAndSettle();
    expect(find.text('General Service'), findsNothing);
    await tester.tap(find.text('Brake Service'));
    await tester.pumpAndSettle();
    expect(find.text('₹800'), findsWidgets);
    expect(find.textContaining('1 service ·'), findsOneWidget);
    await tester.tap(find.text('Add Service'));
    await tester.pumpAndSettle();
    expect(find.text('Brake Service'), findsOneWidget);
    expect(find.text('Change Services'), findsOneWidget);
    expect(find.text('Ready to save'), findsOneWidget);
    expect(find.text('Estimate for 1 service'), findsOneWidget);
    await tester.tap(find.text('Create Job Card'));
    await tester.pumpAndSettle();

    final card = c.read(jobCardsStore).first;
    expect(card.id, 'JC-008');
    expect(card.customer, 'Priya Sharma');
    expect(card.service, 'Brake Service');
    expect(card.estimatedCost, '₹800');
    expect(find.text('JC-008 opened for ${card.plate}'), findsOneWidget);
  });

  testWidgets('Edit Job Card moves a board job to another stage', (
    tester,
  ) async {
    late ProviderContainer c;
    c = await _pump(
      tester,
      Consumer(
        builder: (context, ref, _) => Center(
          child: TextButton(
            onPressed: () => openJobCardForm(
              context,
              boardJob: ref.read(jobBoardStore)[JobStage.received]!.first,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    final job = c.read(jobBoardStore)[JobStage.received]!.first;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Edit ${job.jobNo}'), findsOneWidget);

    final status = find.text('Received');
    await tester.scrollUntilVisible(status, 300, scrollable: _form);
    await tester.pumpAndSettle();
    await tester.tap(status);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ready').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(c.read(jobBoardStore)[JobStage.ready]!.first.id, job.id);
    expect(find.text('${job.jobNo} updated'), findsOneWidget);
  });

  testWidgets('a job card opens its details; Edit opens Save / Cancel', (
    tester,
  ) async {
    final c = await _pump(tester, const JobCardsScreen());
    final first = c.read(jobCardsStore).first;
    await tester.tap(find.text(first.vehicle).first);
    await tester.pumpAndSettle();

    expect(find.byType(JobCardDetailScreen), findsOneWidget);
    expect(find.text(first.id), findsWidgets);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Checkout'), findsOneWidget);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit ${first.id}'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(JobCardDetailScreen), findsOneWidget);
  });
}
