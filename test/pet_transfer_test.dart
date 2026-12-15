import 'dart:convert';

import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/clients/clients_store.dart';
import 'package:garagerunner_mobile/features/clients/pet_transfer.dart';
import 'package:garagerunner_mobile/features/clients/pet_transfer_sheets.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

const _ws = '/api/workspaces/3';
const _pet = '$_ws/customers/7/pets/4';
const _t = '$_pet/ownership-transfer';

Map<String, Object?> _profile(int id, String name, Map<String, Object?> f) => {
  'petId': id,
  'name': name,
  'fields': f,
  'recordCount': 3,
  'canMerge': true,
  'mergeBlockers': <Object>[],
};

Object? _body(RequestOptions o) =>
    o.data is String ? jsonDecode(o.data as String) : o.data;

void main() {
  late FakeServer server;
  late ProviderContainer c;
  var openAppointments = true;

  setUp(() async {
    openAppointments = true;
    server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
      'GET $_ws/customers': (_) => ok({
        'success': true,
        'data': [
          {'id': 7, 'name': 'viren shah', 'phone': '9876543210'},
          {'id': 8, 'name': 'neha rao', 'phone': '9123456780'},
        ],
        'total': 2,
      }),
      'GET $_ws/customers/7': (_) => ok({
        'success': true,
        'data': {'id': 7, 'name': 'viren shah', 'phone': '9876543210'},
      }),
      'GET $_ws/categories': (_) => ok({'success': true, 'data': []}),
      'GET $_t/blockers': (_) => ok({'success': true, 'data': []}),
      'GET $_t/appointments': (_) => ok({
        'success': true,
        'data': {
          'appointments': [
            if (openAppointments)
              {
                'id': 31,
                'bookingNumber': 'B-31',
                'startDate': '2026-12-09 10:00:00.0',
                'status': 'Confirmed',
                'action': 'Cancelled',
              },
          ],
          'fingerprint': 'appt-fp',
        },
      }),
      'POST $_t/appointments/resolve': (_) {
        openAppointments = false;
        return ok({
          'success': true,
          'data': {'appointments': [], 'fingerprint': 'appt-fp2'},
        });
      },
      'GET $_t/preview': (_) => ok({
        'success': true,
        'data': {
          'petName': 'Bruno',
          'counts': {'appointments': 2, 'invoices': 1},
          'canTransfer': true,
          'blockers': [
            {'code': 'DUPLICATE_PET_NAME', 'message': 'Same name'},
          ],
          'warnings': ['Reminders move too'],
          'removesFurrcrewLink': false,
          'sourceProfile': _profile(4, 'bruno', {
            'breed': 'Beagle',
            'color': '',
            'microchip': 'MC-1',
          }),
          'matchingPets': [
            _profile(40, 'bruno', {
              'breed': 'Beagle Mix',
              'color': 'Brown',
              'microchip': '',
            }),
          ],
          'fingerprint': 'prev-fp',
        },
      }),
      'POST $_t': (_) => ok({
        'success': true,
        'data': {
          'petId': 40,
          'destinationCustomerId': 8,
          'petName': 'Bruno',
          'destinationCustomerName': 'Neha Rao',
        },
      }),
      'GET $_pet/merge/preview': (_) => ok({
        'success': true,
        'data': {
          'survivor': _profile(4, 'bruno', {
            'species': 'Dog',
            'breed': 'Beagle',
            'color': '',
          }),
          'candidates': [
            _profile(5, 'max', {'species': 'Dog', 'breed': 'Pug'}),
            _profile(6, 'brunoo', {
              'species': 'Dog',
              'breed': 'Beagle Mix',
              'color': 'Brown',
            }),
          ],
          'fingerprint': 'merge-fp',
          'activityBlockers': {
            '5': [
              {'code': 'OPEN_VISIT', 'message': 'Has an open visit'},
            ],
          },
        },
      }),
      'POST $_pet/merge': (_) => ok({
        'success': true,
        'data': {'petId': 4, 'name': 'Bruno'},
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
    c.listen(transferStore((7, 4)), (_, _) {});
    c.listen(mergeStore((7, 4)), (_, _) {});
    await pumpEventQueue();
  });

  RequestOptions last(String method, String path) =>
      server.calls.lastWhere((o) => o.method == method && o.path == path);

  test('similar pet names match prefixes and near spellings', () {
    expect(similarPetName('Bruno', 'brunoo'), isTrue);
    expect(similarPetName('Max', 'Maxie'), isTrue);
    expect(similarPetName('Bella', 'Belle'), isTrue);
    expect(similarPetName('Bruno', 'Max'), isFalse);
    expect(defaultSide('MC-1', ''), 'source');
    expect(defaultSide('', 'Brown'), 'destination');
    expect(defaultSide('Beagle', 'Beagle Mix'), 'destination');
  });

  test('transfer resolves open appointments, then merges with the '
      'existing pet', () async {
    final store = c.read(transferStore((7, 4)).notifier);
    store.open();
    await pumpEventQueue();
    var s = c.read(transferStore((7, 4)));
    expect(s.step, TransferStep.gate);
    expect(s.review!.appointments.single.bookingNumber, 'B-31');
    expect(s.review!.appointments.single.completes, isFalse);

    await store.resolveAppointments();
    expect(_body(last('POST', '$_t/appointments/resolve')), {
      'expectedFingerprint': 'appt-fp',
    });
    s = c.read(transferStore((7, 4)));
    expect(s.step, TransferStep.select);

    // Search leaves out the current owner.
    store.setQuery('rao');
    await Future<void>.delayed(const Duration(milliseconds: 420));
    await pumpEventQueue();
    s = c.read(transferStore((7, 4)));
    expect(s.results.map((x) => x.id), [8]);
    store.select(s.results.single);

    await store.prepare(const TransferTarget(id: 8, name: 'Neha Rao'));
    expect(
      last('GET', '$_t/preview').queryParameters['destinationCustomerId'],
      8,
    );
    s = c.read(transferStore((7, 4)));
    expect(s.step, TransferStep.confirm);
    // A duplicate name is a choice, not a blocker.
    expect(s.preview!.hardBlockers, isEmpty);
    expect(s.mergeTargetId, 40);
    expect(s.action, isNull);
    expect(s.canConfirm, isFalse);

    store.chooseAction(TransferAction.merge);
    s = c.read(transferStore((7, 4)));
    // Only differing fields; keep the filled side.
    expect(s.choices, {
      'breed': 'destination',
      'color': 'destination',
      'microchip': 'source',
    });
    store.chooseField('breed', 'source');
    expect(
      c.read(transferStore((7, 4))).confirmLabel,
      'Merge & Transfer Ownership',
    );

    final r = await store.confirm();
    expect(r!.destinationId, 8);
    final body = _body(last('POST', _t)) as Map;
    expect(body['destinationCustomerId'], 8);
    expect(body['action'], 'MERGE');
    expect(body['destinationPetId'], 40);
    expect(body['fieldChoices'], {
      'breed': 'source',
      'color': 'destination',
      'microchip': 'source',
    });
    expect(body['expectedFingerprint'], 'prev-fp');
    expect(body['requestId'], isNotEmpty);
    expect(body.containsKey('transferredPetName'), isFalse);
  });

  test('transfer as a new pet needs a distinct name', () async {
    openAppointments = false;
    final store = c.read(transferStore((7, 4)).notifier);
    store.open();
    await pumpEventQueue();
    await store.prepare(const TransferTarget(id: 8, name: 'Neha Rao'));
    store.chooseAction(TransferAction.transferNew);
    var s = c.read(transferStore((7, 4)));
    expect(s.newName, 'Bruno');
    expect(s.duplicateNewName, isTrue);
    expect(s.canConfirm, isFalse);

    store.setNewName('Bruno Jr');
    s = c.read(transferStore((7, 4)));
    expect(s.canConfirm, isTrue);
    expect(s.confirmLabel, 'Transfer as New Pet');
    await store.confirm();
    final body = _body(last('POST', _t)) as Map;
    expect(body['action'], 'TRANSFER_NEW');
    expect(body['transferredPetName'], 'Bruno Jr');
    expect(body.containsKey('fieldChoices'), isFalse);
  });

  test('merge lists similar names first and stops on open work', () async {
    final store = c.read(mergeStore((7, 4)).notifier);
    await store.open();
    var s = c.read(mergeStore((7, 4)));
    expect(s.candidates.map((p) => p.name), ['Brunoo', 'Max']);

    store.select(5);
    store.next();
    s = c.read(mergeStore((7, 4)));
    expect(s.activityBlockers.single.$2.message, 'Has an open visit');
    expect(s.step, 1);

    store.select(6);
    store.next();
    s = c.read(mergeStore((7, 4)));
    expect(s.step, 2);
    expect(s.sideOf('color'), 'destination');
    expect(s.sideOf('breed'), 'destination');
    store.choose('breed', 'source');
    final r = await store.confirm();
    expect(r!.petId, 4);
    expect(_body(last('POST', '$_pet/merge')), {
      'duplicatePetId': 6,
      'fieldChoices': {'breed': 'source'},
      'expectedFingerprint': 'merge-fp',
    });
  });

  testWidgets('Merge Pet sheet steps from pick to compare to merge', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    final pet = Pet(
      id: 4,
      name: 'Bruno',
      species: 'Dog',
      breed: 'beagle',
      sex: 'Male',
      dob: DateTime(2022),
      weightKg: 10,
      color: '',
      avatar: Colors.brown,
    );
    final client = Client(
      id: 7,
      name: 'Viren Shah',
      phone: '9876543210',
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => openMergeRemote(context, ref, client, pet),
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

    await tester.tap(find.text('Brunoo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('CHOOSE DETAILS TO KEEP'), findsOneWidget);

    // Keep this profile's breed.
    await tester.tap(find.text('Beagle'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Merge Pets'));
    await tester.tap(find.text('Merge Pets'));
    await settle();
    await tester.pumpAndSettle();

    expect(_body(last('POST', '$_pet/merge')), {
      'duplicatePetId': 6,
      'fieldChoices': {'breed': 'source'},
      'expectedFingerprint': 'merge-fp',
    });
    expect(find.text('CHOOSE DETAILS TO KEEP'), findsNothing);
  });
}
