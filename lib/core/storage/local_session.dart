import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The device's key-value store, opened once in `main()` before the first
/// frame and handed in with a provider override. Null when not overridden
/// (widget tests), which simply turns persistence off.
final prefsProvider = Provider<SharedPreferences?>((_) => null);

/// What a signed-in launch needs to skip the login screen.
class SavedSession {
  const SavedSession({required this.phone, this.user});
  final String phone;

  /// The last `/api/auth/me` response, so names show before it reloads.
  final Map<String, dynamic>? user;
}

/// Local sign-in record: who signed in on this device. The session itself
/// lives in the API client's cookie jar.
class LocalSession {
  const LocalSession(this._prefs);

  final SharedPreferences? _prefs;

  static const _kSignedIn = 'auth.signedIn';
  static const _kPhone = 'auth.phone';
  static const _kUser = 'auth.user';

  /// Numbers no saved session may stay signed in on.
  static const retiredNumbers = {'9458201982'};

  static String _lastTen(String phone) {
    final d = phone.replaceAll(RegExp(r'\D'), '');
    return d.length > 10 ? d.substring(d.length - 10) : d;
  }

  SavedSession? read() {
    final p = _prefs;
    if (p == null || p.getBool(_kSignedIn) != true) return null;
    final phone = p.getString(_kPhone) ?? '';
    // The test login moved off 9458201982, the owner's own number: a session
    // still signed in on it ends here.
    if (retiredNumbers.contains(_lastTen(phone))) {
      clear();
      return null;
    }
    return SavedSession(
      phone: phone,
      user: _decode(p.getString(_kUser)),
    );
  }

  Future<void> save(String phone, {Map<String, dynamic>? user}) async {
    final p = _prefs;
    if (p == null) return;
    await p.setString(_kPhone, phone);
    if (user != null) await saveUser(user);
    await p.setBool(_kSignedIn, true);
  }

  Future<void> saveUser(Map<String, dynamic> user) async {
    await _prefs?.setString(_kUser, jsonEncode(user));
  }

  Future<void> clear() async {
    final p = _prefs;
    if (p == null) return;
    await p.remove(_kSignedIn);
    await p.remove(_kPhone);
    await p.remove(_kUser);
  }

  static Map<String, dynamic>? _decode(String? s) {
    if (s == null) return null;
    try {
      final v = jsonDecode(s);
      return v is Map<String, dynamic> ? v : null;
    } on FormatException {
      return null;
    }
  }
}

final localSession = Provider<LocalSession>(
  (ref) => LocalSession(ref.watch(prefsProvider)),
);
