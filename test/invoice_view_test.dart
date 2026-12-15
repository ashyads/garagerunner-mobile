import 'dart:convert';

import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/api/api_config.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/invoices/invoice_view_screen.dart';
import 'package:garagerunner_mobile/features/invoices/invoice_view_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

Map<String, dynamic> invoiceJson({String status = 'Generated'}) => {
  'id': 55,
  'invoiceNumber': 'INV-2026-000123456',
  'status': status,
  'statusLabel': status == 'Nullified' ? 'Nullified' : 'Partially Paid',
  'channel': 'WalkIn',
  'issueDate': '2026-12-07 10:30:00',
  'notes': 'Recheck in a week',
  'customer': {'id': 2, 'name': 'meenakshi sundaram', 'phone': '9000000001'},
  'pet': {
    'id': 9,
    'name': 'BRUNO',
    'breed': {'name': 'bernese mountain dog'},
    'species': 'DOG',
  },
  'meta': {'nullifyRemarks': 'Billed twice', 'lastInvoiceEditId': 4},
  'flowStatus': {'canEdit': true},
  'childInvoices': [
    {
      'id': 56,
      'invoiceNumber': 'INV-56',
      'balanceDue': 200,
      'status': 'Pending',
      'billingEntity': {'id': 30, 'legalName': 'Paws Pharmacy', 'isGst': true},
    },
    {
      'id': 57,
      'invoiceNumber': 'INV-57',
      'balanceDue': 0,
      // 120 of line discount + 100 of the overall discount.
      'discountTotal': 220,
      'status': 'Completed',
      'billingEntity': {'id': 31, 'tradeName': 'Paws Clinic'},
    },
  ],
  'details': [
    {
      'id': 1,
      'modelType': 'Service',
      'name': 'general consultation',
      'quantity': 2,
      'unitPrice': 600,
      'appliedDiscountScale': 10,
      'discountType': 'PERCENTAGE',
      'billingEntity': {'id': 31},
      'meta': {'sacCode': '998314', 'teamMemberId': 7},
    },
    {
      'id': 2,
      'modelType': 'Product',
      'name': 'Drontal Plus',
      'quantity': 3,
      'unitPrice': 100,
      'appliedDiscountScale': 50,
      'discountType': 'FIXED',
      'taxRatePercent': 18,
      'billingEntity': {'id': 30},
      'meta': {'hsnCode': '3004'},
    },
  ],
  'advanceApplications': [
    {'id': 1, 'billingEntityId': 31, 'amount': 80},
  ],
  'payments': [
    {
      'id': 101,
      'status': 'completed',
      'amountPaid': 500,
      'paymentSourceId': 5,
      'paymentSourceNickname': 'Counter UPI',
      'billingEntityId': 31,
      'transactionReference': 'UTR123',
      'collectionStrategy': 'SEPARATE',
    },
    {
      'id': 102,
      'status': 'voided',
      'amountPaid': 50,
      'paymentMode': 'Cash',
      'billingEntityId': 30,
    },
    {
      'id': 103,
      'status': 'refunded',
      'amountPaid': 40,
      'paymentMethod': 'Cash Refund',
    },
    {
      'id': 104,
      'status': 'completed',
      'amountPaid': -30,
      'paymentMethod': 'Credit Note',
    },
    {
      'id': 105,
      'status': 'completed',
      'amountPaid': 70,
      'paymentSourceId': 6,
      'collectionStrategy': 'COMBINED',
      'receivingEntity': {'id': 30},
      'allocations': [
        {'billingEntityId': 30, 'amount': 30},
        {'billingEntityId': 31, 'amount': 40},
      ],
    },
  ],
};

Map<String, dynamic> taxAccountsJson() => {
  'success': true,
  'data': {
    'accounts': [
      {
        'id': 30,
        'legalName': 'Paws Pharmacy',
        'isGst': true,
        'paymentSources': [
          {
            'id': 6,
            'paymentModeId': 2,
            'nickname': 'Pharmacy UPI',
            'paymentModeName': 'UPI',
          },
        ],
      },
      {
        'id': 31,
        'legalName': 'Paws Clinic',
        'paymentSources': [
          {
            'id': 5,
            'paymentModeId': 2,
            'nickname': 'Counter UPI',
            'paymentModeName': 'UPI',
          },
          {
            'id': 8,
            'paymentModeId': 1,
            'nickname': 'Front Desk Cash',
            'paymentModeName': 'Cash',
          },
          {
            'id': 9,
            'paymentModeId': 1,
            'nickname': 'Old till',
            'paymentModeName': 'Cash',
            'isActive': false,
          },
        ],
      },
      // Nothing on this invoice is billed here; it still shows.
      {'id': 40, 'legalName': 'Paws Grooming'},
    ],
  },
};

