import 'dart:convert';

import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/clients/client_money.dart';
import 'package:garagerunner_mobile/features/clients/client_money_sheets.dart';
import 'package:garagerunner_mobile/features/clients/clients_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

const _ws = '/api/workspaces/3';
const _v1 = '/api/v1/workspaces/3/customers/7/advances';

/// Two parts of one invoice (two billing entities) and an old invoice
/// without parts.
final _dues = [
  {
    'id': 50,
    'balanceDue': 800,
    'invoiceNumber': 'P-50',
    'createdAt': '2026-11-01 10:00:00.0',
    'appointment': {'id': 1, 'bookingNumber': 'B-9'},
    'petInfo': {'id': 4, 'name': 'bruno'},
    'components': [
      {
        'parentInvoiceId': 50,
        'invoiceId': 51,
        'billingEntityId': 5,
        'displayName': 'Clinic',
        'balanceDue': 500,
        'invoiceNumber': 'INV-51',
      },
      {
        'parentInvoiceId': 50,
        'invoiceId': 52,
        'billingEntityId': 6,
        'displayName': 'Pharmacy',
        'balanceDue': 300,
        'invoiceNumber': 'INV-52',
      },
    ],
  },
  {'id': 60, 'balanceDue': 120, 'invoiceNumber': 'OLD-60', 'components': []},
];

Object? _body(RequestOptions o) =>
    o.data is String ? jsonDecode(o.data as String) : o.data;

