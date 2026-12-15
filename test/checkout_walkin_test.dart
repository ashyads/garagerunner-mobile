import 'dart:convert';

import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_catalog.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

const _ws = '/api/workspaces/3';

Object? _body(RequestOptions o) =>
    o.data is String ? jsonDecode(o.data as String) : o.data;

void main() {
  late FakeServer server;
  late ProviderContainer c;

  setUp(() async {
    server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
      'GET $_ws/tax-accounts': (_) => ok({
        'success': true,
        'data': {
          'accounts': [
            {'id': 30, 'tradeName': 'Paws Pharmacy', 'isGst': true},
            {'id': 31, 'tradeName': 'Paws Clinic', 'isGst': false},
          ],
        },
      }),
      'POST /api/public/masters': (_) => ok({
        'success': true,
        'data': [
          {'id': 1, 'name': 'Cash'},
          {'id': 2, 'name': 'UPI'},
        ],
      }),
      'GET $_ws/members': (_) => ok({
        'success': true,
        'data': [
          {'id': 51, 'name': 'dr meera rao'},
        ],
      }),
      'GET $_ws/customers': (_) => ok({
        'success': true,
        'data': [
          {'id': 2, 'name': 'viren shah', 'phone': '9876543210'},
        ],
        'total': 1,
      }),
      'GET /api/v1/workspaces/3/customers/2/advances/balance': (_) => ok({
        'success': true,
        'data': {'balance': 0},
      }),
      'GET $_ws/customers/2/due-invoices': (_) =>
          ok({'success': true, 'data': []}),
      'GET $_ws/product-services': (_) => ok({
        'success': true,
        'data': [
          {
            'entityType': 'product',
            'id': 41,
            'dto': {
              'id': 41,
              'name': 'pet wipes',
              'sale': {
                'price': 120,
                'mrp': 150,
                'taxGroup': {'rate': 18},
              },
              'stock': {'quantity': 5},
            },
          },
        ],
      }),
      'POST $_ws/appointments/quick-checkout': (_) => ok({
        'success': true,
        'data': {'id': 812},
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
    c.listen(checkoutStore, (_, _) {});
    c.listen(catalogSearchStore, (_, _) {});
    c.listen(clientSearchStore, (_, _) {});
    await pumpEventQueue();
  });

  test('a new checkout loads real billing entities, modes and team; '
      'no sample clients', () async {
    final s = c.read(checkoutStore);
    expect(s.setupLoading, isFalse);
    expect(s.setupError, isNull);
    expect([for (final l in s.ledgers) l.id], [30, 31]);
    expect([for (final m in s.paymentModes) m.label], ['Cash', 'UPI']);
    expect([for (final m in s.staff) m.id], [51]);
    expect(s.customers, isEmpty);
  });

  test('pick a client from the server, add a catalog item, and the draft '
      'goes through quick checkout', () async {
    c.read(clientSearchStore.notifier).open();
    await pumpEventQueue();
    final client = c.read(clientSearchStore).clients.single;
    expect((client.id, client.name), ('2', 'Viren Shah'));

    final checkout = c.read(checkoutStore.notifier);
    checkout.pickCustomer(client);
    await pumpEventQueue();
    expect(c.read(checkoutStore).customerId, '2');
    expect(
      server.paths,
      contains('/api/v1/workspaces/3/customers/2/advances/balance'),
    );

    c.read(catalogSearchStore.notifier).open();
    await pumpEventQueue();
    checkout.addItem(c.read(catalogSearchStore).items.single, ledgerId: 30);

    final r = await checkout.generate(draft: true);
    expect(r.error, isNull);
    expect(r.invoiceId, 812);

    final body =
        _body(
              server.calls.lastWhere(
                (o) => o.path == '$_ws/appointments/quick-checkout',
              ),
            )!
            as Map<String, dynamic>;
    expect(body['customerId'], 2);
    expect(body['isDraft'], isTrue);
    expect((body['products'] as List).single['productId'], 41);
    expect((body['products'] as List).single['price'], 120);
    final child = (body['childInvoices'] as List).single as Map;
    expect(child['billingEntityId'], 30);
    expect((body['invoice'] as Map)['isDraft'], isTrue);
    expect(body.containsKey('appointmentId'), isFalse);
  });
}
