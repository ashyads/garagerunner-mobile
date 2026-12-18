import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/api/api_config.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/auth/auth_api.dart';
import 'package:garagerunner_mobile/features/auth/auth_store.dart';
import 'package:garagerunner_mobile/garage/data/garage_owner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/garage_data.dart';

void main() {
  test('a sample-data test login signs in on the phone as the owner', () async {
    // No server unless a build names one: no OTP is ever sent.
    expect(ApiConfig.connected, isFalse);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final owner = garageOwner(sampleGarageData);
    ProviderContainer launch() => ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        demoUserProvider.overrideWithValue(owner),
      ],
    );

    final c = launch();
    final auth = c.read(authStore.notifier)
      ..setPhone('9988776655')
      ..setOtp('9876');
    await auth.verify();
    final user = c.read(authStore).user!;
    expect(user.name, 'Bhupinder Singh');
    expect(user.phone, '8385858885');
    expect(user.isAdmin, isTrue);
    expect(user.workspace?.name, isNotEmpty);
    c.dispose();

    // A relaunch keeps the same account.
    final again = launch();
    addTearDown(again.dispose);
    expect(again.read(authStore).user?.name, 'Bhupinder Singh');
  });

  test('without a backend, any other number can\'t sign in', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [prefsProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    final auth = c.read(authStore.notifier)
      ..setPhone('9123456789')
      ..setOtp('9876');
    await auth.verify();
    expect(c.read(authStore).signedIn, isFalse);
    expect(c.read(authStore).error, contains("Can't reach GarageRunner"));
  });
}
