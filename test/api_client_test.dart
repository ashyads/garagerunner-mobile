import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/auth/auth_store.dart';
import 'package:garagerunner_mobile/features/session/session_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';

/// Same shape as devapi's `/api/auth/verify/code` user.
final user = {
  'id': 7,
  'email': 'asha@example.com',
  'profiles': [
    {'id': 570, 'name': 'Veterinary', 'meta': null},
  ],
  'isAdmin': false,
  'isImpersonating': false,
  'name': 'Asha Verma',
  'phone': '9876543210',
  'permissions': ['user.view'],
  'workspaceId': 3,
  'workspaces': [
    {
      'id': 3,
      'name': 'Tail Waggers',
      'status': 'Active',
      'profile': null,
      'subscription': null,
      'roles': ['Owner'],
      'permissions': ['calendar.view', 'customer.view'],
    },
  ],
};

void main() {
  test('fetches CSRF once and sends it with the session headers', () async {
    final server = FakeServer({
      'GET /api/auth/csrf': (_) =>
          ok(null, cookies: ['XSRF-TOKEN=tok123; Path=/']),
      'GET /api/ping': (_) => ok({'success': true}),
    });
    final api = client(server);
    await api.get('/api/ping');
    await api.get('/api/ping');

    expect(server.paths, ['/api/auth/csrf', '/api/ping', '/api/ping']);
    final h = server.calls.last.headers;
    expect(h['X-XSRF-TOKEN'], 'tok123');
    expect(h['X-Client-Type'], 'mobile');
  });

  test('shows the first validation error, then the message', () async {
    final server = FakeServer({
      'GET /api/auth/csrf': (_) => ok(null, cookies: ['XSRF-TOKEN=t; Path=/']),
      'POST /api/a': (_) => reject(422, {
        'message': 'The given data was invalid.',
        'errors': {
          'phone': ['Phone number is not registered.'],
        },
      }),
      'POST /api/b': (_) => reject(400, {'message': 'Blocked'}),
    });
    final api = client(server);
    await expectLater(
      api.post('/api/a'),
      throwsA(
        isA<ApiException>()
            .having(
              (e) => e.message,
              'message',
              'Phone number is not registered.',
            )
            .having((e) => e.fields['phone'], 'field', isNotNull),
      ),
    );
    await expectLater(
      api.post('/api/b'),
      throwsA(isA<ApiException>().having((e) => e.message, 'm', 'Blocked')),
    );
  });

  test('refreshes once on 401 and retries', () async {
    var refreshed = false;
    final server = FakeServer({
      'GET /api/auth/csrf': (_) => ok(null, cookies: ['XSRF-TOKEN=t; Path=/']),
      'POST /api/auth/refresh': (_) {
        refreshed = true;
        return ok({'success': true});
      },
      'GET /api/me': (_) =>
          refreshed ? ok({'success': true}) : reject(401, {'message': 'x'}),
    });
    final api = client(server);
    expect(await api.get('/api/me'), {'success': true});
    expect(server.paths.where((p) => p == '/api/auth/refresh').length, 1);
  });

  test('a dead session reports expiry', () async {
    var expired = 0;
    final server = FakeServer({
      'GET /api/auth/csrf': (_) => ok(null, cookies: ['XSRF-TOKEN=t; Path=/']),
      'POST /api/auth/refresh': (_) => reject(401, {'message': 'no'}),
      'GET /api/me': (_) => reject(401, {'message': 'no'}),
    });
    final api = client(server)..onSessionExpired = () => expired++;
    await expectLater(
      api.get('/api/me'),
      throwsA(isA<ApiException>().having((e) => e.unauthorized, '401', true)),
    );
    expect(expired, 1);
  });

  group('login against the API', () {
    late FakeServer server;
    late SharedPreferences prefs;

    ProviderContainer launch() => ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      server = FakeServer({
        'GET /api/auth/csrf': (_) =>
            ok(null, cookies: ['XSRF-TOKEN=t; Path=/']),
        'POST /api/auth/login/phone': (o) =>
            (o.data as Map)['phone'] == '9000000000'
            ? reject(422, {
                'errors': {'phone': 'This number is not registered.'},
              })
            : ok({'success': true}),
        'POST /api/auth/verify/code': (o) => (o.data as Map)['code'] == '1234'
            ? ok({
                'success': true,
                'data': {'user': user, 'current_stage': 'profile_completion'},
              })
            : reject(422, {'message': 'Invalid code'}),
        'GET /api/auth/me': (_) => ok({'success': true, 'data': user}),
        'POST /api/auth/logout': (_) => ok({'success': true}),
      });
    });

    test('unknown number shows the server error on the phone step', () async {
      final c = launch();
      addTearDown(c.dispose);
      final auth = c.read(authStore.notifier)..setPhone('9000000000');
      await auth.requestCode();
      final s = c.read(authStore);
      expect(s.step, AuthStep.phone);
      expect(s.error, 'This number is not registered.');
    });

    test('code, wrong OTP, right OTP, session, logout', () async {
      final c = launch();
      addTearDown(c.dispose);
      final auth = c.read(authStore.notifier)..setPhone('9876543210');
      await auth.requestCode();
      expect(c.read(authStore).step, AuthStep.otp);
      final body = server.calls.last.data as Map;
      expect(body['countryCode'], '+91');
      expect(body['deviceId'], isNotEmpty);

      auth.setOtp('9999');
      await auth.verify();
      expect(c.read(authStore).signedIn, isFalse);
      expect(c.read(authStore).error, 'Invalid OTP, please try again.');

      auth.setOtp('1234');
      await auth.verify();
      expect(c.read(authStore).signedIn, isTrue);
      final session = c.read(sessionStore);
      expect(session.userName, 'Asha Verma');
      expect(session.workspaceName, 'Tail Waggers');
      expect(session.workspacePending, isFalse);
      expect(c.read(authStore).user?.businessType, 'Veterinary');
      expect(session.can('calendar.view'), isTrue);
      expect(session.can('user.view'), isFalse);

      // Relaunch: signed in from the saved user, then /me reloads it.
      final again = launch();
      addTearDown(again.dispose);
      expect(again.read(authStore).signedIn, isTrue);
      expect(again.read(sessionStore).workspaceName, 'Tail Waggers');
      await pumpEventQueue();
      expect(server.paths.last, '/api/auth/me');

      await again.read(authStore.notifier).signOut();
      expect(server.paths.last, '/api/auth/logout');
      expect(again.read(authStore).signedIn, isFalse);
      expect(LocalSession(prefs).read(), isNull);
    });

    test('an expired session on relaunch goes back to login', () async {
      await LocalSession(prefs).save('9876543210', user: user);
      server.routes['GET /api/auth/me'] = (_) => reject(401, {'message': 'x'});
      server.routes['POST /api/auth/refresh'] = (_) =>
          reject(401, {'message': 'x'});
      final c = launch();
      addTearDown(c.dispose);
      expect(c.read(authStore).signedIn, isTrue);
      await pumpEventQueue();
      final s = c.read(authStore);
      expect(s.signedIn, isFalse);
      expect(s.phone, '9876543210');
      expect(s.error, contains('expired'));
    });
  });
}
