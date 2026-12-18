import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../widgets/action_menu.dart';
import '../permissions/device_permission.dart';

/// Photos from the camera or photo library, sized for upload.
///
/// Asks for camera / photo access once (see [DevicePermission]); after
/// that it opens straight away. Returns local file paths; empty when the
/// user backs out or access isn't given.
class ImagePick {
  ImagePick._();

  static final _picker = ImagePicker();
  static const _maxSide = 1600.0;
  static const _quality = 85;

  static Future<String?> one(
    BuildContext context,
    ImageSource source, {
    double? maxSide,
    int? quality,
  }) async {
    final access = source == ImageSource.camera
        ? DeviceAccess.camera
        : DeviceAccess.photos;
    if (!await DevicePermission.ensure(context, access)) return null;
    if (!context.mounted) return null;
    try {
      final f = await _picker.pickImage(
        source: source,
        maxWidth: maxSide ?? _maxSide,
        maxHeight: maxSide ?? _maxSide,
        imageQuality: quality ?? _quality,
        preferredCameraDevice: CameraDevice.front,
      );
      return f?.path;
    } on PlatformException catch (e) {
      if (context.mounted) _fail(context, source, e);
      return null;
    }
  }

  static Future<List<String>> many(BuildContext context) async {
    if (!await DevicePermission.ensure(context, DeviceAccess.photos)) {
      return const [];
    }
    if (!context.mounted) return const [];
    try {
      final files = await _picker.pickMultiImage(
        maxWidth: _maxSide,
        maxHeight: _maxSide,
        imageQuality: _quality,
      );
      return [for (final f in files) f.path];
    } on PlatformException catch (e) {
      if (context.mounted) _fail(context, ImageSource.gallery, e);
      return const [];
    }
  }

  /// Camera / library choice sheet, then the picker.
  static Future<void> choose(
    BuildContext context, {
    required String title,
    required ValueChanged<String> onPicked,
    List<MenuAction> extra = const [],
    double? maxSide,
    int? quality,
  }) => showActionMenu(
    context,
    title: title,
    actions: [
      MenuAction('Take Photo', LucideIcons.camera, () async {
        final p = await one(
          context,
          ImageSource.camera,
          maxSide: maxSide,
          quality: quality,
        );
        if (p != null) onPicked(p);
      }),
      MenuAction('Choose from Library', LucideIcons.image, () async {
        final p = await one(
          context,
          ImageSource.gallery,
          maxSide: maxSide,
          quality: quality,
        );
        if (p != null) onPicked(p);
      }),
      ...extra,
    ],
  );

  static void _fail(BuildContext context, ImageSource s, PlatformException e) {
    final denied = e.code.contains('access_denied');
    final what = s == ImageSource.camera ? 'camera' : 'photo library';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          denied
              ? 'Allow $what access in Settings to add photos'
              : "Couldn't open the $what",
        ),
      ),
    );
  }
}
