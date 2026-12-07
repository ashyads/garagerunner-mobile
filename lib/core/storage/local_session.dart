import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The device's key-value store, opened once in `main()` before the first
/// frame and handed in with a provider override. Null when not overridden
/// (widget tests), which simply turns persistence off.
final prefsProvider = Provider<SharedPreferences?>((_) => null);

/// What a signed-in launch needs to skip the login screen.
class SavedSession {
  const SavedSession({required this.phone});
  final String phone;
}

/// Local sign-in record (the auth API is still stubbed, so this is just
/// "who signed in on this device"). When real tokens arrive, keep them in
/// secure storage, not here.
class LocalSession {
  const LocalSession(this._prefs);

  final SharedPreferences? _prefs;

  static const _kSignedIn = 'auth.signedIn';
  static const _kPhone = 'auth.phone';

  SavedSession? read() {
    final p = _prefs;
    if (p == null || p.getBool(_kSignedIn) != true) return null;
    return SavedSession(phone: p.getString(_kPhone) ?? '');
  }

  Future<void> save(String phone) async {
    final p = _prefs;
    if (p == null) return;
    await p.setString(_kPhone, phone);
    await p.setBool(_kSignedIn, true);
  }

  Future<void> clear() async {
    final p = _prefs;
    if (p == null) return;
    await p.remove(_kSignedIn);
    await p.remove(_kPhone);
  }
}

final localSession = Provider<LocalSession>(
  (ref) => LocalSession(ref.watch(prefsProvider)),
);
