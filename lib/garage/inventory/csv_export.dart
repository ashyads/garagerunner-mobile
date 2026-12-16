import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/action_menu.dart';
import '../../features/clients/clients_widgets.dart' show toast;
import '../../features/documents/pdf_store.dart';

/// A list as CSV, quoted as the dashboard's `downloadCsv` does.
String csvOf(List<List<Object?>> rows) {
  String esc(Object? v) {
    final s = '${v ?? ''}';
    return RegExp(r'[",\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  return rows.map((r) => r.map(esc).join(',')).join('\n');
}

/// Export on a list: writes [rows] to [filename] and offers to save it on
/// the phone or share it. "Exported 12 items", as on the web.
Future<void> exportCsv(
  BuildContext context,
  WidgetRef ref, {
  required String filename,
  required List<List<Object?>> rows,
  required int count,
  required String what,
}) async {
  if (count == 0) {
    toast(context, 'Nothing to export');
    return;
  }
  final dir = await ref.read(pdfFolderProvider);
  final file = File('${dir.path}/$filename');
  // A BOM so Excel reads ₹ and other non-ASCII text right.
  await file.writeAsString('﻿${csvOf(rows)}');
  if (!context.mounted) return;
  final tools = ref.read(pdfToolsProvider);
  Future<void> run(Future<bool> Function() action) async {
    try {
      if (await action() && context.mounted) {
        toast(context, 'Exported $count $what');
      }
    } on PlatformException catch (e) {
      if (context.mounted) toast(context, e.message ?? 'Could not export');
    }
  }

  await showActionMenu(
    context,
    title: 'Export',
    subtitle: '$filename · $count $what',
    actions: [
      MenuAction(
        'Save to Phone',
        LucideIcons.download,
        () => run(() => tools.save(file.path, filename)),
      ),
      MenuAction(
        'Share',
        LucideIcons.share2,
        () => run(() async {
          await tools.share(file.path, filename);
          return true;
        }),
      ),
    ],
  );
}

/// 18 for 18.0, 2.5 stays: numbers as the web writes them.
String csvNum(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
