import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smart_auth/smart_auth.dart';

import '../../core/api/api_client.dart';
import '../../core/storage/local_session.dart';
import 'auth_api.dart';
import 'auth_user.dart';

/// Must match `OTP_LENGTH` in the web portal (`lib/content.ts`).
const otpLength = 4;
const resendSeconds = 60;

/// Mobile number or email (the two tabs), then the code sent to it.
enum AuthStep { phone, otp, email }

/// Progress of reading the SIM numbers.
enum SimSheetStatus { idle, loading, ready, empty }

/// A number read from one of the phone's SIM cards.
class SimNumber {
  const SimNumber({required this.number, required this.slot, this.carrier});

  /// 10 digits, no country code.
  final String number;
  final int slot;
  final String? carrier;

  String get display => '+91 ${number.substring(0, 5)} ${number.substring(5)}';
}

class AuthState {
  const AuthState({
    this.step = AuthStep.phone,
    this.phone = '',
    this.otp = '',
    this.email = '',
    this.viaEmail = false,
    this.busy = false,
    this.resendIn = 0,
    this.error,
    this.signedIn = false,
    this.simStatus = SimSheetStatus.idle,
    this.simNumbers = const [],
    this.user,
  });

  final AuthStep step;
  final String phone;
  final String otp;
  final String email;

  /// The code went to [email] rather than the phone.
  final bool viaEmail;
  final bool busy;
  final int resendIn;
  final String? error;
  final bool signedIn;
  final SimSheetStatus simStatus;
  final List<SimNumber> simNumbers;

  /// The signed-in user; null before sign-in.
  final AuthUser? user;

  bool get phoneValid => RegExp(r'^[6-9]\d{9}$').hasMatch(phone);
  bool get otpComplete => otp.length == otpLength;
  bool get emailValid =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.trim());

  String get displayPhone => phone.length == 10
      ? '+91 ${phone.substring(0, 5)} ${phone.substring(5)}'
      : '+91 $phone';

  /// Where the code was sent, for "Sent to ...".
  String get displayTarget => viaEmail ? email.trim() : displayPhone;

  AuthState copyWith({
    AuthStep? step,
    String? phone,
    String? otp,
    String? email,
    bool? viaEmail,
    bool? busy,
    int? resendIn,
    String? Function()? error,
    bool? signedIn,
    SimSheetStatus? simStatus,
    List<SimNumber>? simNumbers,
    AuthUser? user,
  }) => AuthState(
    step: step ?? this.step,
    phone: phone ?? this.phone,
    otp: otp ?? this.otp,
    email: email ?? this.email,
    viaEmail: viaEmail ?? this.viaEmail,
    busy: busy ?? this.busy,
    resendIn: resendIn ?? this.resendIn,
    error: error == null ? this.error : error(),
    signedIn: signedIn ?? this.signedIn,
    simStatus: simStatus ?? this.simStatus,
    simNumbers: simNumbers ?? this.simNumbers,
    user: user ?? this.user,
  );
}

/// Phone + OTP sign-in, same flow as the web `/login` page, against the
/// API in [authApiProvider].
class AuthStore extends Notifier<AuthState> {
  Timer? _timer;

  AuthApi get _api => ref.read(authApiProvider);

  @override
  AuthState build() {
    ref.onDispose(() => _timer?.cancel());
    ref.read(apiClientProvider)?.onSessionExpired = _expired;
    // Signed in on this device before: open straight on Home, then check
    // the session is still good in the background.
    final saved = ref.read(localSession).read();
    if (saved == null) return const AuthState();
    Future.microtask(_reloadUser);
    return AuthState(
      phone: saved.phone,
      signedIn: true,
      user: saved.user == null ? null : AuthUser.fromJson(saved.user!),
    );
  }

  void setPhone(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    state = state.copyWith(
      phone: digits.length > 10 ? digits.substring(0, 10) : digits,
      error: () => null,
    );
  }

