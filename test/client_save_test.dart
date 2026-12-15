import 'dart:convert';

import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/clients/client_sheets.dart';
import 'package:garagerunner_mobile/features/clients/clients_store.dart';
import 'package:garagerunner_mobile/features/clients/pet_actions.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

/// Viren, as `/customers/7` returns him: a note, a primary address and a
/// pet with master ids.
final _viren = {
  'id': 7,
  'name': 'viren shah',
  'phone': '98765 43210',
  'countryCode': '+91',
  'email': 'viren@example.com',
  'gender': {'id': 5, 'name': 'Male'},
  'notes': 'Prefers mornings',
  'categories': [
    {'id': 3, 'name': 'VIP'},
  ],
  'addresses': [
    {
      'id': 1,
      'line1': '12 MG Road',
      'city': 'Pune',
      'state': 'MH',
      'pincode': '411001',
      'country': 'India',
      'isPrimary': true,
    },
  ],
  'pets': [
    {
      'id': 40,
      'name': 'Bouncy',
      'type': 'Dog',
      'dob': '2022-01-01T00:00:00Z',
      'microchipId': 'MC1',
      'breed': {'id': 11, 'name': 'Beagle'},
      'gender': {'id': 21, 'name': 'Male'},
      'neutered': {'id': 31, 'name': 'Yes'},
      'meta': {'vaccinated': true},
    },
  ],
};

Future<(ProviderContainer, List<RequestOptions>)> _setUp() async {
  final sent = <RequestOptions>[];
  final server = FakeServer({
    'GET /api/auth/csrf': csrf,
    'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
    'POST /api/public/masters': (_) => ok({
      'success': true,
      'data': [
        {'id': 5, 'type': 'Gender Type', 'name': 'Male'},
        {'id': 6, 'type': 'Gender Type', 'name': 'Female'},
      ],
    }),
    'GET /api/workspaces/3/customers': (_) =>
        ok({'success': true, 'data': [], 'total': 0}),
    'GET /api/workspaces/3/customers/7': (_) =>
        ok({'success': true, 'data': _viren}),
    'PUT /api/workspaces/3/customers/7': (o) {
      sent.add(o);
      return ok({'success': true});
    },
    'POST /api/workspaces/3/customers': (o) {
      sent.add(o);
      return ok({
        'success': true,
        'data': {'id': 8},
      });
    },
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
  container.listen(clientsStore, (_, _) {});
  return (container, sent);
}

Map<String, dynamic> _body(RequestOptions o) => o.data is String
    ? jsonDecode(o.data as String) as Map<String, dynamic>
    : Map<String, dynamic>.from(o.data as Map);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  testWidgets('Edit Client saves to the server with the whole client', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    late ProviderContainer container;
    late List<RequestOptions> sent;
    await tester.runAsync(() async {
      (container, sent) = await _setUp();
      await container.read(clientsStore.notifier).loadDetail(7);
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => openClientForm(
                    context,
                    ref,
                    client: ref.read(clientsStore).byId(7),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await _settle(tester);
    expect(find.text('Edit Client'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await _settle(tester);

    expect(sent, hasLength(1));
    final b = _body(sent.single);
    expect(sent.single.method, 'PUT');
    expect(b['name'], 'Viren Shah');
    expect(b['genderId'], 5);
    expect(b['notes'], 'Prefers mornings');
    expect(b['categories'], [3]);
    expect(b['clientGroupId'], 3);
    expect(b['email'], 'viren@example.com');
    expect((b['address'] as Map)['line1'], '12 MG Road');
    final pet = (b['pets'] as List).single as Map;
    expect(pet['name'], 'Bouncy');
    expect(pet['breedId'], 11);
    expect(pet['genderId'], 21);
    expect(pet['neuteredId'], 31);
    expect(pet['microchipId'], 'MC1');
    expect(pet['dob'], '2022-01-01T00:00:00Z');
    expect(pet['meta'], {'vaccinated': true});
    // The form closed once saved.
    expect(find.text('Edit Client'), findsNothing);
  });

  testWidgets('New Client is created on the server', (tester) async {
    late ProviderContainer container;
    late List<RequestOptions> sent;
    await tester.runAsync(() async => (container, sent) = await _setUp());
    late WidgetRef ref;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Consumer(
            builder: (context, r, _) {
              ref = r;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    late (int?, String?) result;
    await tester.runAsync(
      () async => result = await saveClientRemote(
        ref,
        name: 'Asha Rao',
        countryCode: '+91',
        phone: '9876500001',
        gender: 'Female',
        groupIds: {3},
      ),
    );
    expect(result, (8, null));
    final b = _body(sent.single);
    expect(sent.single.method, 'POST');
    expect(b['genderId'], 6);
    expect(b['email'], isNull);
    expect(b['address'], isNull);
    expect(b['pets'], isEmpty);
    expect(b['categories'], [3]);
  });
}
