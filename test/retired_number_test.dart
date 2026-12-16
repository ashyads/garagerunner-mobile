import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/auth/auth_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a session saved on the old test number is signed out', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await LocalSession(prefs).save('9458201982');
    expect(LocalSession(prefs).read(), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(prefs.getBool('auth.signedIn'), isNull);

    await LocalSession(prefs).save('9988776655');
    expect(LocalSession(prefs).read()?.phone, '9988776655');
  });

  test('the test login is 9988776655 with 9876', () async {
    const api = DemoAuthApi();
    expect(DemoAuthApi.testPhone, '9988776655');
    await expectLater(api.verify('9988776655', '4321'), throwsA(anything));
    expect((await api.verify('9988776655', '9876')).user, isNotNull);
  });
}
