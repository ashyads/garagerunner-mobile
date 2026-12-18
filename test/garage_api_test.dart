import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/api/api_config.dart';
import 'package:garagerunner_mobile/garage/data/garage_api.dart';

import 'support/fake_server.dart';

void main() {
  test('reads a page, leaving out empty filters', () async {
    final server = FakeServer({
      'GET ${GarageEndpoints.customers}': (o) => ok({
        'items': [
          {'id': 'a1', 'name': 'Rajesh Kumar'},
        ],
        'total': 3,
        'skip': 0,
        'limit': 1,
      }),
    });
    final api = GarageApi(client(server));
    final page = await api.page(
      GarageEndpoints.customers,
      (j) => j['name'] as String,
      query: {'q': 'raj', 'group': '', 'tags': <String>[]},
    );
    expect(page.items, ['Rajesh Kumar']);
    expect(page.hasMore, isTrue);
    expect(server.calls.last.queryParameters, {'q': 'raj'});
  });

  test(
    'unwraps {success, data} and sends changes with the XSRF header',
    () async {
      final server = FakeServer({
        'GET /api/auth/csrf': csrf,
        'PATCH ${GarageEndpoints.garage}': (o) => ok({
          'success': true,
          'message': 'Saved',
          'data': {'name': o.data['name']},
        }),
      });
      final api = GarageApi(client(server));
      final name = await api.patch(GarageEndpoints.garage, {
        'name': 'Auto Procure',
      }, (j) => (j as Map)['name']);
      expect(name, 'Auto Procure');
      expect(server.calls.last.headers['X-XSRF-TOKEN'], 't');
    },
  );

  test('a form error carries its fields', () async {
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'POST ${GarageEndpoints.customers}': (o) => reject(422, {
        'message': 'This field is required',
        'errors': {
          'phone': ['Enter 10 digits'],
        },
      }),
    });
    final api = GarageApi(client(server));
    final e = await api
        .post(GarageEndpoints.customers, {}, (j) => j)
        .then<ApiException?>(
          (_) => null,
          onError: (Object e) => e as ApiException,
        );
    expect(e?.status, 422);
    expect(e?.fields, {'phone': 'Enter 10 digits'});
    expect(e?.message, 'Enter 10 digits');
  });

  test(
    'screens read sample data without a backend, the API with one',
    () async {
      final read = FutureProvider<String>(
        (ref) => garageRead(
          ref,
          read: (api) => api.get(
            GarageEndpoints.garage,
            (j) => (j as Map)['name'] as String,
          ),
          sample: () => 'Sample Garage',
        ),
      );

      final offline = ProviderContainer();
      addTearDown(offline.dispose);
      expect(await offline.read(read.future), 'Sample Garage');

      final server = FakeServer({
        'GET ${GarageEndpoints.garage}': (o) => ok({'name': 'Auto Procure'}),
      });
      final live = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(client(server))],
      );
      addTearDown(live.dispose);
      expect(await live.read(read.future), 'Auto Procure');
    },
  );
}
