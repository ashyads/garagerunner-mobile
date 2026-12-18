import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_config.dart';
import '../../core/api/api_client.dart';
import '../../core/api/device_id.dart';
import '../../core/storage/local_session.dart';
import 'auth_user.dart';

/// Sign-in by a one-time code sent by SMS or email; there are no passwords.
abstract interface class AuthApi {
  Future<void> requestCode(String phone);
  Future<void> resendCode(String phone);
  Future<SignIn> verify(String phone, String code);
  Future<void> requestEmailCode(String email);
  Future<void> resendEmailCode(String email);
  Future<SignIn> verifyEmail(String email, String code);
  Future<AuthUser> me();
  Future<void> logout();
}

class HttpAuthApi implements AuthApi {
  HttpAuthApi(this._api, this._deviceId);

  final ApiClient _api;
  final String _deviceId;

  static const countryCode = '+91';

  Map<String, Object> _body(String phone, [String? code]) => {
    'countryCode': countryCode,
    'phone': phone,
    'deviceId': _deviceId,
    'code': ?code,
    // Sessions show on Settings > Security as the app, not the web.
    if (code != null) 'client': 'mobile',
  };

  @override
  Future<void> requestCode(String phone) =>
      _api.post(Endpoints.loginPhone, data: _body(phone));

  @override
  Future<void> resendCode(String phone) =>
      _api.post(Endpoints.resendCode, data: _body(phone));

  @override
  Future<SignIn> verify(String phone, String code) async {
    final res = await _api.post(Endpoints.verifyCode, data: _body(phone, code));
    final data = _data(res);
    final user = data['user'];
    if (user is! Map) {
      throw const ApiException('Invalid OTP, please try again.');
    }
    return SignIn(
      AuthUser.fromJson(Map<String, dynamic>.from(user)),
      SignIn.stageOf(data['current_stage']),
    );
  }

  Map<String, Object> _emailBody(String email, [String? code]) => {
    'email': email,
    'deviceId': _deviceId,
    'code': ?code,
    // Sessions show on Settings > Security as the app, not the web.
    if (code != null) 'client': 'mobile',
  };

  @override
  Future<void> requestEmailCode(String email) =>
      _api.post(Endpoints.loginEmail, data: _emailBody(email));

  @override
  Future<void> resendEmailCode(String email) =>
      _api.post(Endpoints.resendCode, data: _emailBody(email));

  @override
  Future<SignIn> verifyEmail(String email, String code) async {
    final res = await _api.post(
      Endpoints.verifyCode,
      data: _emailBody(email, code),
    );
    final data = _data(res);
    final user = data['user'];
    if (user is! Map) {
      throw const ApiException('Invalid OTP, please try again.');
    }
    return SignIn(
      AuthUser.fromJson(Map<String, dynamic>.from(user)),
      SignIn.stageOf(data['current_stage']),
    );
  }

  @override
  Future<AuthUser> me() async =>
      AuthUser.fromJson(_data(await _api.get(Endpoints.me)));

  @override
  Future<void> logout() async {
    try {
      await _api.post(Endpoints.logout);
    } on ApiException {
      // Signing out locally still works if the server call fails.
    } finally {
      await _api.clearSession();
    }
  }

  /// `{success: true, data: {...}}` → data.
  static Map<String, dynamic> _data(Object? res) {
    if (res is Map && res['success'] != false && res['data'] is Map) {
      return Map<String, dynamic>.from(res['data'] as Map);
    }
    final message = res is Map && res['message'] is String
        ? res['message'] as String
        : 'Something went wrong. Please try again.';
    throw ApiException(message);
  }
}

/// The sample-data test logins and their codes. They sign in on the phone,
/// to the app's sample data, and never reach the server, with or without a
/// backend. Every other number signs in through the server (its own test
/// login is 9123456789, code 9876).
const sampleLogins = {'9988776655': '9876', '9458201982': '4321'};

bool isSampleLogin(String phone) => sampleLogins.containsKey(phone);

