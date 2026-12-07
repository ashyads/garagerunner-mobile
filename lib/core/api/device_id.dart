import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/local_session.dart';

/// A random id made on first launch and kept for the life of the install.
/// The login API ties a session to it (the web sends a browser
/// fingerprint here).
class DeviceId {
  DeviceId._();

  static const _key = 'device.id';

  static String of(SharedPreferences? prefs) {
    final saved = prefs?.getString(_key);
    if (saved != null && saved.isNotEmpty) return saved;
    final id = _random();
    prefs?.setString(_key, id);
    return id;
  }

  static String _random() {
    final r = Random.secure();
    return List.generate(
      16,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}

final deviceIdProvider = Provider<String>(
  (ref) => DeviceId.of(ref.watch(prefsProvider)),
);
