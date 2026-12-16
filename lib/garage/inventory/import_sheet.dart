import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/documents/pdf_store.dart';
import 'csv_export.dart';
import 'inventory_data.dart';
import 'procurement_data.dart' show gstRatesProvider;
import 'product_import.dart';

/// Import on Master Inventory, as the web's: download the template, choose
/// a CSV, review what each row will do, then import.
Future<void> showImportSheet(BuildContext context) {
  final plan = ValueNotifier<_Plan>(const _Plan());
  return showFormSheet(
    context,
    title: 'Import Products',
    subtitle: 'Add new products or update existing ones from a CSV file',
    icon: LucideIcons.upload,
    canvas: true,
    footer: (sheet) => Consumer(
      builder: (_, ref, _) => ValueListenableBuilder(
        valueListenable: plan,
        builder: (_, p, _) {
          final ok = p.rows.where((r) => r.action != ImportAction.error);
          final n = ok.length;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Cancel',
                    expand: true,
                    onPressed: () => Navigator.of(sheet).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton.positive(
                    label: n == 0
                        ? 'Import'
                        : 'Import $n Product${n == 1 ? '' : 's'}',
                    icon: LucideIcons.check,
                    expand: true,
                    onPressed: n == 0
                        ? null
                        : () {
                            final r = applyImport(
                              ref.read(inventoryStore.notifier),
                              p.rows,
                            );
                            final total = r.added + r.updated;
                            toast(
                              sheet,
                              'Imported $total product${total == 1 ? '' : 's'}'
                              ' · ${[if (r.added > 0) '${r.added} added', if (r.updated > 0) '${r.updated} updated'].join(' · ')}',
                            );
                            Navigator.of(sheet).pop();
                          },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
    body: (sheet) => _ImportBody(plan),
  ).whenComplete(plan.dispose);
}

class _Plan {
  const _Plan({this.file = '', this.rows = const [], this.error});
  final String file;
  final List<ImportRow> rows;
  final String? error;
}

class _ImportBody extends ConsumerWidget {
  const _ImportBody(this.plan);
  final ValueNotifier<_Plan> plan;

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    try {
      final f = await ref.read(pdfToolsProvider).openText();
      if (f == null) return;
      if (!f.name.toLowerCase().endsWith('.csv')) {
        plan.value = _Plan(
          file: f.name,
          error: 'Choose a .csv file (Excel: File → Save As → CSV).',
        );
        return;
      }
      final r = planImport(
        f.text,
        ref.read(inventoryStore),
        ref.read(gstRatesProvider),
      );
      plan.value = _Plan(
        file: f.name,
        rows: r.rows,
        error:
            r.error ??
            (r.rows.isEmpty ? 'No product rows found under the header.' : null),
      );
    } on PlatformException catch (e) {
      if (context.mounted) {
        toast(context, e.message ?? 'Could not read the file');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ValueListenableBuilder(
    valueListenable: plan,
    builder: (_, p, _) {
      int count(ImportAction a) => p.rows.where((r) => r.action == a).length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFDBEAFE)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('How it works', style: AppText.cellStrong),
                const SizedBox(height: 6),
                for (final t in const [
                  "Products are matched by Code. A code already on file "
                      "updates that product's details and prices.",
                  'A new code adds a product, with its Stock as opening '
                      'stock at the purchase price.',
                  "Stock of existing products isn't changed here: it moves "
                      'through GRNs, bills and returns.',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('•  ', style: AppText.cellCaption),
                        Expanded(
                          child: Text(
                            t,
                            style: AppText.cellCaption.copyWith(
                              color: AppColors.gray700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                AppButton.negative(
                  label: 'Download Template',
                  icon: LucideIcons.download,
                  onPressed: () => exportCsv(
                    context,
                    ref,
                    filename: 'product-import-template.csv',
                    rows: importTemplate,
                    count: 1,
                    what: 'template',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _choose(context, ref),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.gray300, width: 1.5),
              ),
              child: Column(
                children: [
                  Icon(
                    p.file.isEmpty
                        ? LucideIcons.upload
                        : LucideIcons.fileSpreadsheet,
                    size: 30,
                    color: p.file.isEmpty
                        ? AppColors.gray400
                        : const Color(0xFF059669),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p.file.isEmpty ? 'Choose a CSV file' : p.file,
                    textAlign: TextAlign.center,
                    style: AppText.cellStrong,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    p.file.isEmpty
                        ? 'From Files, Drive or Downloads'
                        : 'Tap to choose another',
                    style: AppText.cellCaption,
                  ),
                ],
              ),
            ),
          ),
          if (p.error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                p.error!,
                style: AppText.cellCaption.copyWith(
                  color: const Color(0xFFB91C1C),
                ),
              ),
            ),
          ],
          if (p.rows.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.gray200),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: AppColors.gray50,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        _Count('${p.rows.length} rows', AppColors.gray600),
                        _Count(
                          '${count(ImportAction.add)} new',
                          const Color(0xFF047857),
                        ),
                        _Count(
                          '${count(ImportAction.update)} updates',
                          const Color(0xFF1D4ED8),
                        ),
                        if (count(ImportAction.error) > 0)
                          _Count(
                            '${count(ImportAction.error)} with errors',
                            const Color(0xFFB91C1C),
                          ),
                      ],
                    ),
                  ),
                  for (final r in p.rows) ...[
                    const Divider(height: 1, color: AppColors.gray100),
                    _RowTile(r),
                  ],
                ],
              ),
            ),
            if (count(ImportAction.error) > 0) ...[
              const SizedBox(height: 8),
              Text(
                '${count(ImportAction.error)} row'
                '${count(ImportAction.error) == 1 ? '' : 's'} with errors '
                'will be skipped',
                style: AppText.cellCaption,
              ),
            ],
          ],
        ],
      );
    },
  );
}

class _Count extends StatelessWidget {
  const _Count(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppText.cellCaption.copyWith(
      color: color,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _RowTile extends StatelessWidget {
  const _RowTile(this.r);
  final ImportRow r;

  @override
  Widget build(BuildContext context) {
    final (fg, bg, border) = switch (r.action) {
      ImportAction.add => (
        const Color(0xFF047857),
        const Color(0xFFECFDF5),
        const Color(0xFFA7F3D0),
      ),
      ImportAction.update => (
        const Color(0xFF1D4ED8),
        const Color(0xFFEFF6FF),
        const Color(0xFFBFDBFE),
      ),
      ImportAction.error => (
        const Color(0xFFB91C1C),
        const Color(0xFFFEF2F2),
        const Color(0xFFFECACA),
      ),
    };
    String fmt(double g) => g == g.roundToDouble() ? '${g.round()}' : '$g';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 34,
            child: Text('#${r.line}', style: AppText.cellCaption),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.name.isEmpty ? '—' : r.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.cellStrong,
                ),
                Text(
                  r.code.isEmpty ? 'No code' : r.code,
                  style: AppText.cellCaption.copyWith(fontFamily: 'monospace'),
                ),
                for (final e in r.errors)
                  Text(
                    e,
                    style: AppText.cellCaption.copyWith(
                      color: AppColors.red600,
                    ),
                  ),
                if (r.action == ImportAction.add && r.stock > 0)
                  Text(
                    'Opening stock ${fmt(r.stock)}',
                    style: AppText.cellCaption,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: border),
            ),
            child: Text(
              r.action.label,
              style: AppText.cellCaption.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