/// Sign-in on the phone for the sample-data test logins ([sampleLogins]):
/// each number takes only its own code.
class DemoAuthApi implements AuthApi {
  const DemoAuthApi([this.account = user]);

  /// Who signs in: [user], or the app's own sample account
  /// ([demoUserProvider]).
  final AuthUser account;

  static const user = AuthUser(
    id: 'demo',
    name: 'Dr. Meera Rao',
    phone: '9876543210',
    workspaceId: 'demo',
    workspaces: [
      Workspace(
        id: 'demo',
        name: 'Happy Paws Vet Clinic',
        status: 'active',
        profileName: 'Vet Clinic',
      ),
    ],
    isAdmin: true,
  );

  @override
  Future<void> requestCode(String phone) async {}

  @override
  Future<void> resendCode(String phone) async {}

  @override
  Future<SignIn> verify(String phone, String code) async {
    final testCode = sampleLogins[phone];
    if (testCode != null && code != testCode) {
      throw const ApiException('Invalid OTP, please try again.');
    }
    return SignIn(account, SignInStage.ready);
  }

  @override
  Future<void> requestEmailCode(String email) async {}

  @override
  Future<void> resendEmailCode(String email) async {}

  @override
  Future<SignIn> verifyEmail(String email, String code) async =>
      SignIn(account, SignInStage.ready);

  @override
  Future<AuthUser> me() async => account;

  @override
  Future<void> logout() async {}
}

/// Every call fails as unreachable: the app was built without a backend
/// (`API_BASE_URL`), so only the sample-data test logins can sign in.
class NoServerAuthApi implements AuthApi {
  const NoServerAuthApi();

  static const _down = ApiException(
    "Can't reach GarageRunner. Check your internet connection.",
  );

  @override
  Future<void> requestCode(String phone) async => throw _down;
  @override
  Future<void> resendCode(String phone) async => throw _down;
  @override
  Future<SignIn> verify(String phone, String code) async => throw _down;
  @override
  Future<void> requestEmailCode(String email) async => throw _down;
  @override
  Future<void> resendEmailCode(String email) async => throw _down;
  @override
  Future<SignIn> verifyEmail(String email, String code) async => throw _down;
  @override
  Future<AuthUser> me() async => throw _down;
  @override
  Future<void> logout() async {}
}

/// Sends each sign-in where its number belongs: the sample-data test
/// logins to [sample], everyone else (and email) to [live]. `me` and
/// `logout` follow the number signed in on this device.
class ByNumberAuthApi implements AuthApi {
  ByNumberAuthApi({
    required this.live,
    required this.sample,
    required this.signedInPhone,
  });

  final AuthApi live;
  final AuthApi sample;
  final String? Function() signedInPhone;

  AuthApi _for(String phone) => isSampleLogin(phone) ? sample : live;
  AuthApi get _current => _for(signedInPhone() ?? '');

  @override
  Future<void> requestCode(String phone) => _for(phone).requestCode(phone);
  @override
  Future<void> resendCode(String phone) => _for(phone).resendCode(phone);
  @override
  Future<SignIn> verify(String phone, String code) =>
      _for(phone).verify(phone, code);
  @override
  Future<void> requestEmailCode(String email) => live.requestEmailCode(email);
  @override
  Future<void> resendEmailCode(String email) => live.resendEmailCode(email);
  @override
  Future<SignIn> verifyEmail(String email, String code) =>
      live.verifyEmail(email, code);
  @override
  Future<AuthUser> me() => _current.me();
  @override
  Future<void> logout() => _current.logout();
}

/// The account the sample-data test logins sign in as. The app overrides
/// it with its own sample owner.
final demoUserProvider = Provider<AuthUser>((_) => DemoAuthApi.user);

final authApiProvider = Provider<AuthApi>((ref) {
  final api = ref.watch(apiClientProvider);
  return ByNumberAuthApi(
    live: api == null
        ? const NoServerAuthApi()
        : HttpAuthApi(api, ref.watch(deviceIdProvider)),
    sample: DemoAuthApi(ref.watch(demoUserProvider)),
    signedInPhone: () => ref.read(localSession).read()?.phone,
  );
});
