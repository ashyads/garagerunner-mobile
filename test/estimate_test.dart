import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/core/widgets/app_button.dart';
import 'package:garagerunner_mobile/garage/data/garage_data.dart';
import 'package:garagerunner_mobile/garage/data/garage_models.dart';
import 'package:garagerunner_mobile/garage/data/job_board_store.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_pdf.dart';
import 'package:garagerunner_mobile/garage/today/estimate_data.dart';
import 'package:garagerunner_mobile/garage/today/today_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('the job\'s work fills the estimate, as on the web', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final catalog = c.read(garageDataProvider).catalog;
    List<String> names(String work) => [
      for (final l in suggestLines(work, catalog)) l.item.name,
    ];

    expect(names('Clutch replacement'), [
      'Clutch Overhaul Labour',
      'Clutch Plate Kit',
    ]);
    expect(names('Periodic service – 40,000 km'), [
      'General Service Labour',
      'Engine Oil 5W-30 (3.5 L)',
      'Oil Filter',
    ]);
    expect(names('Something odd'), ['Diagnostics Scan']);

    final t = estimateTotals(suggestLines('Clutch replacement', catalog));
    expect(t.subtotal, 10900);
    expect(t.gst, 2702);
    expect(t.total, 13602);
  });

  testWidgets('Estimate Ready opens Send Estimate; sending notes the job', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    // The phone's link opener: note what it was asked to open.
    final opened = <String>[];
    const channel = MethodChannel('crew/pdf');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'openLink') opened.add('${call.arguments['url']}');
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [garageDataOverride],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: TodayScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('In The Bay').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('In The Bay').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Clutch replacement'));
    await tester.pumpAndSettle();
    final y = tester.getCenter(find.text('Clutch replacement')).dy;
    final below = find
        .text('Estimate Ready')
        .evaluate()
        .where(
          (e) =>
              (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy > y,
        );
    final button = below.reduce(
      (a, b) =>
          (a.renderObject! as RenderBox).localToGlobal(Offset.zero).dy <
              (b.renderObject! as RenderBox).localToGlobal(Offset.zero).dy
          ? a
          : b,
    );
    await tester.tap(find.byElementPredicate((e) => e == button));
    await tester.pumpAndSettle();

    expect(find.text('Send Estimate'), findsWidgets);
    expect(find.text('EST-2039'), findsOneWidget);
    expect(find.text('Clutch Plate Kit'), findsOneWidget);
    expect(find.text('Ready to send ₹13,602'), findsOneWidget);

    await tester.tap(find.widgetWithText(AppButton, 'Send Estimate'));
    await tester.pumpAndSettle();
    expect(find.text('EST-2039'), findsNothing);
    expect(
      opened.single,
      startsWith('https://wa.me/919988766554?text=Hi%20Arjun'),
    );

    final c = ProviderScope.containerOf(
      tester.element(find.byType(TodayScreen)),
    );
    final job = c.read(jobBoardStore)[JobStage.estimateReady]!.first;
    expect(job.jobNo, 'JC-2039');
    expect(job.note, 'Estimate ₹13,602 sent on WhatsApp');
    expect(c.read(estimatesStore)['EST-2039'], isNotNull);
  });

  testWidgets('the estimate PDF is made', (tester) async {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final data = c.read(garageDataProvider);
    final job = data.jobs[JobStage.inProgress]!.firstWhere(
      (j) => j.jobNo == 'JC-2039',
    );
    final d = EstimateDoc(
      no: estimateNo(job),
      job: job,
      lines: suggestLines(job.service, data.catalog),
      date: DateTime(2026, 12, 15),
      validDays: 7,
      phone: '9988766554',
    );
    expect(d.validTillText, '22 Dec 2026');
    final bytes = await tester.runAsync(
      () => estimatePdf(d, GarageFirm.of(data)),
    );
    expect(String.fromCharCodes(bytes!.take(5)), '%PDF-');
  });
}
