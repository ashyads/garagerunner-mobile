import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';

import '../theme/app_tone.dart';
import '../theme/app_typography.dart';
import '../widgets/app_button.dart';

enum DeviceAccess {
  camera(
    'camera',
    LucideIcons.camera,
    'Allow camera access',
    'GarageRunner uses the camera to take profile, vehicle and job '
        'photos. You only need to allow this once.',
  ),
  photos(
    'photo library',
    LucideIcons.images,
    'Allow photo access',
    'GarageRunner uses your photos to add profile, vehicle and job '
        'images. You only need to allow this once.',
  ),
  location(
    'location',
    LucideIcons.mapPin,
    'Allow location access',
    'GarageRunner records where you check in and check out for '
        'attendance, only at that moment. You only need to allow this once.',
  );

  const DeviceAccess(this.noun, this.icon, this.title, this.message);
  final String noun;
  final IconData icon;
  final String title;
  final String message;

  Permission get permission => switch (this) {
    camera => Permission.camera,
    photos => Permission.photos,
    location => Permission.locationWhenInUse,
  };
}

/// Camera, photo and location permission for the whole app, asked once.
///
/// The first time any screen needs one of them, an in-app sheet
/// explains why, then the system prompt follows. Once granted (full or
/// limited) every later open goes straight through with no prompt. If the
/// user has blocked it, the sheet offers Open Settings instead.
class DevicePermission {
  DevicePermission._();

  static Future<bool> ensure(BuildContext context, DeviceAccess access) async {
    var status = await _status(access);
    if (_ok(status)) return true;
    if (!context.mounted) return false;

    if (status.isPermanentlyDenied || status.isRestricted) {
      final open = await _sheet(context, access, blocked: true);
      if (open) await openAppSettings();
      return false;
    }

    final allow = await _sheet(context, access, blocked: false);
    if (!allow) return false;
    status = await access.permission.request();
    // Older Android has no photos permission; storage covers the library.
    if (access == DeviceAccess.photos && status.isDenied) {
      final storage = await Permission.storage.request();
      if (_ok(storage)) return true;
    }
    return _ok(status);
  }

  /// Already allowed, so using it won't ask. False when it can't be told
  /// (no plugin, as in tests).
  static Future<bool> isAllowed(DeviceAccess access) async {
    try {
      return _ok(await _status(access));
    } catch (_) {
      return false;
    }
  }

  static Future<PermissionStatus> _status(DeviceAccess access) async {
    final s = await access.permission.status;
    if (access == DeviceAccess.photos && !_ok(s)) {
      final storage = await Permission.storage.status;
      if (_ok(storage)) return storage;
    }
    return s;
  }

  static bool _ok(PermissionStatus s) => s.isGranted || s.isLimited;

  /// Explains the ask (or, when blocked, points to Settings).
  static Future<bool> _sheet(
    BuildContext context,
    DeviceAccess access, {
    required bool blocked,
  }) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.white,
      barrierColor: Tone.navy.withValues(alpha: 0.45),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheet) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          16 + MediaQuery.paddingOf(sheet).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Tone.hairline,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 22),
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Tone.wash,
                border: Border.all(color: Tone.hairline),
              ),
              child: Icon(access.icon, size: 24, color: Tone.navy),
            ),
            const SizedBox(height: 16),
            Text(
              blocked ? '${_cap(access.noun)} access is off' : access.title,
              textAlign: TextAlign.center,
              style: AppText.lg.copyWith(
                fontWeight: FontWeight.w700,
                color: Tone.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              blocked
                  ? 'Turn on ${access.noun} access for GarageRunner in '
                        'Settings to continue.'
                  : access.message,
              textAlign: TextAlign.center,
              style: AppText.sm.copyWith(color: Tone.muted, height: 1.45),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Not Now',
                    expand: true,
                    onPressed: () => Navigator.of(sheet).pop(false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton.positive(
                    label: blocked ? 'Open Settings' : 'Allow',
                    expand: true,
                    onPressed: () => Navigator.of(sheet).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return ok ?? false;
  }

  static String _cap(String s) => s[0].toUpperCase() + s.substring(1);
}
