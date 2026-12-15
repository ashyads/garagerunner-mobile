import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/clients/client_detail_screen.dart';
import 'package:garagerunner_mobile/features/clients/clients_api.dart';
import 'package:garagerunner_mobile/features/clients/pet_detail_screen.dart';
import 'package:garagerunner_mobile/features/clients/pets_screen.dart';
import 'package:garagerunner_mobile/features/clients/pets_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

Map<String, dynamic> _pet(int id, {bool deceased = false}) => {
  'id': id,
  'name': 'bruno $id',
  'type': 'Dog',
  'breed': 'Labrador',
  'clientName': 'meera nair',
  'clientId': 2,
  'email': 'meera@example.com',
  'phone': '9876500000',
  'totalVisits': id == 1 ? 1 : 4,
  'lastVisit': '2026-12-01T05:30:00Z',
  'isDeceased': deceased,
  'isLinked': id == 1,
  'meta': {'avatarColor': null, 'profileDocumentId': null},
};

final _client = {
  'id': 2,
  'name': 'meera nair',
  'phone': '98765 00000',
  'pets': [
    {'id': 1, 'name': 'bruno 1', 'type': 'Dog'},
  ],
};

final _user = userJson(permissions: ['clients.create', 'clients.import']);

Future<(ProviderContainer, FakeServer)> _setUp({int total = 3}) async {
  final server = FakeServer({
    'GET /api/auth/csrf': csrf,
    'GET /api/auth/me': (_) => ok({'success': true, 'data': _user}),
    'GET /api/workspaces/3/customers/pets/stats': (_) => ok({
      'success': true,
      'data': {
        'totalPets': 42,
        'topSpecies': 'Dog',
        'followUpsScheduled': 5,
        'newClients': 7,
      },
    }),
    'GET /api/workspaces/3/customers': (_) => ok({
      'success': true,
      'data': [_client],
      'currentPage': 0,
      'lastPage': 0,
      'total': 1,
    }),
    'GET /api/workspaces/3/customers/2': (_) =>
        ok({'success': true, 'data': _client}),
    'POST /api/workspaces/3/customers': (_) => ok({
      'success': true,
      'data': {'id': 2},
    }),
    'GET /api/workspaces/3/customers/pets/listing': (RequestOptions o) {
      final page = int.parse('${o.queryParameters['page']}');
      final size = int.parse('${o.queryParameters['size']}');
      final ids = [
        for (var i = page * size + 1; i <= total && i <= (page + 1) * size; i++)
          i,
      ];
      return ok({
        'success': true,
        'data': [for (final i in ids) _pet(i, deceased: i == 2)],
        'currentPage': page,
        'lastPage': (total / size).ceil() - 1,
        'total': total,
      });
    },
  });
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await LocalSession(prefs).save('9876543210', user: _user);
  final container = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(client(server)),
    ],
  );
  addTearDown(container.dispose);
  return (container, server);
}

void main() {
  test('a pet row reads like the web table', () {
    final p = petRowFromJson(_pet(2, deceased: true))!;
    expect(p.name, 'Bruno 2');
    expect(p.clientName, 'Meera Nair');
    expect(p.species, 'Dog');
    expect(p.breed, 'Labrador');
    expect(p.totalVisits, 4);
    expect(p.deceased, isTrue);
    expect(p.linked, isFalse);
    expect(
      petRowFromJson({
        ..._pet(3),
        'isDeceased': null,
        'status': 'Deceased',
      })!.deceased,
      isTrue,
    );
    expect(petRowFromJson({'id': 1}), isNull);
  });

  test('the store loads stats, pages and searches', () async {
    final (container, server) = await _setUp(total: 25);
    final sub = container.listen(petsStore, (_, _) {});
    addTearDown(sub.close);
    final store = container.read(petsStore.notifier);
    await store.refresh();
    var s = container.read(petsStore);
    expect(s.stats.totalPets, 42);
    expect(s.stats.topSpecies, 'Dog');
    expect(s.pets, hasLength(20));
    expect(s.total, 25);

    await store.loadMore();
    s = container.read(petsStore);
    expect(s.pets, hasLength(25));
    expect(s.pets.last.id, 25);

    store.setQuery('bruno');
    await Future<void>.delayed(const Duration(milliseconds: 450));
    final last = server.calls.lastWhere((c) => c.path.endsWith('/listing'));
    expect(last.queryParameters['search'], 'bruno');
    expect(last.queryParameters['page'], 0);
  });

  testWidgets('All Pets fits a phone and opens a pet', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    late ProviderContainer container;
    await tester.runAsync(() async => (container, _) = await _setUp());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const PetsScreen()),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('All Pets'), findsOneWidget);
    expect(find.byTooltip('Create Client'), findsOneWidget);
    expect(find.text('Create Pet'), findsOneWidget);
    expect(find.text('Total Pets'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('Top Species'), findsOneWidget);
    expect(find.text('This month'), findsWidgets);
    expect(find.text('Bruno 1'), findsOneWidget);
    expect(find.text('Deceased'), findsOneWidget);
    expect(find.text('1 visit'), findsOneWidget);
    expect(find.text('Meera Nair'), findsWidgets);
    expect(find.text('APP'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Showing 3 of 3'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a pet opens its profile', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    late ProviderContainer container;
    await tester.runAsync(() async => (container, _) = await _setUp());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const PetsScreen()),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 1));
    }
    await tester.tap(find.text('Bruno 1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PetDetailScreen), findsOneWidget);
  });

  Future<ProviderContainer> pumpPets(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    late ProviderContainer container;
    await tester.runAsync(() async => (container, _) = await _setUp());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const PetsScreen()),
      ),
    );
    await settle(tester);
    return container;
  }

  testWidgets('the pet profile loads its client when opened from the list', (
    tester,
  ) async {
    await pumpPets(tester);
    // The client's name is part of the card: it opens the pet too.
    await tester.tap(find.text('Meera Nair').first);
    await tester.pump();
    await settle(tester);
    expect(find.byType(PetDetailScreen), findsOneWidget);
    expect(find.text('Pet not found'), findsNothing);
    expect(find.text('Bruno 1'), findsWidgets);

    // From All Pets, the pet parent link opens their profile.
    await tester.tap(
      find.descendant(
        of: find.byType(PetDetailScreen),
        matching: find.text('Meera Nair'),
      ),
    );
    await tester.pump();
    await settle(tester);
    expect(find.byType(ClientDetailScreen), findsOneWidget);
  });

  testWidgets('Create Pet shows one sheet at a time', (tester) async {
    await pumpPets(tester);
    expect(find.text('Create Pet'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Create Pet'));
    await settle(tester);
    expect(find.text('Who is the pet parent?'), findsOneWidget);
    expect(find.text('New Client'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);

    // New Client swaps the list for the client form.
    await tester.tap(find.text('New Client'));
    await settle(tester);
    expect(find.text('Who is the pet parent?'), findsNothing);
    expect(find.text('Add a pet parent to your clinic'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);

    // Cancelling it comes back to the list.
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.text('Who is the pet parent?'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);

    // Picking a client swaps the list for Add New Pet, for them.
    await tester.tap(find.text('Meera Nair').last);
    await settle(tester);
    expect(find.text('Who is the pet parent?'), findsNothing);
    expect(find.text('For Meera Nair'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
}
