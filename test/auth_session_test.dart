import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/auth/auth_store.dart';
import 'package:garagerunner_mobile/features/shell/nav_access.dart';
import 'package:garagerunner_mobile/features/shell/shell_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

/// A fresh app launch over the same device storage.
ProviderContainer _launch(SharedPreferences prefs) =>
    ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);

void main() {
  test('logging out and in again starts on the first tab', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = _launch(prefs);
    addTearDown(c.dispose);
    c.listen(shellStore, (_, _) {});
    final auth = c.read(authStore.notifier)
      ..setPhone('9876543210')
      ..setOtp('1234');
    await auth.verify();
    c.read(shellStore.notifier).selectTab(2);
    expect(c.read(shellStore).tabIndex, 2);

    await auth.signOut();
    auth
      ..setPhone('9876543210')
      ..setOtp('1234');
    await auth.verify();
    expect(c.read(authStore).signedIn, isTrue);
    expect(c.read(shellStore).tabIndex, 0);
  });

  test('sign-in survives a relaunch and logout clears it', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    // First launch: not signed in, sign in with phone + code.
    final first = _launch(prefs);
    expect(first.read(authStore).signedIn, isFalse);
    final auth = first.read(authStore.notifier)
      ..setPhone('9876543210')
      ..setOtp('1234');
    await auth.verify();
    expect(first.read(authStore).signedIn, isTrue);
    first.dispose();

    // Relaunch: lands signed in, with the same number.
    final second = _launch(prefs);
    expect(second.read(authStore).signedIn, isTrue);
    expect(second.read(authStore).phone, '9876543210');

    // Logout, then relaunch: back to the login screen.
    await second.read(authStore.notifier).signOut();
    expect(second.read(authStore).signedIn, isFalse);
    second.dispose();
    final third = _launch(prefs);
    expect(third.read(authStore).signedIn, isFalse);
    third.dispose();
  });

  test(
    'the full menu shows right after sign-in, not only after a restart',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const perms = [
        'calendar.view.all',
        'settings.view',
        'inventory.stock.view',
      ];
      final server = FakeServer({
        'GET /api/auth/csrf': csrf,
        // The sign-in reply has no plan features.
        'POST /api/auth/verify/code': (_) => ok({
          'success': true,
          'data': {
            'user': userJson(permissions: perms),
            'current_stage': 'dashboard',
          },
        }),
        'GET /api/auth/me': (_) => ok({
          'success': true,
          'data': userJson(
            permissions: perms,
            features: {'inventoryManagement': 2},
          ),
        }),
      });
      final c = ProviderContainer(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          apiClientProvider.overrideWithValue(client(server)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(authStore, (_, _) {});
      final auth = c.read(authStore.notifier)
        ..setPhone('9876543210')
        ..setOtp('1234');
      await auth.verify();
      await pumpEventQueue();
      expect(server.paths, contains('/api/auth/me'));
      expect([
        for (final e in c.read(mainNavProvider)) e.title,
      ], contains('Inventory'));
    },
  );
}
