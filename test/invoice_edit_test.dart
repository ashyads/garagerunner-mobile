import 'dart:convert';

import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/core/widgets/swipe_button.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_screen.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_store.dart';
import 'package:garagerunner_mobile/features/invoices/invoice_view_store.dart';
import 'package:garagerunner_mobile/features/invoices/receipt_view_store.dart'
    show ShareChannel;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

/// A generated invoice: a 10% off grooming (450) on the clinic and a
/// shampoo (180) on the pharmacy. 305 + 180 paid, 100 left due.
Map<String, dynamic> editInvoiceJson({bool workflow = true}) => {
  'id': 70,
  'invoiceNumber': 'INV-70',
  'status': 'Generated',
  'issueDate': '2026-12-07 10:00:00',
  'appointment': {'id': 55},
  'editWorkflowAvailable': workflow,
  'customer': {'id': 2, 'name': 'Meera', 'email': 'meera@example.com'},
  'childInvoices': [
    {
      'id': 71,
      'balanceDue': 0,
      'billingEntity': {'id': 30, 'legalName': 'Paws Pharmacy', 'isGst': true},
    },
    {
      'id': 72,
      'balanceDue': 100,
      'billingEntity': {'id': 31, 'legalName': 'Paws Clinic'},
    },
  ],
  'details': [
    {
      'modelType': 'AppointmentDetail',
      'modelId': 11,
      'name': 'Grooming',
      'quantity': 1,
      'unitPrice': 450,
      'appliedDiscountScale': 10,
      'discountType': 'PERCENTAGE',
      'billingEntity': {'id': 31},
    },
    {
      'modelType': 'AppointmentProduct',
      'modelId': 21,
      'name': 'Shampoo',
      'quantity': 1,
      'unitPrice': 180,
      'billingEntity': {'id': 30},
      'meta': {'hsnCode': '3305'},
    },
  ],
  'payments': [
    {
      'id': 1,
      'status': 'completed',
      'amountPaid': 305,
      'paymentMode': 'Cash',
      'billingEntityId': 31,
    },
    {
      'id': 2,
      'status': 'completed',
      'amountPaid': 180,
      'paymentMode': 'UPI',
      'billingEntityId': 30,
    },
    // Voided money isn't counted.
    {
      'id': 3,
      'status': 'voided',
      'amountPaid': 999,
      'paymentMode': 'Cash',
      'billingEntityId': 31,
    },
  ],
  'documents': [
    {
      'documentType': 'INVOICE',
      'invoiceId': 70,
      'downloadUrl': 'https://files.test/inv-70.pdf',
    },
    {
      'documentType': 'CHILD_INVOICE',
      'invoiceId': 72,
      'downloadUrl': 'https://files.test/inv-72.pdf',
    },
    {'documentType': 'PRESCRIPTION', 'invoiceId': 70},
  ],
};

Map<String, dynamic> checkoutJson() => {
  'startDate': '2026-12-07T10:00:00',
  'channel': 'WalkIn',
  'customer': {
    'id': 2,
    'name': 'Meera',
    'pets': [
      {'id': 1, 'name': 'Bruno'},
    ],
  },
  'pet': {'id': 1, 'name': 'Bruno'},
  'details': [
    {
      'id': 11,
      'price': 500,
      'quantity': 1,
      'service': {'id': 5, 'name': 'Grooming', 'price': 500},
      'billingEntity': {'id': 31},
    },
  ],
  'products': [
    {
      'id': 21,
      'price': 200,
      'quantity': 1,
      'product': {'id': 900, 'name': 'Shampoo', 'price': 200},
      'billingEntity': {'id': 30},
    },
  ],
};

Map<String, dynamic> body(RequestOptions r) =>
    (r.data is String ? jsonDecode(r.data as String) : r.data)
        as Map<String, dynamic>;

