import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/clients/clients_screen.dart';
import 'package:garagerunner_mobile/features/documents/pdf_store.dart';
import 'package:garagerunner_mobile/features/invoices/invoice_view_store.dart';
import 'package:garagerunner_mobile/features/invoices/receipt_view_screen.dart';
import 'package:garagerunner_mobile/features/invoices/receipt_view_store.dart';
import 'package:garagerunner_mobile/garage/customers/customer_detail_screen.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_invoices.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_pdf.dart';
import 'package:garagerunner_mobile/garage/vehicles/vehicle_detail_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

/// The overrides main.dart sets for invoices and receipts.
List<Override> _garage(List<String> fetched) => [
  garageDataOverride,
  invoiceViewSeedProvider.overrideWith(
    (ref) => ref.watch(garageInvoiceViewSeed),
  ),
  receiptViewSeedProvider.overrideWith(
    (ref) => ref.watch(garageReceiptViewSeed),
  ),
  pdfDownloaderProvider.overrideWith(
    (ref) => garagePdfDownloader(ref, (url) async {
      fetched.add(url);
      return const [];
    }),
  ),
  profileLinksProvider.overrideWithValue((
    client: openCustomer,
    pet: (context, _, vehicleId) => openVehicle(context, vehicleId),
  )),
  shareChannelsProvider.overrideWithValue(const [
    ShareChannel.sms,
    ShareChannel.email,
    ShareChannel.whatsApp,
  ]),
];

/// How many pages a PDF from the writer has.
int _pages(List<int> pdf) =>
    RegExp(r'/Type /Page\b').allMatches(latin1.decode(pdf)).length;

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('amounts in words use Indian numbering', () {
    expect(
      rupeesInWords(6041.6),
      'Rupees Six Thousand Forty One and Sixty Paise Only',
    );
    expect(rupeesInWords(1250000), 'Rupees Twelve Lakh Fifty Thousand Only');
    expect(rupeesInWords(0), 'Rupees Zero Only');
  });

  test('invoices and receipts carry phone-made PDF links', () {
    final c = ProviderContainer(overrides: _garage([]));
    addTearDown(c.dispose);
    final inv = c.read(invoiceViewSeedProvider)!(1045)!;
    expect(inv.pdf, 'garage://invoice/1045');
    expect(inv.entityPdfs.values, [
      'garage://invoice/1045?ledger=1',
      'garage://invoice/1045?ledger=2',
    ]);
    expect(inv.shareable, isTrue);
    expect(inv.clientEmail, isNotEmpty);

    final row = receiptRowsOf(c.read(garageBillsProvider)).first;
    final r = c.read(receiptViewSeedProvider)!(receiptKeyOf(row))!;
    expect(r.pdf, 'garage://receipt/${row.id}');
    expect(r.showPets, isTrue);
    expect(r.pets.single.name, 'Hyundai Creta');
    expect(r.shareOption(ShareChannel.whatsApp).available, isTrue);
  });

  testWidgets('the downloader makes the PDFs on the phone', (tester) async {
    final fetched = <String>[];
    final c = ProviderContainer(overrides: _garage(fetched));
    addTearDown(c.dispose);
    final download = c.read(pdfDownloaderProvider);
    await tester.runAsync(() async {
      // Both ledgers, one page each; or one ledger alone.
      final both = await download('garage://invoice/1045');
      expect(latin1.decode(both.take(5).toList()), '%PDF-');
      expect(_pages(both), 2);
      expect(_pages(await download('garage://invoice/1045?ledger=2')), 1);

      final row = receiptRowsOf(c.read(garageBillsProvider)).first;
      final receipt = await download('garage://receipt/${row.id}');
      expect(_pages(receipt), 1);
      expect(latin1.decode(receipt).trimRight().endsWith('%%EOF'), isTrue);

      // Anything else still goes over the internet.
      await download('https://example.com/a.pdf');
    });
    expect(fetched, ['https://example.com/a.pdf']);
  });

  testWidgets('a receipt opens the customer and vehicle in GarageRunner', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    final c = ProviderContainer(overrides: _garage([]));
    addTearDown(c.dispose);
    final row = receiptRowsOf(c.read(garageBillsProvider)).first;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: ReceiptViewScreen(receipt: receiptKeyOf(row)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Hyundai Creta'), findsWidgets);
    expect(find.text('VEHICLES'), findsOneWidget);

    // Share to Client: SMS, Email, WhatsApp (no app push); a send ticks.
    await tester.runAsync(
      () => c
          .read(receiptViewStore(receiptKeyOf(row)).notifier)
          .share(ShareChannel.whatsApp),
    );
    expect(
      c.read(receiptViewStore(receiptKeyOf(row))).shared,
      contains(ShareChannel.whatsApp),
    );
    unawaited(
      openReceiptShare(
        tester.element(find.byType(ReceiptViewScreen)),
        receiptKeyOf(row),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Send on WhatsApp'), findsOneWidget);
    expect(find.text('Send on FurrCrew App'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // The visit card's link opens the vehicle; the customer's, the owner.
    final links = find.text('View Profile →');
    expect(links, findsWidgets);
    await tester.tap(links.last);
    await tester.pumpAndSettle();
    expect(find.byType(VehicleDetailScreen), findsOneWidget);
    expect(find.textContaining('not associated'), findsNothing);
    Navigator.of(tester.element(find.byType(VehicleDetailScreen))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Profile →').first);
    await tester.pumpAndSettle();
    expect(find.byType(CustomerDetailScreen), findsOneWidget);
  });
}