  void setOtp(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    state = state.copyWith(
      otp: digits.length > otpLength ? digits.substring(0, otpLength) : digits,
      error: () => null,
    );
  }

  bool _simOffered = false;

  /// True the first time it is called in this app launch: the login screen
  /// uses it to open the SIM picker once, on its first frame.
  bool takeLaunchOffer() {
    if (_simOffered) return false;
    _simOffered = true;
    return true;
  }

  static const _simChannel = MethodChannel('crew/sim');

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Reads the numbers stored on the SIM cards (`MainActivity.kt`). Shows
  /// Android's Phone permission prompt if it was not granted yet.
  Future<void> loadSimNumbers() async {
    if (!_android) {
      state = state.copyWith(simStatus: SimSheetStatus.empty);
      return;
    }
    state = state.copyWith(simStatus: SimSheetStatus.loading);
    var numbers = <SimNumber>[];
    try {
      final raw = await _simChannel.invokeListMethod<Map>('getSimNumbers');
      numbers = [
        for (final m in raw ?? const <Map>[])
          if (_last10(m['number'] as String? ?? '') case final n?)
            SimNumber(
              number: n,
              carrier: (m['carrier'] as String?)?.trim(),
              slot: m['slot'] as int? ?? 1,
            ),
      ];
    } on PlatformException {
      numbers = [];
    }
    state = state.copyWith(
      simNumbers: numbers,
      simStatus: numbers.isEmpty ? SimSheetStatus.empty : SimSheetStatus.ready,
    );
  }

  /// Fallback when the SIMs do not store their numbers: Google's Phone
  /// Number Hint sheet (numbers Google knows for this phone).
  /// True when a number was picked.
  Future<bool> useGoogleHint() async {
    if (!_android) return false;
    final result = await SmartAuth.instance.requestPhoneNumberHint();
    if (!result.hasData) return false;
    final n = _last10(result.requireData);
    if (n == null) return false;
    setPhone(n);
    return true;
  }

  /// "+91 98765-43210" -> "9876543210"; null when not a 10-digit number.
  static String? _last10(String value) {
    final d = value.replaceAll(RegExp(r'\D'), '');
    return d.length < 10 ? null : d.substring(d.length - 10);
  }

  /// Sends the code, then moves to the code screen.
  Future<void> requestCode() async {
    final email = state.step == AuthStep.email;
    if (state.busy) return;
    if (email && !state.emailValid) {
      state = state.copyWith(error: () => "That email doesn't look right.");
      return;
    }
    if (!email && !state.phoneValid) return;
    state = state.copyWith(busy: true, error: () => null);
    try {
      if (email) {
        await _api.requestEmailCode(state.email.trim());
      } else {
        await _api.requestCode(state.phone);
      }
      state = state.copyWith(
        busy: false,
        step: AuthStep.otp,
        otp: '',
        viaEmail: email,
      );
      _startTimer();
    } on ApiException catch (e) {
      state = state.copyWith(busy: false, error: () => e.message);
    }
  }

  Future<void> resend() async {
    if (state.resendIn > 0 || state.busy) return;
    state = state.copyWith(otp: '', error: () => null);
    try {
      if (state.viaEmail) {
        await _api.resendEmailCode(state.email.trim());
      } else {
        await _api.resendCode(state.phone);
      }
      _startTimer();
    } on ApiException catch (e) {
      state = state.copyWith(error: () => e.message);
    }
  }

