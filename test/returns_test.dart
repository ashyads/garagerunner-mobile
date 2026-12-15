import 'dart:convert';

import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/clients/client_detail_screen.dart';
import 'package:garagerunner_mobile/features/returns/returns_screen.dart';
import 'package:garagerunner_mobile/features/returns/returns_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

const _ws = '/api/workspaces/3';
const _r = '$_ws/inventory/returns';

Object? _body(RequestOptions o) =>
    o.data is String ? jsonDecode(o.data as String) : o.data;

Map<String, Object?> _eligible() => {
  'id': 90,
  'invoiceNumber': 'INV-90',
  'customer': {'id': 7, 'name': 'viren shah'},
  'issueDate': '2026-12-01',
  'salePrice': 1500,
  'appointmentBookingId': 'B-12',
  'pet': {'name': 'bruno'},
  'totalRefundableAmount': 1500,
  'availableRefundAmount': 1500,
  'availableCreditNoteAmount': 1500,
  'availableAdvanceRefundAmount': 0,
  'canRefund': true,
  'canIssueCreditNote': true,
  'canReturnWithoutRefund': true,
  'paymentModes': ['Cash', 'UPI'],
  'paymentBreakup': {'paidAmount': 1500, 'creditApplied': 0},
};

void main() {
  late FakeServer server;
  late ProviderContainer c;

  setUp(() async {
    server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/auth/me': (_) => ok({
        'success': true,
        'data': userJson(
          permissions: ['inventory.stock.view', 'inventory.stock.adjust'],
        ),
      }),
      'GET $_r/client': (_) => ok({
        'success': true,
        'data': [
          {
            'id': 5,
            'returnNumber': 'CR-5',
            'invoiceId': 80,
            'parentInvoiceId': 79,
            'invoiceNumber': 'INV-79',
            'clientName': 'viren shah',
            'returnDate': '2026-12-02',
            'action': 'CASH_REFUND',
            'status': 'COMPLETED',
            'settlementAmount': 250,
            'totalAmount': 300,
            'itemCount': 2,
            'stockHandling': 'RESTOCKED',
            'restockSellable': true,
          },
        ],
        'total': 1,
        'lastPage': 1,
      }),
      'GET $_r/client/5': (_) => ok({
        'success': true,
        'data': {
          'id': 5,
          'returnNumber': 'CR-5',
          'invoiceId': 79,
          'invoiceNumber': 'INV-79',
          'clientName': 'viren shah',
          'returnDate': '2026-12-02',
          'action': 'NO_REFUND',
          'status': 'COMPLETED',
          'reason': 'Service not delivered',
          'totalAmount': 300,
          'itemCount': 1,
          'items': [
            {
              'id': 1,
              'itemType': 'SERVICE',
              'itemName': 'nail trimming',
              'quantity': 1,
              'unitRefund': 300,
              'totalAmount': 300,
            },
          ],
        },
      }),
      'GET $_ws/invoices/79': (_) => ok({
        'success': true,
        'data': {
          'id': 79,
          'customer': {'id': 7, 'name': 'viren shah'},
        },
      }),
      'GET $_r/client/eligible-invoices': (_) => ok({
        'success': true,
        'data': [_eligible()],
        'total': 1,
        'lastPage': 1,
      }),
      'GET $_r/client/invoices/90': (_) => ok({
        'success': true,
        'data': {
          'id': 90,
          'invoiceNumber': 'INV-90',
          'clientName': 'viren shah',
          'issueDate': '2026-12-01',
          'items': [
            {
              'invoiceDetailId': 1,
              'itemName': 'Dog Food',
              'itemType': 'PRODUCT',
              'billedQuantity': 2,
              'unitRefund': 500,
              'remainingReturnableQuantity': 2,
              'batchRequired': true,
              'returnableBatches': [
                {'batchId': 11, 'batchNumber': 'B11', 'restorableQuantity': 2},
              ],
            },
            {
              'invoiceDetailId': 2,
              'itemName': 'Grooming',
              'itemType': 'SERVICE',
              'billedQuantity': 1,
              'unitRefund': 500,
              'remainingReturnableQuantity': 1,
            },
          ],
        },
      }),
      'GET $_ws/invoices/90': (_) => ok({
        'success': true,
        'data': {'id': 90, 'isGst': false, 'details': []},
      }),
      'GET $_r/client/payment-options': (_) => ok({
        'success': true,
        'data': {
          'hasConfiguredSources': true,
          'groups': [
            {
              'billingEntityId': 1,
              'billingEntityName': 'Clinic',
              'sources': [
                {'id': 21, 'nickname': 'Cash Box', 'paymentModeName': 'Cash'},
                {'id': 22, 'nickname': 'Shop UPI', 'paymentModeName': 'UPI'},
              ],
            },
          ],
          'paymentModes': [
            {'id': 1, 'name': 'Cash'},
          ],
        },
      }),
      'POST $_r/client': (_) => ok({
        'success': true,
        'data': {'id': 6, 'returnNumber': 'CR-6', 'action': 'CASH_REFUND'},
      }),
      'GET $_ws/grns': (_) => ok({
        'success': true,
        'data': [
          {'id': 40, 'vendorName': 'Pet Supplies Co'},
        ],
      }),
      'GET $_r/rtv/returnable-batches': (_) => ok({
        'success': true,
        'data': [
          {
            'grnItemId': 400,
            'batchId': 41,
            'productName': 'Dog Food',
            'batchNumber': 'B41',
            'purchaseRate': 120,
            'returnableQuantity': 5,
          },
        ],
      }),
      'POST $_r/rtv': (_) => ok({
        'success': true,
        'data': {'id': 9, 'returnNumber': 'RTV-9', 'settlement': 'DEBIT_NOTE'},
      }),
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await LocalSession(prefs).save(
      '9876543210',
      user: userJson(
        permissions: ['inventory.stock.view', 'inventory.stock.adjust'],
      ),
    );
    c = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    addTearDown(c.dispose);
    c.listen(returnsStore, (_, _) {});
    c.listen(clientReturnForm, (_, _) {});
    c.listen(supplierReturnForm, (_, _) {});
    await pumpEventQueue();
  });

  RequestOptions last(String method, String path) =>
      server.calls.lastWhere((o) => o.method == method && o.path == path);

  test('client returns list parses the web fields', () async {
    await c.read(returnsStore.notifier).reload();
    final row = c.read(returnsStore).client.rows.single;
    expect(row.number, 'CR-5');
    expect(row.invoiceId, 79); // the parent invoice
    expect(row.amount, 250); // settlement over total
    expect(row.clientName, 'Viren Shah');
    expect(row.stockLabel, 'Restocked');
  });

  test('client return splits the refund across two sources', () async {
    final store = c.read(clientReturnForm.notifier);
    store.open();
    await pumpEventQueue();
    var f = c.read(clientReturnForm);
    expect(f.options.single.number, 'INV-90');

    await store.selectInvoice(f.options.single);
    await pumpEventQueue();
    f = c.read(clientReturnForm);
    expect(f.eligibility?.id, 90);
    expect(f.eligibleItems, hasLength(2));

    store.toggleGroup(f.eligibleItems, true);
    store.setQuantity(1, '1');
    store.setServicePrice(2, '300');
    store.setReason(clientReturnReasons.first);
    f = c.read(clientReturnForm);
    expect(f.totalPaise, 80000); // 1 × 500 + 300

    store.setRowSource(f.rows.single.id, 21);
    store.setRowAmount(f.rows.single.id, '500');
    store.addRow();
    f = c.read(clientReturnForm);
    store.setRowSource(f.rows.last.id, 22);
    store.fillRemaining();
    f = c.read(clientReturnForm);
    expect(f.allocatedPaise, 80000);
    expect(f.blocker, isEmpty);

    final created = await store.submit();
    expect(created?.number, 'CR-6');
    final body = _body(last('POST', '$_r/client')) as Map;
    expect(body['invoiceId'], 90);
    expect(body['action'], 'CASH_REFUND');
    expect(body['restockSellable'], true);
    expect(body['nullifyInvoiceAfterReturn'], false);
    expect(body['refundPayments'], [
      {'paymentSourceId': 21, 'amount': 500},
      {'paymentSourceId': 22, 'amount': 300},
    ]);
    expect(body['items'], [
      {'invoiceDetailId': 1, 'batchId': 11, 'quantity': 1, 'unitRefund': 500},
      {'invoiceDetailId': 2, 'batchId': null, 'quantity': 1, 'unitRefund': 300},
    ]);
  });

  test('return to supplier checks limits and sends the batches', () async {
    final store = c.read(supplierReturnForm.notifier);
    store.open();
    await pumpEventQueue();
    expect(await store.submit(), isNull);
    expect(c.read(supplierReturnForm).error, 'Select original GRN');

    await store.selectGrn(40);
    final batch = c.read(supplierReturnForm).batches.single;
    store.setQuantity(batch, '7');
    expect(c.read(supplierReturnForm).overLimit(batch), isNotNull);
    expect(await store.submit(), isNull);

    store.setQuantity(batch, '2');
    expect(c.read(supplierReturnForm).total, 240);
    // The reason starts empty and has to be picked.
    expect(await store.submit(), isNull);
    expect(c.read(supplierReturnForm).error, 'Return reason is required');
    store.setReason('Damaged on receipt');
    final created = await store.submit();
    expect(created?.number, 'RTV-9');
    expect(last('GET', '$_r/rtv/returnable-batches').queryParameters, {
      'grnId': 40,
    });
    final body = _body(last('POST', '$_r/rtv')) as Map;
    expect(body['grnId'], 40);
    expect(body['settlement'], 'DEBIT_NOTE');
    expect(body['items'], [
      {'grnItemId': 400, 'batchId': 41, 'quantity': 2},
    ]);
  });

  testWidgets('list shows the web texts; the sales return form shows '
      'every section before an invoice is picked', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(theme: AppTheme.light, home: const ReturnsScreen()),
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

    await settle();
    expect(find.text('Returns From Customers'), findsOneWidget);
    expect(find.text('From Customers'), findsOneWidget);
    expect(find.text('Customer Returning Items To Garage'), findsOneWidget);
    expect(find.text('CR-5'), findsOneWidget);
    expect(find.text('REFUND AMT'), findsOneWidget);
    expect(find.text('#INV-79'), findsOneWidget);
    expect(find.text('Cash Refund'), findsOneWidget);

    await tester.tap(find.text('New Sales Return'));
    await settle();
    expect(find.textContaining('You need inventory'), findsNothing);
    for (final t in [
      'Original Invoice',
      'Return Date',
      'Total Refund To Customer',
      'Reason To Return',
      'Notes',
      'Refund',
      'Credit Note',
      'No Refund',
      'Add Payment Mode',
      'Fill Remaining',
      'Process Return',
    ]) {
      expect(
        find.textContaining(t, skipOffstage: false),
        findsWidgets,
        reason: t,
      );
    }

    // The invoice field opens the shared picker, fed by the server search.
    await tester.tap(find.text('Search invoice'));
    await settle();
    expect(find.text('#INV-90 · Viren Shah'), findsOneWidget);
    await tester.tap(find.text('#INV-90 · Viren Shah'));
    await settle();
    expect(find.text('Dog Food', skipOffstage: false), findsOneWidget);
    expect(find.text('Grooming', skipOffstage: false), findsOneWidget);
  });

  testWidgets('return detail: item names in title case, reason as typed, '
      'client name opens the client profile', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ClientReturnScreen(id: 5),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('Returned Items'), findsOneWidget);
    expect(find.textContaining('Nail Trimming'), findsOneWidget);
    expect(find.text('Service not delivered'), findsOneWidget);
    await tester.tap(find.text('Viren Shah').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ClientDetailScreen), findsOneWidget);
  });
}
