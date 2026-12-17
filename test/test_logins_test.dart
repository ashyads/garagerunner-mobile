import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/auth/auth_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('both test numbers sign in with their own code only', () async {
    const api = DemoAuthApi();
    await expectLater(api.verify('9988776655', '4321'), throwsA(anything));
    expect((await api.verify('9988776655', '9876')).user, isNotNull);
    await expectLater(api.verify('9458201982', '9876'), throwsA(anything));
    expect((await api.verify('9458201982', '4321')).user, isNotNull);
  });

  test('a session on either test number stays signed in', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    for (final phone in ['9458201982', '9988776655']) {
      await LocalSession(prefs).save(phone);
      expect(LocalSession(prefs).read()?.phone, phone);
    }
  });
}
