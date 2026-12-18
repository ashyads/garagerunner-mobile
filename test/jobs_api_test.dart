import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/auth/auth_store.dart';
import 'package:garagerunner_mobile/garage/data/garage_api.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/api/api_config.dart';
import 'package:garagerunner_mobile/garage/data/garage_data.dart';
import 'package:garagerunner_mobile/garage/data/garage_models.dart';
import 'package:garagerunner_mobile/garage/data/garage_stores.dart';
import 'package:garagerunner_mobile/garage/data/job_board_store.dart';
import 'package:garagerunner_mobile/garage/data/jobs_api.dart';

import 'support/fake_server.dart';
import 'support/garage_data.dart';

Map<String, Object?> apiJob(String no, String status) => {
  'id': 'x$no',
  'number': no,
  'vehicle': 'Hyundai Creta 2022',
  'plate': 'HR26DQ5551',
  'customer': 'Rajesh Kumar',
  'service': 'General Service',
  'manager': null,
  'mechanic': 'Ravi',
  'estimated_cost': 3700,
  'priority': 'high',
  'urgent': true,
  'status': status,
  'stage_entered_at': DateTime.now()
      .subtract(const Duration(minutes: 30))
      .toUtc()
      .toIso8601String(),
  'created_at': DateTime.now().toUtc().toIso8601String(),
};

void main() {
  test('maps job cards the way the screens show them', () {
    final now = DateTime(2026, 12, 18, 12);
    expect(inStageLabel('2026-12-18T09:00:00', now: now), '3 h');
    expect(createdLabel('2026-12-17T09:15:00', now: now), 'Yesterday');
    final card = jobCardFromApi(apiJob('JC-004', 'waiting-parts'));
    expect(card.id, 'JC-004');
    expect(card.status, JobCardStatus.waiting);
    expect(card.manager, 'Unassigned');
    final job = jobFromApi(apiJob('JC-004', 'ready'));
    expect((job.id, job.mechanic, job.urgent), ('JC-004', 'Ravi', true));
    expect(job.inStage, '30 min');
  });

  test('the board loads from the server and sends moves there', () async {
    var status = 'received';
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET ${GarageEndpoints.jobBoard}': (_) => ok({
        'stages': [
          for (final s in JobStage.values)
            {
              'id': s.id,
              'jobs': [if (s.id == status) apiJob('JC-001', status)],
            },
        ],
      }),
      'GET ${GarageEndpoints.jobCards}': (_) => ok({
        'items': [apiJob('JC-001', status)],
        'total': 1,
        'skip': 0,
        'limit': 200,
      }),
      'POST ${GarageEndpoints.jobCardMove('JC-001')}': (o) {
        status = (o.data as Map)['to'] as String;
        return ok(apiJob('JC-001', status));
      },
      'GET ${GarageEndpoints.today}': (_) => ok({'in_workshop': 1}),
    });
    final c = ProviderContainer(
      overrides: [
        garageDataOverride,
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    addTearDown(c.dispose);
    c.listen(jobBoardStore, (_, _) {});
    c.listen(jobCardsStore, (_, _) {});
    await pumpEventQueue();
    final job = c.read(jobBoardStore)[JobStage.received]!.single;
    expect(job.jobNo, 'JC-001');

    c.read(jobBoardStore.notifier).move(job, JobStage.inProgress);
    await pumpEventQueue();
    expect(status, 'in-progress');
    expect(c.read(jobBoardStore)[JobStage.inProgress]!.single.id, 'JC-001');
    expect(c.read(jobCardsStore).single.status, JobCardStatus.inProgress);
  });

  test('a refused move goes back and says why', () async {
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET ${GarageEndpoints.jobBoard}': (_) => ok({
        'stages': [
          {
            'id': 'received',
            'jobs': [apiJob('JC-001', 'received')],
          },
        ],
      }),
      'GET ${GarageEndpoints.jobCards}': (_) =>
          ok({'items': [], 'total': 0, 'skip': 0, 'limit': 200}),
      'POST ${GarageEndpoints.jobCardMove('JC-001')}': (_) =>
          reject(400, {'message': 'A job moves one stage at a time'}),
    });
    final c = ProviderContainer(
      overrides: [
        garageDataOverride,
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    addTearDown(c.dispose);
    final said = <String?>[];
    c.listen(jobBoardError, (_, m) => said.add(m));
    c.listen(jobBoardStore, (_, _) {});
    await pumpEventQueue();
    final job = c.read(jobBoardStore)[JobStage.received]!.single;
    c.read(jobBoardStore.notifier).move(job, JobStage.inProgress);
    await pumpEventQueue();
    expect(said.whereType<String>().last, 'A job moves one stage at a time');
    expect(c.read(jobBoardStore)[JobStage.received]!.single.id, 'JC-001');
  });

  test('a sample-data login uses sample data, even with a backend', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final server = FakeServer({});
    final c = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        garageDataOverride,
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    addTearDown(c.dispose);
    final auth = c.read(authStore.notifier)
      ..setPhone('9988776655')
      ..setOtp('9876');
    await auth.verify();
    // The screens open after sign-in.
    c.listen(jobBoardStore, (_, _) {});
    await pumpEventQueue();
    expect(c.read(authStore).signedIn, isTrue);
    expect(c.read(garageApiProvider), isNull);
    expect(c.read(jobBoardStore).values.expand((j) => j), isNotEmpty);
    expect(server.calls, isEmpty);
  });
}
