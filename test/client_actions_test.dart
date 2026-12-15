import 'dart:convert';

import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/clients/clients_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

const _ws = '/api/workspaces/3';

Map<String, dynamic> _row(int id, String name) => {
  'id': id,
  'name': name,
  'phone': '98765 4321$id',
  'countryCode': '+91',
};

Object? _body(RequestOptions o) =>
    o.data is String ? jsonDecode(o.data as String) : o.data;

void main() {
  late FakeServer server;
  late ProviderContainer c;
  late bool failDeletes;

  setUp(() async {
    failDeletes = false;
    server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
      'GET $_ws/customers': (_) => ok({
        'success': true,
        'data': [_row(1, 'asha'), _row(2, 'ravi'), _row(3, 'meera')],
        'total': 3,
      }),
      'GET $_ws/categories': (_) => ok({
        'success': true,
        'data': [
          {
            'id': 9,
            'name': 'VIP',
            'entityIds': [3, 12],
          },
        ],
      }),
      'DELETE $_ws/customers/1,2': (_) => failDeletes
          ? reject(400, {'message': 'Client has open invoices'})
          : ok({'success': true}),
      'PUT $_ws/customers/3/meta': (_) => ok({'success': true}),
      'POST $_ws/customers/1/add-to-group': (_) => ok({'success': true}),
      'POST $_ws/customers/2/add-to-group': (_) => ok({'success': true}),
      'POST $_ws/categories': (_) => ok({
        'success': true,
        'data': {'id': 44, 'name': 'Weekend'},
      }),
      'PUT $_ws/categories/9': (_) => ok({'success': true}),
      'DELETE $_ws/categories/9': (_) => ok({'success': true}),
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
    await pumpEventQueue();
  });

  RequestOptions call(String method, String path) =>
      server.calls.lastWhere((o) => o.method == method && o.path == path);

  test('groups keep their server members', () {
    expect(c.read(clientsStore).groups.single.members, {3, 12});
  });

  test('delete sends one comma-separated call, then drops the rows', () async {
    final err = await c.read(clientsStore.notifier).deleteClients({1, 2});
    expect(err, isNull);
    expect(call('DELETE', '$_ws/customers/1,2'), isNotNull);
    expect(c.read(clientsStore).clients.map((x) => x.id), [3]);
    expect(c.read(clientsStore).total, 1);
  });

  test('a failed delete keeps the rows and returns the reason', () async {
    failDeletes = true;
    final err = await c.read(clientsStore.notifier).deleteClients({1, 2});
    expect(err, 'Client has open invoices');
    expect(c.read(clientsStore).clients.map((x) => x.id), [1, 2, 3]);
  });

  test('the note saves to meta.internalNotes', () async {
    final err = await c.read(clientsStore.notifier).setNote(3, 'Calm dog');
    expect(err, isNull);
    expect(_body(call('PUT', '$_ws/customers/3/meta')), {
      'internalNotes': 'Calm dog',
    });
    expect(c.read(clientsStore).byId(3)?.note, 'Calm dog');
  });

  test('add to group posts once per client with the group ids', () async {
    final err = await c.read(clientsStore.notifier).addToGroups({1, 2}, {9});
    expect(err, isNull);
    for (final id in [1, 2]) {
      expect(_body(call('POST', '$_ws/customers/$id/add-to-group')), {
        'entityIds': [9],
      });
    }
    expect(c.read(clientsStore).groups.single.members, {3, 12, 1, 2});
  });

  test('groups are created, edited and deleted on the server', () async {
    final store = c.read(clientsStore.notifier);

    final (newId, e1) = await store.saveGroup(name: 'Weekend', members: {1});
    expect((newId, e1), (44, null));
    expect(_body(call('POST', '$_ws/categories')), {
      'name': 'Weekend',
      'type': 'Customer',
      'color': null,
      'entityIds': [1],
    });

    final (editId, e2) = await store.saveGroup(
      id: 9,
      name: 'VIP Plus',
      members: {3},
    );
    expect((editId, e2), (9, null));
    expect(_body(call('PUT', '$_ws/categories/9')), {
      'name': 'VIP Plus',
      'type': 'Customer',
      'color': null,
      'entityIds': [3],
    });
    expect(c.read(clientsStore).groups.map((g) => g.name), [
      'VIP Plus',
      'Weekend',
    ]);

    expect(await store.deleteGroup(9), isNull);
    expect(call('DELETE', '$_ws/categories/9'), isNotNull);
    expect(c.read(clientsStore).groups.map((g) => g.id), [44]);
  });
}