void main() {
  test('an invoice reads entities, lines, payments and totals', () {
    final v = invoiceViewFromJson(invoiceJson());

    expect(v.number, 'INV-56, #INV-57');
    expect(v.clientName, 'Meenakshi Sundaram');
    expect(v.petName, 'Bruno');
    expect(v.petBreed, 'Bernese Mountain Dog');
    expect(v.channel, 'Walk In');
    expect(v.displayStatus, 'Partially Paid');
    expect(v.nullified, isFalse);
    expect(v.readOnly, isFalse);
    expect(v.flowCanEdit, isTrue);
    expect(v.hasEditHistory, isTrue);

    final [pharmacy, clinic] = v.entities;
    expect(pharmacy.name, 'Paws Pharmacy');
    expect(pharmacy.isGst, isTrue);
    expect(clinic.name, 'Paws Clinic');
    expect(clinic.advanceApplied, 80);

    // 2 × 600 less 10% = 1080; 3 × 100 less a fixed 50 = 250.
    expect(v.linesOf(clinic).single.name, 'General Consultation');
    expect(v.subtotalOf(clinic), 1080);
    expect(v.discountOf(clinic), 100);
    expect(v.totalOf(clinic), 980);
    expect(v.totalOf(pharmacy), 250);
    expect(v.overallDiscount, 100);
    expect(v.discountTarget, 'Apply to Paws Clinic');
    expect(v.dueTarget, 'Apply to Paws Pharmacy');
    final consult = v.linesOf(clinic).single;
    expect(consult.hsn, '998314');
    expect(consult.mrp, 600);
    expect(consult.gross, 1200);
    // Exempt ledger: net is the total; on a GST ledger GST comes out.
    expect(consult.net(false), 1080);
    final drontal = v.linesOf(pharmacy).single;
    expect(drontal.net(true), closeTo(211.86, 0.01));
    expect(v.visitDate, isNotNull);
    expect(v.visitTime!.toUtc().hour, 10);
    expect(v.linesOf(pharmacy).single.hsn, '3004');
    expect(v.total, 1230);
    expect(v.grandTotal, 1150);
    expect(v.due, 200);

    final [upi, cash, refund, credit, combined] = v.payments;
    expect(upi.label, 'Counter UPI payment');
    expect(upi.entityIds, {31});
    expect(upi.reference, 'UTR123');
    expect(cash.voided, isTrue);
    expect(refund.label, 'Cash Refund');
    expect(refund.amount, -40);
    expect(credit.amount, 30);
    expect(combined.combined, isTrue);
    expect(combined.entityIds, {30, 31});
  });

  test('a date-only issue date keeps the day and takes the creation time', () {
    final v = invoiceViewFromJson(
      invoiceJson()
        ..['issueDate'] = '2026-12-07'
        ..['createdAt'] = '2026-12-07 04:15:00',
    );
    expect(v.visitDate, DateTime(2026, 12, 7));
    expect(v.visitTime!.toUtc(), DateTime.utc(2026, 12, 7, 4, 15));
  });

  test('prepaid lines carry no discount', () {
    final j = invoiceJson();
    final first = (j['details'] as List).first as Map;
    first['isPrepaid'] = true;
    final v = invoiceViewFromJson(j);
    final line = v.lines.first;
    expect(line.prepaid, isTrue);
    expect(line.discountAmount, 0);
    expect(line.total, 1200);
  });

  test('a nullified invoice is read-only with its reason', () {
    final v = invoiceViewFromJson(invoiceJson(status: 'Nullified'));
    expect(v.nullified, isTrue);
    expect(v.readOnly, isTrue);
    expect(v.displayStatus, 'Nullified');
    expect(v.nullifyReason, 'Billed twice');
  });

  test('every child invoice nullified makes the invoice read-only', () {
    final j = invoiceJson();
    for (final c in j['childInvoices'] as List) {
      (c as Map)['status'] = 'Nullified';
    }
    final v = invoiceViewFromJson(j);
    expect(v.nullified, isFalse);
    expect(v.readOnly, isTrue);
  });

  test('every endpoint lives in Endpoints', () {
    expect(Endpoints.workspace('3'), '/api/workspaces/3');
    expect(
      Endpoints.voidAndReplacePayment('3', 55, 101),
      '/api/workspaces/3/invoices/55/payments/101/void-and-replace',
    );
    expect(
      Endpoints.petLifeStatusImpact('3', 2, 9),
      '/api/workspaces/3/customers/2/pets/9/life-status/impact',
    );
    expect(
      Endpoints.customerAdvanceBalance('3', 2),
      '/api/v1/workspaces/3/customers/2/advances/balance',
    );
    expect(Endpoints.noRefresh, contains(Endpoints.refresh));
  });

  test('Correct source voids and replaces, then reloads', () async {
    var loads = 0;
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/workspaces/3/invoices/55': (_) {
        loads++;
        return ok({'success': true, 'data': invoiceJson()});
      },
      'GET /api/workspaces/3/tax-accounts': (_) => ok(taxAccountsJson()),
      'POST /api/workspaces/3/invoices/55/payments/101/void-and-replace': (_) =>
          ok({'success': true}),
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await LocalSession(prefs).save('9876543210', user: userJson());
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    addTearDown(container.dispose);
    final provider = invoiceViewStore(55);
    final sub = container.listen(provider, (_, _) {});
    addTearDown(sub.close);

    final store = container.read(provider.notifier);
    await store.load();
    final s = container.read(provider);
    expect(s.error, isNull);
    expect([for (final e in s.allEntities) e.id], [30, 31, 40]);
    expect(s.invoice!.linesOf(s.allEntities.last), isEmpty);
    expect(s.invoice!.totalOf(s.allEntities.last), 0);
    final upi = s.invoice!.payments.first;
    // Only the active sources of the entity the payment went to.
    expect([for (final x in s.sourcesFor(upi)) x.id], [5, 8]);
    final combined = s.invoice!.payments.last;
    expect([for (final x in s.sourcesFor(combined)) x.id], [6, 5, 8]);

    expect(
      await store.correctSource(upi, sourceId: 8, reason: '  '),
      contains('correction reason'),
    );
    final before = loads;
    final err = await store.correctSource(
      upi,
      sourceId: 8,
      reason: ' Wrong till ',
      reference: 'UTR999',
    );
    expect(err, isNull);
    expect(loads, before + 1);

    final sent = server.calls.singleWhere(
      (c) => c.path.endsWith('/void-and-replace'),
    );
    expect(sent.method, 'POST');
    final body = sent.data is String
        ? jsonDecode(sent.data as String)
        : sent.data;
    expect(body, {
      'paymentSourceId': 8,
      'reason': 'Wrong till',
      'transactionReference': 'UTR999',
    });
  });

  testWidgets('the invoice view fits a phone', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    // A three-button navigation bar, 48 logical px tall.
    tester.view.padding = const FakeViewPadding(bottom: 48 * 2.8);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48 * 2.8);
    addTearDown(tester.view.reset);

    final user = userJson(
      permissions: ['invoices.manage.all', 'invoices.edit', 'invoices.share'],
    );
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/auth/me': (_) => ok({'success': true, 'data': user}),
      'GET /api/workspaces/3/invoices/55': (_) =>
          ok({'success': true, 'data': invoiceJson()}),
      'GET /api/workspaces/3/tax-accounts': (_) => ok(taxAccountsJson()),
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await LocalSession(prefs).save('9876543210', user: user);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          apiClientProvider.overrideWithValue(client(server)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const InvoiceViewScreen(invoiceId: 55),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 1));
      if (find.text('#INV-56, #INV-57').evaluate().isNotEmpty) break;
    }

    expect(tester.takeException(), isNull);
    expect(find.text('#INV-56, #INV-57'), findsOneWidget);
    expect(find.text('VISIT DATE'), findsOneWidget);
    expect(find.text('Walk In'), findsOneWidget);
    expect(find.text('COMMENT / NOTES'), findsOneWidget);
    expect(find.text('Recheck in a week'), findsOneWidget);
    final list = find.byType(Scrollable).first;
    Future<void> reach(String text) =>
        tester.scrollUntilVisible(find.text(text), 300, scrollable: list);
    await reach('No items on this ledger.');
    expect(find.text('Paws Grooming'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('General Consultation'),
      -300,
      scrollable: list,
    );
    expect(find.text('998314'), findsOneWidget);
    expect(find.text('GROSS ₹1,200.00'), findsOneWidget);
    await reach('PAYMENT COMMAND CENTER');
    await reach('OVERALL DISCOUNT');
    expect(find.text('Apply to Paws Clinic'), findsOneWidget);
    await reach('PAYMENTS');
    await tester.drag(list, const Offset(0, -200));
    await tester.pump();
    // UPI (separate) and the combined payment can be corrected; voided,
    // refunded and source-less ones can't.
    expect(find.text('Correct source'), findsNWidgets(2));
    // Pinned at the bottom: history on the left, edit on the right.
    final history = find.text('View Edit History');
    final edit = find.text('Edit Invoice');
    expect(history, findsOneWidget);
    expect(edit, findsOneWidget);
    expect(tester.getCenter(history).dx, lessThan(tester.getCenter(edit).dx));
    expect(
      tester.getCenter(history).dy,
      moreOrLessEquals(tester.getCenter(edit).dy, epsilon: 1),
    );
    const navTop = 2412 / 2.8 - 48;
    expect(tester.getRect(edit).bottom, lessThanOrEqualTo(navTop));
    expect(tester.takeException(), isNull);

    // Share and Print live in the PDF preview now: one Preview button.
    expect(find.text('Preview'), findsOneWidget);
    expect(find.byTooltip('Print Invoice'), findsNothing);

    // The Share sheet's last channel sits above the navigation bar.
    // (Opened the way the list's Send does, in a fresh app.)
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          apiClientProvider.overrideWithValue(client(server)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const InvoiceViewScreen(invoiceId: 55, share: true),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('Send on FurrCrew App').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text('Send on FurrCrew App')).bottom,
      lessThanOrEqualTo(navTop - 20),
    );
    expect(tester.takeException(), isNull);
  });
}