  Future<void> verify() async {
    if (!state.otpComplete || state.busy) return;
    state = state.copyWith(busy: true, error: () => null);
    try {
      final signIn = state.viaEmail
          ? await _api.verifyEmail(state.email.trim(), state.otp)
          : await _api.verify(state.phone, state.otp);
      if (signIn.stage != SignInStage.ready) {
        // Onboarding isn't in the app yet; finish it on the web first.
        await _api.logout();
        state = state.copyWith(
          busy: false,
          otp: '',
          error: () => signIn.stage == SignInStage.onboarding
              ? 'Finish creating your account on garagerunner.com, then log in here.'
              : 'Finish setting up your workspace on garagerunner.com, then log in here.',
        );
        return;
      }
      // A sample-data test login keeps its own number, so a relaunch still
      // knows the session is on sample data (the sample owner has another).
      final sample = !state.viaEmail && isSampleLogin(state.phone);
      await ref
          .read(localSession)
          .save(
            sample ? state.phone : signIn.user.phone ?? state.phone,
            user: signIn.user.raw,
          );
      _timer?.cancel();
      state = state.copyWith(
        busy: false,
        signedIn: true,
        user: signIn.user,
        resendIn: 0,
      );
      // The sign-in reply can leave out the workspace's permissions and
      // plan features, which decide the menu: fetch the full profile now,
      // as a restart would.
      unawaited(_reloadUser());
    } on ApiException catch (e) {
      state = state.copyWith(
        busy: false,
        otp: '',
        // Like the web, a rejected code gets one message; network and
        // server trouble say what happened.
        error: () => e.offline || (e.status ?? 0) >= 500 || e.status == 429
            ? e.message
            : 'Invalid OTP, please try again.',
      );
    }
  }

  /// Switches between the Mobile Number and Email tabs.
  void useEmail(bool email) {
    _timer?.cancel();
    state = state.copyWith(
      step: email ? AuthStep.email : AuthStep.phone,
      otp: '',
      resendIn: 0,
      error: () => null,
    );
  }

  void setEmail(String v) =>
      state = state.copyWith(email: v, error: () => null);

  void editNumber() {
    _timer?.cancel();
    state = state.copyWith(
      step: state.viaEmail ? AuthStep.email : AuthStep.phone,
      otp: '',
      resendIn: 0,
      error: () => null,
    );
  }

  /// Back to the login screen. With a [reason] (session expired) the
  /// number stays filled in and the reason shows under it.
  Future<void> signOut({String? reason}) async {
    _timer?.cancel();
    final api = _api;
    state = reason == null
        ? const AuthState()
        : AuthState(phone: state.phone, error: reason);
    await ref.read(localSession).clear();
    await api.logout();
  }

  /// Folds saved calendar preferences into the signed-in user, like the
  /// web's `setUser({...user, viewMeta})`, so they survive a restart.
  Future<void> mergeViewMeta(Map<String, Object?> meta) async {
    final user = state.user;
    if (user == null) return;
    final old = user.raw['viewMeta'];
    final raw = {
      ...user.raw,
      'viewMeta': {if (old is Map) ...old, ...meta},
    };
    final next = AuthUser.fromJson(raw);
    state = state.copyWith(user: next);
    await ref.read(localSession).saveUser(next.raw);
  }

  /// Refreshes the saved user from `/api/auth/me`. A dead session signs
  /// out; being offline keeps the saved copy.
  Future<void> reloadUser() => _reloadUser();

  Future<void> _reloadUser() async {
    try {
      final user = await _api.me();
      if (!ref.mounted || !state.signedIn) return;
      state = state.copyWith(user: user);
      await ref.read(localSession).saveUser(user.raw);
    } on ApiException catch (e) {
      if (e.unauthorized && ref.mounted) _expired();
    }
  }

  /// The API couldn't refresh the session: back to the login screen.
  void _expired() {
    if (!state.signedIn) return;
    signOut(reason: 'Your session expired. Please log in again.');
  }

  void _startTimer() {
    _timer?.cancel();
    state = state.copyWith(resendIn: resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      final next = state.resendIn - 1;
      state = state.copyWith(resendIn: next < 0 ? 0 : next);
      if (next <= 0) t.cancel();
    });
  }
}

final authStore = NotifierProvider<AuthStore, AuthState>(AuthStore.new);
