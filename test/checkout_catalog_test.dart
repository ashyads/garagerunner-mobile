import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_catalog.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

const _ws = '/api/workspaces/3';

Map<String, Object?> _product() => {
  'id': 40,
  'name': 'drontal plus',
  'hsnCode': '3004',
  'measureName': 'tablet',
  'unitsPerPack': 10,
  'packUnitDto': {'displayName': 'strip'},
  'stock': {'quantity': 35},
  'sale': {
    'price': 90,
    'mrp': 100,
    'taxGroup': {
      'taxes': [
        {'rate': 6},
        {'rate': 6},
      ],
    },
  },
  'batches': [
    {
      'id': 401,
      'batchNumber': 'B-1',
      'salePrice': 85,
      'mrp': 95,
      'availableQuantity': 12,
    },
    {'id': 402, 'batchNumber': 'B-2', 'availableQuantity': 23},
  ],
};

Map<String, Object?> _plain() => {
  'id': 41,
  'name': 'pet wipes',
  'sale': {'price': 120, 'mrp': 0},
  'stock': {'quantity': 5.6},
};

void main() {
  late FakeServer server;
  late ProviderContainer c;

  setUp(() async {
    server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
      'GET $_ws/products': (o) => ok({
        'success': true,
        'data': [_product(), _plain()],
      }),
      'GET $_ws/product-services': (o) => ok({
        'success': true,
        'data': [
          {
            'entityType': 'service',
            'id': 7,
            'dto': {
              'id': 7,
              'name': 'nail trimming',
              'price': 300,
              'sacCode': '9983',
              'taxGroup': {
                'taxes': [
                  {'rate': 9},
                  {'rate': 9},
                ],
              },
            },
          },
          {'entityType': 'product', 'id': 41, 'dto': _plain()},
        ],
      }),
      'GET $_ws/tax-accounts': (_) => ok({
        'success': true,
        'data': {
          'accounts': [
            {'id': 30, 'tradeName': 'Paws Pharmacy', 'isGst': true},
          ],
        },
      }),
      'POST /api/public/masters': (_) => ok({
        'success': true,
        'data': [
          {'id': 1, 'name': 'Cash'},
        ],
      }),
      'GET $_ws/members': (_) => ok({
        'success': true,
        'data': [
          {'id': 51, 'name': 'dr meera rao'},
          {'id': 52, 'name': 'sana khan'},
        ],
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
    await pumpEventQueue();
  });

  test('walk-in customers search products only, one entry per batch', () async {
    c.read(catalogSearchStore.notifier).open();
    await pumpEventQueue();
    final call = server.calls.lastWhere((o) => o.path == '$_ws/products');
    expect(call.queryParameters['page'], 0);
    expect(call.queryParameters['size'], 20);

    final items = c.read(catalogSearchStore).items;
    expect(items.map((i) => i.name), [
      'Drontal Plus - B-1',
      'Drontal Plus - B-2',
      'Pet Wipes',
    ]);
    final b1 = items[0];
    expect((b1.itemId, b1.batchId, b1.product), (40, 401, 'Drontal Plus'));
    expect((b1.mrp, b1.rate, b1.gst, b1.stock), (95.0, 85.0, 12.0, 12));
    expect((b1.unit, b1.packUnit, b1.unitsPerPack), ('tablet', 'strip', 10));
    // A batch without its own prices takes the product's.
    expect((items[1].mrp, items[1].rate), (100.0, 90.0));
    // MRP 0 falls back to the price, as the web's `||` does.
    expect((items[2].mrp, items[2].rate, items[2].stock), (120.0, 120.0, 5));
  });

  test('a client gets services too; a picked service gets the first '
      'team member and greys out', () async {
    final checkout = c.read(checkoutStore.notifier);
    checkout.pickCustomer(
      const Customer(id: '2', name: 'Viren Shah', phone: '9876543210'),
    );
    final search = c.read(catalogSearchStore.notifier)..open();
    await pumpEventQueue();
    final call = server.calls.lastWhere(
      (o) => o.path == '$_ws/product-services',
    );
    expect(call.queryParameters['page'], 1);

    final service = c.read(catalogSearchStore).items.first;
    expect(
      (service.name, service.itemId, service.gst),
      ('Nail Trimming', 7, 18.0),
    );
    expect(search.productsOnly, isFalse);

    checkout.addItem(service, ledgerId: c.read(checkoutStore).ledgers.first.id);
    final line = c.read(checkoutStore).items.last;
    expect((line.itemId, line.rate), (7, 300.0));
    expect(line.staffId, 51); // the first team member
    expect(checkout.inCart(service), isTrue);
  });

  test('typing quickly sends only the last search', () async {
    final search = c.read(catalogSearchStore.notifier)..open();
    await pumpEventQueue();
    server.calls.clear();
    search.search('d');
    search.search('dr');
    search.search('dro');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await pumpEventQueue();
    final searches = [
      for (final o in server.calls)
        if (o.path == '$_ws/products') o.queryParameters['search'],
    ];
    expect(searches, ['dro']);
    expect(c.read(catalogSearchStore).loading, isFalse);
  });
}
