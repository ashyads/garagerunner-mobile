import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The installed build's version, read once at launch from the platform
/// (so it always matches `version:` in pubspec.yaml).
class AppVersion {
  const AppVersion(this.version, this.build);

  /// e.g. "1.0.0".
  final String version;

  /// Build number / version code, e.g. "1".
  final String build;

  /// "1.0" for 1.0.0, "1.2.3" otherwise.
  String get short => version.endsWith('.0') && version.split('.').length == 3
      ? version.substring(0, version.length - 2)
      : version;

  /// "Version 1.0 (1)".
  String get label => 'Version $short${build.isEmpty ? '' : ' ($build)'}';

  static Future<AppVersion?> load() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return AppVersion(info.version, info.buildNumber);
    } catch (_) {
      return null;
    }
  }
}

/// Overridden in `main()`; null (hidden) when unavailable, e.g. in tests.
final appVersionProvider = Provider<AppVersion?>((_) => null);