void main() {
  late FakeServer server;
  late ProviderContainer c;

  setUp(() async {
    server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
      'GET $_ws/customers': (_) => ok({
        'success': true,
        'data': [
          {'id': 7, 'name': 'viren shah', 'phone': '9876543210'},
        ],
        'total': 1,
      }),
      'GET $_ws/customers/7': (_) => ok({
        'success': true,
        'data': {'id': 7, 'name': 'viren shah', 'phone': '9876543210'},
      }),
      'GET $_ws/categories': (_) => ok({'success': true, 'data': []}),
      'POST $_ws/customers/7/address': (_) => ok({'success': true}),
      'PUT $_ws/customers/7/address/3': (_) => ok({'success': true}),
      'DELETE $_ws/customers/7/addresses/3': (_) => ok({'success': true}),
      'GET $_v1/payment-options': (_) => ok({
        'success': true,
        'data': {
          'hasConfiguredSources': true,
          'sources': [
            {
              'id': 71,
              'nickname': 'Front Desk UPI',
              'paymentModeId': 2,
              'paymentModeName': 'UPI',
              'billingEntityId': 5,
              'billingEntityName': 'Clinic',
            },
            {
              'id': 72,
              'nickname': 'Pharmacy Cash',
              'paymentModeId': 1,
              'paymentModeName': 'Cash',
              'billingEntityId': 6,
              'billingEntityName': 'Pharmacy',
            },
          ],
        },
      }),
      'GET $_v1/balance': (_) => ok({
        'success': true,
        'data': {'balance': 200, 'dueAmount': 920},
      }),
      'GET $_v1': (_) => ok({
        'success': true,
        'data': [
          {
            'id': 9,
            'amount': 1000,
            'balanceAmount': 200,
            'status': 'PartiallyUsed',
            'advanceDate': '2026-11-02 09:00:00.0',
            'paymentSourceSnapshot': {
              'nickname': 'Front Desk UPI',
              'billingEntityName': 'Clinic',
            },
            'referenceId': 'UTR1',
            'notes': 'Paid ahead',
            'shareMeta': {'sms': true, 'app': true},
            'allocations': [
              {
                'id': 1,
                'invoiceId': 51,
                'invoiceNumber': 'P-50',
                'billingInvoiceNumber': 'INV-51',
                'amount': 800,
                'status': 'Active',
              },
            ],
          },
        ],
      }),
      'POST $_v1': (_) => ok({
        'success': true,
        'data': {'id': 10},
      }),
      'PUT $_v1/9': (_) => ok({
        'success': true,
        'data': {'id': 9},
      }),
      'DELETE $_v1/9': (_) => ok({'success': true}),
      'GET $_ws/customers/7/due-invoices': (_) =>
          ok({'success': true, 'data': _dues}),
      'POST $_ws/customers/7/due-invoices/clear': (_) => ok({
        'success': true,
        'data': {
          'clearedInvoiceIds': [51],
          'clearedParentInvoiceIds': <int>[],
          'amountPaid': 500,
          'remainingDue': 420,
        },
      }),
      'POST /api/public/masters': (_) => ok({
        'success': true,
        'data': [
          {'id': 1, 'type': 'Payment Mode', 'name': 'Cash'},
          {'id': 2, 'type': 'Payment Mode', 'name': 'UPI'},
        ],
      }),
      'GET $_ws/tax-accounts': (_) => ok({
        'success': true,
        'data': {
          'accounts': [
            {'id': 5, 'displayName': 'Clinic'},
            {'id': 6, 'displayName': 'Pharmacy'},
          ],
        },
      }),
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await LocalSession(prefs).save('9876543210', user: userJson());
    c = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    addTearDown(c.dispose);
    c.listen(clientsStore, (_, _) {});
    c.listen(clientMoneyStore(7), (_, _) {});
    await pumpEventQueue();
  });

  RequestOptions last(String method, String path) =>
      server.calls.lastWhere((o) => o.method == method && o.path == path);

  test('addresses save, update and delete like the web', () async {
    final store = c.read(clientsStore.notifier);
    const a = Address(
      id: 0,
      line1: '12 MG Road',
      city: 'Pune',
      state: 'MH',
      pincode: '411001',
      primary: true,
    );
    expect(await store.saveAddress(7, a), isNull);
    expect(_body(last('POST', '$_ws/customers/7/address')), {
      'line1': '12 MG Road',
      'line2': '',
      'city': 'Pune',
      'state': 'MH',
      'pincode': '411001',
      'country': 'India',
      'isPrimary': true,
      'lat': null,
      'lng': null,
    });
    // Saved, then the client is fetched again.
    expect(server.paths.last, '$_ws/customers/7');

    const edit = Address(
      id: 3,
      line1: '14 MG Road',
      city: 'Pune',
      state: 'MH',
      pincode: '411001',
    );
    expect(await store.saveAddress(7, edit), isNull);
    expect(last('PUT', '$_ws/customers/7/address/3'), isNotNull);
    expect(await store.deleteAddress(7, 3), isNull);
    expect(last('DELETE', '$_ws/customers/7/addresses/3'), isNotNull);
  });

  test('payment options, dues, entities and balance load together', () async {
    await c.read(clientMoneyStore(7).notifier).loadPayments();
    final m = c.read(clientMoneyStore(7));
    expect(m.error, isNull);
    expect(m.hasSources, isTrue);
    expect(m.options!.sources.map((s) => s.label), [
      'Front Desk UPI · UPI · Clinic',
      'Pharmacy Cash · Cash · Pharmacy',
    ]);
    expect(m.balance, 200);
    expect(m.entities, {5: 'Clinic', 6: 'Pharmacy'});
    expect(m.bills.map((b) => b.numbers), ['#INV-51, #INV-52', '#OLD-60']);
    expect(m.bills.last.components.single.legacy, isTrue);
    expect(m.dueTotal, 920);
    expect(m.bills.first.petName, 'Bruno');
  });

  test('advance history parses and deletes', () async {
    final store = c.read(clientMoneyStore(7).notifier);
    await store.loadHistory();
    final a = c.read(clientMoneyStore(7)).history.single;
    expect(a.statusLabel, 'Partially Used');
    expect(a.source, 'Front Desk UPI');
    expect(a.entityName, 'Clinic');
    expect(a.allocations.single.number, 'INV-51');
    expect(a.share, {'sms': true, 'app': true});

    expect(await store.deleteAdvance(9), isNull);
    expect(last('DELETE', '$_v1/9'), isNotNull);
  });

  test('editing an advance sends only the note and sharing', () async {
    final err = await c
        .read(clientMoneyStore(7).notifier)
        .updateAdvance(9, notes: 'New note', share: {'sms': false});
    expect(err, isNull);
    expect(_body(last('PUT', '$_v1/9')), {
      'notes': 'New note',
      'shareMeta': {'sms': false},
    });
  });

  testWidgets('Clear Past Dues pays one part from its own entity source', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => openClearDuesRemote(context, ref, 7),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    await tester.tap(find.text('Open'));
    await settle();
    await tester.pumpAndSettle();

    // Pick only the clinic part of the first invoice.
    await tester.ensureVisible(find.text('Clinic').first);
    await tester.tap(find.text('Clinic').first);
    await tester.pumpAndSettle();

    // Only the clinic's own source is offered for it.
    await tester.scrollUntilVisible(
      find.text('Front Desk UPI'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Pharmacy Cash'), findsNothing);
    await tester.tap(find.text('Front Desk UPI'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Proceed to Pay'));
    await settle();
    await tester.pumpAndSettle();

    final sent =
        _body(last('POST', '$_ws/customers/7/due-invoices/clear'))
            as Map<String, dynamic>;
    expect(sent['items'], [
      {
        'parentInvoiceId': 50,
        'invoiceId': 51,
        'billingEntityId': 5,
        'amount': 500.0,
        'expectedBalanceDue': 500.0,
        'advanceAmount': 0.0,
        'paymentSourceId': 71,
      },
    ]);
    expect(sent['paymentDate'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    expect(find.text('Clear Past Dues'), findsNothing);
  });

  testWidgets('Add Advance posts the web payload with a clearance', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => openAdvanceForm(context, ref, 7),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    await tester.tap(find.text('Open'));
    await settle();
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '1000');
    await tester.ensureVisible(find.text('Front Desk UPI'));
    await tester.tap(find.text('Front Desk UPI'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.textContaining('Balance out'));
    await tester.tap(find.textContaining('Balance out'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('#INV-51 · Clinic'));
    await tester.tap(find.text('#INV-51 · Clinic'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Advance Amount'));
    await settle();
    await tester.pumpAndSettle();

    final sent = _body(last('POST', _v1)) as Map<String, dynamic>;
    expect(sent['amount'], 1000.0);
    expect(sent['paymentSourceId'], 71);
    expect(sent['paymentModeId'], 2);
    expect(sent['balanceOutDueAmount'], isTrue);
    expect(sent['dueAllocations'], [
      {'parentInvoiceId': 50, 'invoiceId': 51, 'amount': 500.0},
    ]);
    expect(sent['shareMeta'], {
      'sms': false,
      'email': false,
      'whatsapp': false,
      'app': true,
    });
    expect(sent['requestId'], isA<String>());
    expect(find.text('Add Advance Amount'), findsNothing);
  });
}