Future<(ProviderContainer, FakeServer)> setUpEdit({
  bool workflow = true,
  Map<String, dynamic> Function()? preview,
}) async {
  final server = FakeServer({
    'GET /api/auth/csrf': csrf,
    'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
    'GET /api/workspaces/3/invoices/70': (_) =>
        ok({'success': true, 'data': editInvoiceJson(workflow: workflow)}),
    'GET /api/workspaces/3/appointments/55/checkout': (_) =>
        ok({'success': true, 'data': checkoutJson()}),
    'GET /api/workspaces/3/tax-accounts': (_) => ok({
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
          {'id': 31, 'legalName': 'Paws Clinic'},
        ],
      },
    }),
    'POST /api/public/masters': (_) => ok({
      'success': true,
      'data': [
        {'id': 1, 'name': 'Cash'},
        {'id': 2, 'name': 'UPI'},
        {'id': 9, 'name': 'FurrCrew App'},
      ],
    }),
    'POST /api/workspaces/3/invoices/70/edit-preview': (_) => ok({
      'success': true,
      'data':
          preview?.call() ??
          {
            'version': 'v7',
            'fingerprint': 'f7',
            'changeCategory': 'REVIEW_REQUIRED',
            'readyToConfirm': true,
            'entities': const [],
          },
    }),
    'POST /api/workspaces/3/invoices/70/edit-confirm': (_) => ok({
      'success': true,
      'data': {'id': 70, 'invoiceNumber': 'INV-70'},
    }),
    'PUT /api/workspaces/3/invoices/70': (_) => ok({'success': true}),
    'PUT /api/workspaces/3/invoices/70/share': (_) => ok({'success': true}),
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
  final sub = container.listen(checkoutStore, (_, _) {});
  addTearDown(sub.close);
  return (container, server);
}

