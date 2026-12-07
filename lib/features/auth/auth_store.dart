import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smart_auth/smart_auth.dart';

import '../../core/storage/local_session.dart';

/// Must match `OTP_LENGTH` in the web portal (`lib/content.ts`).
const otpLength = 4;
const resendSeconds = 60;

enum AuthStep { phone, otp }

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
    this.busy = false,
    this.resendIn = 0,
    this.error,
    this.signedIn = false,
    this.simStatus = SimSheetStatus.idle,
    this.simNumbers = const [],
  });

  final AuthStep step;
  final String phone;
  final String otp;
  final bool busy;
  final int resendIn;
  final String? error;
  final bool signedIn;
  final SimSheetStatus simStatus;
  final List<SimNumber> simNumbers;

  bool get phoneValid => RegExp(r'^[6-9]\d{9}$').hasMatch(phone);
  bool get otpComplete => otp.length == otpLength;

  String get displayPhone => phone.length == 10
      ? '+91 ${phone.substring(0, 5)} ${phone.substring(5)}'
      : '+91 $phone';

  AuthState copyWith({
    AuthStep? step,
    String? phone,
    String? otp,
    bool? busy,
    int? resendIn,
    String? Function()? error,
    bool? signedIn,
    SimSheetStatus? simStatus,
    List<SimNumber>? simNumbers,
  }) => AuthState(
    step: step ?? this.step,
    phone: phone ?? this.phone,
    otp: otp ?? this.otp,
    busy: busy ?? this.busy,
    resendIn: resendIn ?? this.resendIn,
    error: error == null ? this.error : error(),
    signedIn: signedIn ?? this.signedIn,
    simStatus: simStatus ?? this.simStatus,
    simNumbers: simNumbers ?? this.simNumbers,
  );
}

/// Phone + OTP sign-in, same flow as the web `/login` page.
///
/// The API calls are stubbed: any valid number gets a code and any
/// 4-digit code signs in. Swap [_requestCode] and [_verify] for the real
/// endpoints when the API client is added.
class AuthStore extends Notifier<AuthState> {
  Timer? _timer;

  @override
  AuthState build() {
    ref.onDispose(() => _timer?.cancel());
    // Signed in on this device before: open straight on Home.
    final saved = ref.read(localSession).read();
    if (saved != null) return AuthState(phone: saved.phone, signedIn: true);
    return const AuthState();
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

  /// Moves to the code screen at once; the code is requested in the
  /// background.
  Future<void> requestCode() async {
    if (!state.phoneValid || state.busy) return;
    state = state.copyWith(step: AuthStep.otp, otp: '', error: () => null);
    _startTimer();
    await _requestCode(state.phone);
  }

  Future<void> resend() async {
    if (state.resendIn > 0) return;
    await _requestCode(state.phone);
    _startTimer();
  }

  Future<void> verify() async {
    if (!state.otpComplete || state.busy) return;
    state = state.copyWith(busy: true, error: () => null);
    final ok = await _verify(state.phone, state.otp);
    if (ok) await ref.read(localSession).save(state.phone);
    state = ok
        ? state.copyWith(busy: false, signedIn: true)
        : state.copyWith(
            busy: false,
            otp: '',
            error: () => 'That code is not right. Try again.',
          );
  }

  void editNumber() {
    _timer?.cancel();
    state = state.copyWith(
      step: AuthStep.phone,
      otp: '',
      resendIn: 0,
      error: () => null,
    );
  }

  Future<void> signOut() async {
    _timer?.cancel();
    state = const AuthState();
    await ref.read(localSession).clear();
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

  // ── API stubs ───────────────────────────────────────────
  Future<void> _requestCode(String phone) =>
      Future.delayed(const Duration(milliseconds: 700));

  Future<bool> _verify(String phone, String otp) async {
    await Future.delayed(const Duration(milliseconds: 700));
    return otp.length == otpLength;
  }
}

final authStore = NotifierProvider<AuthStore, AuthState>(AuthStore.new);
