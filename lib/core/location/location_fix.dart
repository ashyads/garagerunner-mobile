import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../permissions/device_permission.dart';
import '../theme/app_tone.dart';
import '../theme/app_typography.dart';
import '../widgets/app_button.dart';

/// A position at one moment (e.g. where someone checked in).
class GeoFix {
  const GeoFix(this.lat, this.lng, this.accuracy);

  final double lat;
  final double lng;

  /// Metres.
  final double accuracy;

  /// "12.97160, 77.59460".
  String get coords => '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';

  /// "±12 m".
  String get precision => '±${accuracy.round()} m';
}

/// How screens get a fix; tests override it with a fixed position.
final locationFixProvider = Provider<Future<GeoFix?> Function(BuildContext)>(
  (_) => LocationFix.current,
);

/// One-off location for check-in / check-out.
///
/// Asks for location permission once (see [DevicePermission]); afterwards
/// it goes straight to the fix. Returns null when access isn't given,
/// location is switched off, or no fix arrives, after telling the user why.
class LocationFix {
  LocationFix._();

  static const _timeout = Duration(seconds: 15);

  static Future<GeoFix?> current(BuildContext context) async {
    if (!await DevicePermission.ensure(context, DeviceAccess.location)) {
      return null;
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (!context.mounted) return null;
      final open = await _servicesOffSheet(context);
      if (open) await Geolocator.openLocationSettings();
      return null;
    }
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: _timeout,
        ),
      );
      return GeoFix(p.latitude, p.longitude, p.accuracy);
    } on TimeoutException {
      // Indoors a fresh GPS fix can take a while; a recent one will do.
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        return GeoFix(last.latitude, last.longitude, last.accuracy);
      }
    } catch (_) {
      // Fall through to the message below.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Couldn't get your location. Try again near a window."),
        ),
      );
    }
    return null;
  }

  static Future<bool> _servicesOffSheet(BuildContext context) async {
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
              child: const Icon(
                LucideIcons.mapPinOff,
                size: 24,
                color: Tone.navy,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Location is turned off',
              textAlign: TextAlign.center,
              style: AppText.lg.copyWith(
                fontWeight: FontWeight.w700,
                color: Tone.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "Turn on your phone's location to check in or check out.",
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
                    label: 'Turn On',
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
}