void main() {
  test('editing an invoice fills checkout with what it saved', () async {
    final (container, _) = await setUpEdit();
    await container.read(checkoutStore.notifier).loadInvoiceEdit(70);
    final s = container.read(checkoutStore);

    final e = s.editing!;
    expect(e.error, isNull);
    expect(e.loading, isFalse);
    expect(e.workflow, isTrue);
    expect(e.finalized, isTrue);
    expect(e.appointmentId, 55);
    expect(e.paid, {31: 305, 30: 180});
    expect(e.priorDue, 100);
    expect(e.issueDay, '2026-12-07');
    expect(s.fromAppointment, isTrue);
    expect(s.customer!.name, 'Meera');

    // The invoice's price and discount, not the appointment's.
    final grooming = s.items.singleWhere((i) => i.name == 'Grooming');
    expect(grooming.rate, 450);
    expect(grooming.discount, 10);
    expect(grooming.discountType, DiscountType.percentage);
    expect(grooming.ledgerId, 31);
    final shampoo = s.items.singleWhere((i) => i.name == 'Shampoo');
    expect(shampoo.rate, 180);
    expect(shampoo.hsn, '3305');

    // Paid earlier counts against the totals; the old due is what's left.
    final clinic = s.calcs.singleWhere((c) => c.ledger.id == 31);
    expect(clinic.total, 405);
    expect(clinic.paid, 305);
    expect(clinic.remainder, 100);
    final pharmacy = s.calcs.singleWhere((c) => c.ledger.id == 30);
    expect(pharmacy.remainder, 0);
    expect(s.editExcess, isEmpty);
    // No extra advance while editing.
    expect(s.canApplyAdvance, isFalse);
  });

  test('a cheaper edit leaves money paid beyond the new total', () async {
    final (container, _) = await setUpEdit();
    final store = container.read(checkoutStore.notifier);
    await store.loadInvoiceEdit(70);
    final shampoo = container
        .read(checkoutStore)
        .items
        .singleWhere((i) => i.name == 'Shampoo');
    store.updateItem(shampoo.id, (i) => i.copyWith(rate: 150));
    expect(container.read(checkoutStore).editExcess, {30: 30});
  });

  test('Update Invoice reviews, then confirms', () async {
    final (container, server) = await setUpEdit();
    final store = container.read(checkoutStore.notifier);
    await store.loadInvoiceEdit(70);
    final res = await store.saveEdit();
    expect(res.error, isNull);
    expect(res.saved, isTrue);
    // Saved: checkout is fresh again.
    expect(container.read(checkoutStore).editing, isNull);

    final preview = body(
      server.calls.singleWhere((c) => c.path.endsWith('/edit-preview')),
    );
    expect(preview['method'], 'EDIT_IN_PLACE');
    expect(preview['checkoutEditor'], isTrue);
    expect(preview['explicitDueEntityIds'], isEmpty);
    final invoice = preview['invoice'] as Map<String, dynamic>;
    // Same day: the issue date isn't resent.
    expect(invoice.containsKey('invoiceDate'), isFalse);
    expect(invoice['appointmentId'], 55);
    expect(invoice['petId'], 1);
    expect(invoice['paymentModeId'], isNull);
    final children = invoice['childInvoices'] as List;
    final clinic =
        children.singleWhere((c) => c['billingEntityId'] == 31) as Map;
    expect(clinic['services'].single['price'], 450);
    expect(clinic['services'].single['appliedDiscountScale'], 10);

    final confirm = body(
      server.calls.singleWhere((c) => c.path.endsWith('/edit-confirm')),
    );
    expect(confirm['expectedVersion'], 'v7');
    expect(confirm['previewFingerprint'], 'f7');
    expect(confirm['requestId'], preview['requestId']);
  });

  test('a review that needs a decision comes back to show', () async {
    final (container, server) = await setUpEdit(
      preview: () => {
        'version': 'v8',
        'fingerprint': 'f8',
        'changeCategory': 'REVIEW_REQUIRED',
        'readyToConfirm': false,
        'validationMessages': ['Choose how to return 30.00 for Paws Pharmacy'],
        'entities': [
          {
            'billingEntityId': 30,
            'name': 'Paws Pharmacy',
            'previousTotal': 180,
            'total': 150,
            'paymentsKept': 150,
            'excess': 30,
          },
        ],
      },
    );
    final store = container.read(checkoutStore.notifier);
    await store.loadInvoiceEdit(70);
    var res = await store.saveEdit();
    expect(res.saved, isFalse);
    expect(res.review!.entities.single.excess, 30);
    expect(res.review!.validationMessages, hasLength(1));
    expect(server.paths.where((p) => p.endsWith('/edit-confirm')), isEmpty);
    expect(container.read(checkoutStore).generating, isFalse);

    res = await store.saveEdit(
      excess: [
        {'billingEntityId': 30, 'disposition': 'CLIENT_ADVANCE', 'amount': 30},
      ],
    );
    final last = body(
      server.calls.lastWhere((c) => c.path.endsWith('/edit-preview')),
    );
    expect((last['invoice'] as Map)['excessResolutions'], [
      {'billingEntityId': 30, 'disposition': 'CLIENT_ADVANCE', 'amount': 30},
    ]);
  });

  test('nothing changed says so', () async {
    final (container, server) = await setUpEdit(
      preview: () => {
        'version': 'v1',
        'fingerprint': 'f1',
        'changeCategory': 'NONE',
        'readyToConfirm': true,
      },
    );
    final store = container.read(checkoutStore.notifier);
    await store.loadInvoiceEdit(70);
    final res = await store.saveEdit();
    expect(res.error, contains('Nothing has changed'));
    expect(server.paths.where((p) => p.endsWith('/edit-confirm')), isEmpty);
    expect(container.read(checkoutStore).editing, isNotNull);
  });

  test('without the edit workflow the invoice is updated in place', () async {
    final (container, server) = await setUpEdit(workflow: false);
    final store = container.read(checkoutStore.notifier);
    await store.loadInvoiceEdit(70);
    final res = await store.saveEdit();
    expect(res.saved, isTrue);
    final put = server.calls.singleWhere(
      (c) => c.method == 'PUT' && c.path == '/api/workspaces/3/invoices/70',
    );
    expect(body(put)['childInvoices'], hasLength(2));
  });

  test('a nullified invoice cannot be edited', () async {
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
      'GET /api/workspaces/3/invoices/70': (_) => ok({
        'success': true,
        'data': {...editInvoiceJson(), 'status': 'Nullified'},
      }),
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
    final sub = container.listen(checkoutStore, (_, _) {});
    addTearDown(sub.close);
    await container.read(checkoutStore.notifier).loadInvoiceEdit(70);
    final s = container.read(checkoutStore);
    expect(s.editing!.error, contains('nullified'));
    expect(s.canGenerate, isFalse);
  });

  test('invoice PDFs and sharing', () async {
    final v = invoiceViewFromJson(editInvoiceJson());
    expect(v.pdf, 'https://files.test/inv-70.pdf');
    final clinic = v.entities.singleWhere((e) => e.id == 31);
    final pharmacy = v.entities.singleWhere((e) => e.id == 30);
    // A ledger's own invoice, else the whole one.
    expect(v.pdfOf(clinic), 'https://files.test/inv-72.pdf');
    expect(v.pdfOf(pharmacy), 'https://files.test/inv-70.pdf');
    expect(v.hasRx, isTrue);
    expect(v.shareable, isTrue);
    expect(v.clientEmail, 'meera@example.com');
    expect(
      invoiceViewFromJson({
        ...editInvoiceJson(),
        'status': 'Nullified',
      }).shareable,
      isFalse,
    );

    final (container, server) = await setUpEdit();
    final provider = invoiceViewStore(70);
    final sub = container.listen(provider, (_, _) {});
    addTearDown(sub.close);
    final err = await container
        .read(provider.notifier)
        .share(ShareChannel.whatsApp, rx: true);
    expect(err, isNull);
    final sent = server.calls.singleWhere((c) => c.path.endsWith('/share'));
    expect(sent.method, 'PUT');
    expect(body(sent), {
      'sendOnSMS': false,
      'sendOnEmail': false,
      'sendOnWhatsApp': true,
      'sendOnPush': false,
      'shareInvoice': true,
      'shareRx': true,
    });
  });

  testWidgets('editing fits a phone', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    // A three-button navigation bar, 48 logical px tall.
    tester.view.padding = const FakeViewPadding(bottom: 48 * 2.8);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48 * 2.8);
    addTearDown(tester.view.reset);
    late ProviderContainer container;
    await tester.runAsync(() async {
      (container, _) = await setUpEdit();
      await container.read(checkoutStore.notifier).loadInvoiceEdit(70);
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CheckoutScreen(pushed: true)),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Edit Invoice'), findsOneWidget);
    expect(find.text('Editing Invoice #INV-70'), findsOneWidget);
    final list = find.byType(Scrollable).first;
    // The pay card at the end: its amount and swipe scroll clear of the
    // navigation bar.
    for (var i = 0; i < 3; i++) {
      await tester.fling(list, const Offset(0, -6000), 3000);
      await tester.pumpAndSettle();
    }
    expect(find.byType(SwipeButton), findsOneWidget);
    expect(find.text('TO COLLECT NOW'), findsWidgets);
    final screen = tester.view.physicalSize.height / 2.8;
    expect(
      tester.getRect(find.text('Swipe to Update Invoice').first).bottom,
      lessThanOrEqualTo(screen - 48),
    );
    // Back to the top
    for (var i = 0; i < 3; i++) {
      await tester.fling(list, const Offset(0, 6000), 3000);
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(
      find.text('Not collected now stays due on the invoice.'),
      300,
      scrollable: list,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Paid earlier'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Nothing more to collect'),
      300,
      scrollable: list,
    );
    expect(find.text('Save Draft'), findsNothing);
  });
}
