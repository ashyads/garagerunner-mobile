import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/media/image_pick.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import 'grn_form.dart';
import 'grn_detail_screen.dart' show openGrn;
import 'procurement_data.dart';

/// Scan GRN, as the dashboard's `GrnScanDialog`: choose every page of one
/// supplier invoice, we read it and open a GRN draft for review. There is
/// no invoice reader yet, so [extractInvoice] builds the draft from the
/// suppliers and products on the phone, as the web does; swap it for the
/// API call when the scanner service exists.

class ScannedLine {
  const ScannedLine({
    this.productId,
    required this.description,
    required this.paid,
    this.free = 0,
    required this.batchNo,
    this.mfg,
    this.expiry,
    required this.rate,
    required this.mrp,
    required this.gst,
    this.discPct,
  });

  /// Matched inventory product; null when the line couldn't be matched safely.
  final String? productId;

  /// The line as printed on the invoice.
  final String description;
  final double paid;
  final double free;
  final String batchNo;
  final String? mfg;
  final String? expiry;

  /// Per pack (the product's pack UoM), excl. GST.
  final double rate;

  /// Per pack.
  final double mrp;
  final double gst;
  final double? discPct;
}

class ScannedGrn {
  const ScannedGrn({
    required this.id,
    required this.images,
    this.creditsUsed = 1,
    this.supplierId,
    required this.invoiceNo,
    required this.invoiceDate,
    this.overallDiscount = 0,
    required this.lines,
    this.notes = const [],
  });

  final int id;
  final int images;
  final int creditsUsed;
  final int? supplierId;
  final String invoiceNo;
  final String invoiceDate;
  final double overallDiscount;
  final List<ScannedLine> lines;
  final List<String> notes;
}

/// Plan usage, kept in memory like the rest of the sample data.
class ScanUsage {
  const ScanUsage({this.limit = 25, this.used = 7, this.seq = 1});
  final int limit;
  final int used;

  /// The next scan's number.
  final int seq;
  int get remaining => (limit - used).clamp(0, limit);
}

class ScanUsageStore extends Notifier<ScanUsage> {
  @override
  ScanUsage build() => const ScanUsage();

  /// Counts a scan; its number.
  int take() {
    final s = state;
    state = ScanUsage(limit: s.limit, used: s.used + 1, seq: s.seq + 1);
    return s.seq;
  }
}

final scanUsageProvider = NotifierProvider<ScanUsageStore, ScanUsage>(
  ScanUsageStore.new,
);

double _r2(num x) => (x * 100).roundToDouble() / 100;

String _shift(String iso, int days) {
  final d = DateTime.parse(iso).add(Duration(days: days));
  return '${d.year}-${'${d.month}'.padLeft(2, '0')}-'
      '${'${d.day}'.padLeft(2, '0')}';
}

/// Stand-in for the invoice reader: picks a supplier and reads a few of its
/// lines from the phone's data, plus one line it can't match.
ScannedGrn extractInvoice(
  ProcurementState proc, {
  required int id,
  required int images,
  String? preferProductId,
}) {
  final suppliers = proc.suppliers;
  final supplier = suppliers.isEmpty
      ? null
      : suppliers[(id - 1) % suppliers.length];
  final word = (supplier?.name ?? '')
      .split(RegExp(r'[\s,]+'))
      .first
      .toLowerCase();
  final all = proc.purchasableProducts;
  final preferred = preferProductId == null
      ? null
      : proc.inv.product(preferProductId);
  final branded = [
    for (final p in all)
      if (p.brand.toLowerCase() == word && p.id != preferred?.id) p,
  ];
  final picks = [
    ?preferred,
    ...branded,
    for (final p in all)
      if (p != preferred && !branded.contains(p)) p,
  ].take(3).toList();
  final today = proc.inv.today;
  final yymm = '${today.substring(2, 4)}${today.substring(5, 7)}';
  final lines = <ScannedLine>[
    for (final (i, p) in picks.indexed)
      () {
        final letters = p.code.replaceAll(RegExp('[^A-Za-z]'), '');
        final prefix = letters.isEmpty
            ? 'BT'
            : letters.substring(0, letters.length.clamp(0, 3)).toUpperCase();
        var batchNo = '$prefix-$yymm-${String.fromCharCode(65 + i)}$id';
        while (proc.inv.batches.any(
          (b) => b.productId == p.id && b.batchNo == batchNo,
        )) {
          batchNo += 'X';
        }
        return ScannedLine(
          productId: p.id,
          description: '${p.brand} ${p.name}'.toUpperCase(),
          paid: const [10.0, 6.0, 4.0].elementAtOrNull(i) ?? 2,
          free: i == 0 ? 1 : 0,
          batchNo: batchNo,
          mfg: _shift(today, -60 - i * 15),
          expiry: p.unitsPerPack > 1 || i == 1 ? _shift(today, 720) : null,
          rate: p.purchase,
          mrp: _r2(p.mrp * p.unitsPerPack),
          gst: p.gst,
          discPct: i == 1 ? 5 : null,
        );
      }(),
    // One line the reader couldn't match, as real invoices usually have.
    ScannedLine(
      description: 'WIPER BLADE 22IN AEROTWIN',
      paid: 2,
      batchNo: 'WB-$yymm-$id',
      rate: 410,
      mrp: 650,
      gst: 18,
    ),
  ];
  final yy = int.parse(today.substring(2, 4));
  final name = supplier?.name ?? 'INV';
  return ScannedGrn(
    id: id,
    images: images,
    supplierId: supplier?.id,
    invoiceNo:
        '${name.substring(0, name.length.clamp(0, 3)).toUpperCase()}/'
        '$yy-${yy + 1}/${'${1040 + id * 7}'.padLeft(5, '0')}',
    invoiceDate: _shift(today, -1),
    lines: lines,
    notes: const [
      '1 invoice line could not be matched to an inventory product.',
    ],
  );
}

