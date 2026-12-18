import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

/// The garage's logo: a data URL from the server (a real session) or a
/// file on the phone (a sample session); null when there is none.
Widget? logoImage(String logo, {required double size}) {
  if (logo.startsWith('data:image/')) {
    try {
      return Image.memory(
        base64Decode(logo.substring(logo.indexOf(',') + 1)),
        width: size,
        height: size,
        fit: BoxFit.cover,
      );
    } on FormatException {
      return null;
    }
  }
  final file = File(logo);
  if (logo.isEmpty || !file.existsSync()) return null;
  return Image.file(file, width: size, height: size, fit: BoxFit.cover);
}

/// A picked image as a data URL the server accepts (40 KB at most); null
/// when it is still too big.
Future<String?> logoDataUrl(String path) async {
  final bytes = await File(path).readAsBytes();
  if (bytes.length > 40 * 1024) return null;
  final png = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
  return 'data:image/${png ? 'png' : 'jpeg'};base64,${base64Encode(bytes)}';
}
