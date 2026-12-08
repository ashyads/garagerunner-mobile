import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';

/// Mobile page header (`fixed top-0 h-14 bg-white border-b border-gray-200`).
///
/// [leading] replaces the title area when given (the Home header shows the
/// workspace there). When [showBack] is true a back arrow is shown, styled
/// like the web inventory sub-page back button.
class PageHeader extends StatelessWidget implements PreferredSizeWidget {
  const PageHeader({
    super.key,
    this.title,
    this.leading,
    this.actions = const [],
    this.showBack = false,
    this.subtitle,
  });

  final String? title;
  final Widget? leading;
  final List<Widget> actions;
  final bool showBack;

  /// One muted line under [title] (the web page's description).
  final String? subtitle;

  @override
  Size get preferredSize => const Size.fromHeight(AppSize.header);

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      height: AppSize.header + top,
      padding: EdgeInsets.only(top: top, left: 16, right: 16),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(
          bottom: BorderSide(color: AppColors.gray200, width: 0.8),
        ),
      ),
      child: Row(
        children: [
          if (showBack) ...[
            InkWell(
              onTap: () => Navigator.of(context).maybePop(),
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: const SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  LucideIcons.arrowLeft,
                  size: 20,
                  color: AppColors.gray700,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (title == null && leading == null)
            // No title (the page's tabs say where you are): the actions
            // fill the bar from the right and scroll sideways if a narrow
            // phone can't fit them all.
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < actions.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        actions[i],
                      ],
                    ],
                  ),
                ),
              ),
            )
          else ...[
            Expanded(
              child:
                  leading ??
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title ?? '',
                        style: AppText.headerTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle case final sub?)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xs.copyWith(color: AppColors.gray500),
                        ),
                    ],
                  ),
            ),
            for (var i = 0; i < actions.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              actions[i],
            ],
          ],
        ],
      ),
    );
  }
}