/// Scan GRN from the GRN list or an item (matched first): the scan sheet,
/// then the GRN form with the draft to review; opens the GRN once created.
Future<void> scanGrn(BuildContext context, {String? productId}) async {
  final scanned = await showModalBottomSheet<ScannedGrn>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    isDismissible: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _ScanSheet(productId: productId),
  );
  if (scanned == null || !context.mounted) return;
  final g = await openGrnForm(context, scanned: scanned);
  if (g != null && !g.draft && context.mounted) openGrn(context, g.id);
}

class _ScanSheet extends ConsumerStatefulWidget {
  const _ScanSheet({this.productId});
  final String? productId;

  @override
  ConsumerState<_ScanSheet> createState() => _ScanSheetState();
}

class _ScanSheetState extends ConsumerState<_ScanSheet> {
  final _files = <String>[];
  String _error = '';
  bool _busy = false;

  Future<void> _choose() async {
    final picked = await ImagePick.many(context);
    if (!mounted || picked.isEmpty) return;
    final images = picked
        .where(
          (p) => RegExp(r'\.(jpe?g|png)$', caseSensitive: false).hasMatch(p),
        )
        .toList();
    setState(() {
      _error = images.length < picked.length
          ? 'Only JPG or PNG images can be scanned.'
          : '';
      for (final p in images) {
        if (!_files.contains(p)) _files.add(p);
      }
    });
  }

  Future<void> _extract() async {
    if (_files.isEmpty) {
      setState(() => _error = 'Choose at least one invoice image.');
      return;
    }
    setState(() {
      _error = '';
      _busy = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 1800));
    if (!mounted) return;
    final id = ref.read(scanUsageProvider.notifier).take();
    final result = extractInvoice(
      ref.read(procurementProvider),
      id: id,
      images: _files.length,
      preferProductId: widget.productId,
    );
    Navigator.of(context).pop(result);
  }

  String _size(String path) {
    final n = File(path).lengthSync();
    return n < 1024 * 1024
        ? '${(n / (1024 * 1024)).toStringAsFixed(2)} MB'
        : '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final usage = ref.watch(scanUsageProvider);
    final left = usage.remaining;
    return PopScope(
      canPop: !_busy,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      LucideIcons.scanLine,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Scan GRN Invoice', style: AppText.headerTitle),
                        const SizedBox(height: 2),
                        Text(
                          'Upload one complete supplier invoice. We identify '
                          'the page sequence automatically.',
                          style: AppText.cellCaption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.gray100),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      border: Border.all(color: const Color(0xFFDBEAFE)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Before you scan',
                          style: AppText.cellStrong.copyWith(
                            color: const Color(0xFF1E3A8A),
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final t in const [
                          'Select all images for one invoice in a single '
                              'upload.',
                          "The order you select them in doesn't matter.",
                          'Include every line-item page and the final totals '
                              'page.',
                          "Don't mix invoices or include duplicate photos.",
                        ])
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              '•  $t',
                              style: AppText.cellCaption.copyWith(
                                color: const Color(0xFF1E40AF),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: _busy ? null : _choose,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 22),
                      decoration: BoxDecoration(
                        color: AppColors.gray50,
                        border: Border.all(
                          color: AppColors.gray200,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            LucideIcons.imagePlus,
                            size: 24,
                            color: AppColors.primary,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Choose Invoice Images',
                            style: AppText.cellStrong,
                          ),
                          Text(
                            'JPG or PNG · one or multiple images',
                            style: AppText.cellCaption,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_files.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Selected images (${_files.length})',
                            style: AppText.cellCaption.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.gray700,
                            ),
                          ),
                        ),
                        Text(
                          'Order is detected automatically',
                          style: AppText.cellCaption,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.gray200),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          for (final (i, f) in _files.indexed) ...[
                            if (i > 0)
                              const Divider(
                                height: 1,
                                color: AppColors.gray100,
                              ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: Image.file(
                                      File(f),
                                      width: 40,
                                      height: 40,
                                      fit: BoxFit.cover,
                                      cacheWidth: 120,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          f.split(RegExp(r'[\\/]')).last,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppText.cellBody,
                                        ),
                                        Text(
                                          _size(f),
                                          style: AppText.cellCaption,
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove image',
                                    onPressed: _busy
                                        ? null
                                        : () =>
                                              setState(() => _files.remove(f)),
                                    icon: const Icon(
                                      LucideIcons.trash2,
                                      size: 18,
                                      color: AppColors.gray400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (_busy) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        border: Border.all(color: const Color(0xFFE0E7FF)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Reading the complete invoice…',
                            style: AppText.cellStrong.copyWith(
                              color: const Color(0xFF312E81),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_error.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          LucideIcons.triangleAlert,
                          size: 14,
                          color: AppColors.red500,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _error,
                            style: AppText.cellCaption.copyWith(
                              color: AppColors.red500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    left > 0
                        ? '$left of ${usage.limit} scans remaining this month'
                        : 'No scans left this month',
                    style: AppText.cellCaption.copyWith(
                      fontWeight: FontWeight.w500,
                      color: left > 0
                          ? const Color(0xFF059669)
                          : AppColors.red500,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.gray100),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: AppButton.negative(
                      label: 'Cancel',
                      expand: true,
                      onPressed: _busy ? null : () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: AppButton.positive(
                      label: _busy ? 'Scanning…' : 'Scan & Extract Draft',
                      icon: LucideIcons.scanLine,
                      expand: true,
                      onPressed: _busy || left == 0 ? null : _extract,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
