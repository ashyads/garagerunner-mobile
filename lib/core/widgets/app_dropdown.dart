import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';
import 'app_input.dart';
import '../theme/app_tone.dart';

/// One choice in an [AppDropdown] or [showAppPicker].
class DropOption<T> {
  const DropOption(this.value, this.label, {this.icon, this.subtitle});

  final T value;
  final String label;
  final IconData? icon;
  final String? subtitle;
}

/// Server-searched options for [showAppPicker] (the web's `AppCombobox`
/// with `onSearchChange` / `onLoadMore`).
class PickerFeed<T> {
  const PickerFeed({
    this.options = const [],
    this.loading = false,
    this.error,
    this.hasMore = false,
    this.loadingMore = false,
  });

  final List<DropOption<T>> options;
  final bool loading;
  final String? error;
  final bool hasMore;
  final bool loadingMore;
}

/// Select field (the web's `AppSelect`): label above, a 46px field on the
/// form fill with a leading icon, the chosen value and a chevron well. Tap
/// opens [showAppPicker], a searchable bottom-sheet list.
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.hint = 'Select',
    this.icon,
    this.required = false,
    this.hideLabel = false,
    this.enabled = true,
    this.sheetTitle,
    this.searchable,
    this.emptyText = 'No options',
    this.picker,
  });

  final String label;
  final List<DropOption<T>> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final String hint;

  /// Leading icon when nothing is chosen, or the option has no icon.
  final IconData? icon;
  final bool required;
  final bool hideLabel;
  final bool enabled;
  final String? sheetTitle;

  /// Show a search box; defaults to on for more than 7 options.
  final bool? searchable;
  final String emptyText;

  /// Opens a custom picker instead of the [options] list (e.g. a
  /// server-searched [showAppPicker] feed); [options] then only needs the
  /// chosen value, to show its label.
  final Future<T?> Function(BuildContext context)? picker;

  @override
  Widget build(BuildContext context) {
    final picked = options.where((o) => o.value == value).firstOrNull;
    final active = enabled && (options.isNotEmpty || picker != null);
    final lead = picked?.icon ?? icon;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!hideLabel) AppFieldLabel(label, required: required),
        Opacity(
          opacity: active ? 1 : 0.55,
          child: Material(
            color: AppColors.bgLight,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              side: const BorderSide(color: AppColors.gray300),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: active
                  ? () async {
                      if (picker case final open?) {
                        final v = await open(context);
                        if (v != null) onChanged(v);
                        return;
                      }
                      final v = await showAppPicker<T>(
                        context,
                        title: sheetTitle ?? label,
                        options: options,
                        selected: value,
                        searchable: searchable,
                      );
                      if (v != null) onChanged(v.value);
                    }
                  : null,
              child: SizedBox(
                height: 46,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 6),
                  child: Row(
                    children: [
                      if (lead != null) ...[
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: picked != null ? AppColors.white : Tone.wash,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Tone.hairline),
                          ),
                          child: Icon(
                            lead,
                            size: 14,
                            color: picked != null ? Tone.navy : Tone.muted,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Text(
                          picked?.label ??
                              (options.isEmpty && picker == null
                                  ? emptyText
                                  : hint),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.sm.copyWith(
                            color: picked != null
                                ? Tone.ink
                                : AppColors.gray500,
                            fontWeight: picked != null
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Tone.hairline),
                        ),
                        child: const Icon(
                          LucideIcons.chevronsUpDown,
                          size: 14,
                          color: Tone.body,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Bottom-sheet option list: drag handle, title with count, optional
/// search, rows with icon wells and a navy check on the chosen one.
/// Resolves to the tapped option, or null when dismissed.
Future<DropOption<T>?> showAppPicker<T>(
  BuildContext context, {
  required String title,
  required List<DropOption<T>> options,
  T? selected,
  bool? searchable,
  ValueListenable<PickerFeed<T>>? feed,
  ValueChanged<String>? onQuery,
  VoidCallback? onLoadMore,
  VoidCallback? onRetry,
  String? searchHint,
  String emptyText = 'No matches',
}) {
  final search = feed != null || (searchable ?? options.length > 7);
  final query = ValueNotifier('');
  return showModalBottomSheet<DropOption<T>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.white,
    barrierColor: Tone.navy.withValues(alpha: 0.45),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheet) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Tone.hairline,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.lg.copyWith(
                            fontWeight: FontWeight.w700,
                            color: Tone.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        if (feed == null)
                          Text(
                            '${options.length} OPTIONS',
                            style: AppText.xs.copyWith(
                              color: Tone.muted,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.8,
                            ),
                          ),
                      ],
                    ),
                  ),
                  _RoundClose(onTap: () => Navigator.of(sheet).pop()),
                ],
              ),
            ),
            if (search)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: TextField(
                  onChanged: (v) {
                    query.value = v.trim().toLowerCase();
                    onQuery?.call(v);
                  },
                  style: AppText.sm.copyWith(color: Tone.ink),
                  decoration: InputDecoration(
                    hintText: searchHint ?? 'Search ${title.toLowerCase()}',
                    hintStyle: AppText.sm.copyWith(color: Tone.faint),
                    prefixIcon: const Icon(
                      LucideIcons.search,
                      size: 16,
                      color: Tone.muted,
                    ),
                    fillColor: Tone.wash,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Tone.hairline),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Tone.navy),
                    ),
                  ),
                ),
              ),
            const Divider(height: 1, color: Tone.hairline),
            Flexible(
              child: feed != null
                  ? ValueListenableBuilder(
                      valueListenable: feed,
                      builder: (_, f, _) => _FeedList<T>(
                        feed: f,
                        selected: selected,
                        emptyText: emptyText,
                        onLoadMore: onLoadMore,
                        onRetry: onRetry,
                        onPick: (o) => Navigator.of(sheet).pop(o),
                      ),
                    )
                  : ValueListenableBuilder(
                      valueListenable: query,
                      builder: (_, q, _) {
                        final list = [
                          for (final o in options)
                            if (q.isEmpty ||
                                o.label.toLowerCase().contains(q) ||
                                (o.subtitle?.toLowerCase().contains(q) ??
                                    false))
                              o,
                        ];
                        if (list.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                              emptyText,
                              textAlign: TextAlign.center,
                              style: AppText.sm.copyWith(color: Tone.muted),
                            ),
                          );
                        }
                        return ListView.separated(
                          shrinkWrap: true,
                          padding: EdgeInsets.fromLTRB(
                            12,
                            8,
                            12,
                            12 + MediaQuery.paddingOf(sheet).bottom,
                          ),
                          itemCount: list.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 4),
                          itemBuilder: (_, i) => _PickerRow(
                            option: list[i],
                            selected: list[i].value == selected,
                            onTap: () => Navigator.of(sheet).pop(list[i]),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    ),
  ).whenComplete(query.dispose);
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final DropOption<Object?> option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Tone.selectedWash : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              if (option.icon != null) ...[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: selected ? Tone.navy : Tone.wash,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    option.icon,
                    size: 16,
                    color: selected ? AppColors.white : Tone.body,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sm.copyWith(
                        color: Tone.ink,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    if (option.subtitle case final sub?)
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? Tone.navy : AppColors.white,
                  border: Border.all(
                    color: selected ? Tone.navy : Tone.hairline,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? const Icon(
                        LucideIcons.check,
                        size: 13,
                        color: AppColors.white,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundClose extends StatelessWidget {
  const _RoundClose({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Tone.wash,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const SizedBox(
          width: 34,
          height: 34,
          child: Icon(LucideIcons.x, size: 16, color: Tone.body),
        ),
      ),
    );
  }
}

/// The rows of a server-searched picker, with loading, error and
/// "Load More".
class _FeedList<T> extends StatelessWidget {
  const _FeedList({
    required this.feed,
    required this.selected,
    required this.emptyText,
    required this.onPick,
    this.onLoadMore,
    this.onRetry,
  });

  final PickerFeed<T> feed;
  final T? selected;
  final String emptyText;
  final ValueChanged<DropOption<T>> onPick;
  final VoidCallback? onLoadMore;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    Widget spinner() => const Padding(
      padding: EdgeInsets.all(24),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
    final f = feed;
    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        12,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (f.error case final e?)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Text(
                  e,
                  textAlign: TextAlign.center,
                  style: AppText.sm.copyWith(color: Tone.negative),
                ),
                if (onRetry != null)
                  TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          )
        else if (f.loading)
          spinner()
        else if (f.options.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              emptyText,
              textAlign: TextAlign.center,
              style: AppText.sm.copyWith(color: Tone.muted),
            ),
          )
        else ...[
          for (final o in f.options) ...[
            _PickerRow(
              option: o,
              selected: o.value == selected,
              onTap: () => onPick(o),
            ),
            const SizedBox(height: 4),
          ],
          if (f.loadingMore)
            spinner()
          else if (f.hasMore && onLoadMore != null)
            Center(
              child: TextButton(
                onPressed: onLoadMore,
                child: const Text('Load More'),
              ),
            ),
        ],
      ],
    );
  }
}
