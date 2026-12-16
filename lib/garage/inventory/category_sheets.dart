import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../features/clients/clients_widgets.dart';
import 'inventory_data.dart';
import 'procurement_data.dart' show gstRatesProvider;

String _title(String s) => s
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAllMapped(RegExp(r'\b\w'), (m) => m[0]!.toUpperCase());

/// New Category, or Edit Category with [editing] (from Manage Categories),
/// as the web's category drawer: name, parent, default GST and HSN. Saves
/// it and returns the name.
Future<String?> showCategoryForm(
  BuildContext context,
  WidgetRef ref, {
  String? editing,
}) {
  final inv = ref.read(inventoryStore);
  final rates = ref.read(gstRatesProvider);
  final info = editing == null ? null : inv.categoryInfo[editing];
  var name = editing ?? '';
  String? parent = info?.parent;
  double? gst = info?.gst;
  var hsn = info?.hsn ?? '';
  // Only top-level categories can be parents; one with sub-categories stays top-level.
  final parents = [
    for (final c in inv.categories)
      if (inv.categoryInfo[c]?.parent == null && c != editing) c,
  ];
  final hasChildren =
      editing != null && inv.childCategories(editing).isNotEmpty;
  String fmt(double g) => g == g.roundToDouble() ? '${g.round()}' : '$g';

  return showFormSheet<String>(
    context,
    title: editing == null ? 'New Category' : 'Edit Category',
    subtitle: editing == null
        ? 'Create a new product category'
        : 'Changes apply to every product in $editing',
    icon: editing == null ? LucideIcons.plus : LucideIcons.pencil,
    tall: false,
    footer: (sheet) => Padding(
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
              label: editing == null ? 'Add Category' : 'Save',
              icon: LucideIcons.check,
              expand: true,
              onPressed: () {
                final c = _title(name);
                if (c.isEmpty) {
                  toast(sheet, 'Category name is required');
                  return;
                }
                if (inv.categories.any(
                  (x) => x != editing && x.toLowerCase() == c.toLowerCase(),
                )) {
                  toast(sheet, 'This category already exists');
                  return;
                }
                ref
                    .read(inventoryStore.notifier)
                    .saveCategory(
                      c,
                      CategoryInfo(
                        parent: parent,
                        gst: gst,
                        hsn: hsn.trim().isEmpty ? null : hsn.trim(),
                      ),
                      from: editing,
                    );
                toast(
                  sheet,
                  editing == null
                      ? 'Category added successfully'
                      : 'Category updated successfully',
                );
                Navigator.of(sheet).pop(c);
              },
            ),
          ),
        ],
      ),
    ),
    body: (sheet) => StatefulBuilder(
      builder: (_, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppInput(
            label: 'Category Name',
            required: true,
            hint: 'e.g. Body Parts',
            initialValue: name,
            onChanged: (v) => name = v,
          ),
          const SizedBox(height: 14),
          AppDropdown<String>(
            label: 'Parent Category (Optional)',
            icon: LucideIcons.folderTree,
            hint: 'None (top-level)',
            enabled: !hasChildren,
            value: parent ?? '',
            options: [
              const DropOption('', 'None (top-level)'),
              for (final c in parents) DropOption(c, c),
            ],
            onChanged: (v) => set(() => parent = v.isEmpty ? null : v),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppDropdown<double>(
                  label: 'GST Rate / Tax',
                  icon: LucideIcons.percent,
                  hint: 'Select Tax',
                  value: gst,
                  options: [
                    for (final g in rates)
                      DropOption(
                        g,
                        g == 0 ? 'GST Exempt (0%)' : 'GST ${fmt(g)}%',
                      ),
                  ],
                  onChanged: (v) => set(() => gst = v),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppInput(
                  label: 'HSN Code',
                  hint: 'e.g. 8708',
                  keyboardType: TextInputType.number,
                  initialValue: hsn,
                  onChanged: (v) => hsn = v,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Manage Categories on Master Inventory: each category with its
/// sub-categories and how many products use it; add, edit, and delete one
/// nothing uses.
Future<void> showManageCategories(BuildContext context) => showFormSheet(
  context,
  title: 'Manage Categories',
  icon: LucideIcons.layoutGrid,
  footer: (sheet) => Consumer(
    builder: (_, ref, _) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: AppButton.positive(
        label: 'Add Category',
        icon: LucideIcons.plus,
        expand: true,
        onPressed: () => showCategoryForm(sheet, ref),
      ),
    ),
  ),
  body: (sheet) => const _CategoryList(),
);

class _CategoryList extends ConsumerWidget {
  const _CategoryList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inv = ref.watch(inventoryStore);
    final rows = inv.orderedCategories;
    String fmt(double g) => g == g.roundToDouble() ? '${g.round()}' : '$g';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${rows.length} categories · used to group products and fill GST '
          'and HSN on new ones',
          style: AppText.cellCaption,
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.gray200),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (i, r) in rows.indexed) ...[
                if (i > 0) const Divider(height: 1, color: AppColors.gray200),
                Builder(
                  builder: (_) {
                    final n = inv.categoryCount(r.name);
                    final kids = inv.childCategories(r.name).length;
                    final info = inv.categoryInfo[r.name];
                    final blocked = n > 0
                        ? '$n product${n == 1 ? '' : 's'} use it'
                        : kids > 0
                        ? 'It has $kids sub-categor${kids == 1 ? 'y' : 'ies'}'
                        : null;
                    return Container(
                      color: r.child ? AppColors.gray50 : null,
                      padding: EdgeInsets.fromLTRB(r.child ? 30 : 14, 8, 4, 8),
                      child: Row(
                        children: [
                          if (r.child)
                            const Padding(
                              padding: EdgeInsets.only(right: 6),
                              child: Icon(
                                LucideIcons.cornerDownRight,
                                size: 14,
                                color: AppColors.gray500,
                              ),
                            ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.name,
                                  style: AppText.cellStrong.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.gray900,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    '$n product${n == 1 ? '' : 's'}',
                                    if (info?.gst != null)
                                      'GST ${fmt(info!.gst!)}%',
                                    if (info?.hsn != null) 'HSN ${info!.hsn}',
                                  ].join(' · '),
                                  style: AppText.cellCaption.copyWith(
                                    color: AppColors.gray500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edit ${r.name}',
                            icon: const Icon(LucideIcons.pencil, size: 18),
                            color: AppColors.gray500,
                            onPressed: () =>
                                showCategoryForm(context, ref, editing: r.name),
                          ),
                          IconButton(
                            tooltip: 'Delete ${r.name}',
                            icon: const Icon(LucideIcons.trash2, size: 18),
                            color: AppColors.red600,
                            onPressed: () async {
                              if (blocked != null) {
                                toast(context, "Can't delete: $blocked");
                                return;
                              }
                              final ok = await showConfirmSheet(
                                context,
                                title: 'Delete category?',
                                message:
                                    '${r.name} will be removed from the '
                                    'category list. No products use it.',
                                icon: LucideIcons.trash2,
                                yes: 'Delete',
                              );
                              if (!ok) return;
                              ref
                                  .read(inventoryStore.notifier)
                                  .deleteCategory(r.name);
                              if (context.mounted) {
                                toast(context, 'Category deleted');
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'A category can be deleted once no product or sub-category uses it.',
          style: AppText.cellCaption,
        ),
      ],
    );
  }
}
