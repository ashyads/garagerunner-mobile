import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/page_header.dart';
import '../shell/nav_config.dart';

/// Stand-in for screens that are not built yet.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    required this.destination,
    this.pushed = false,
  });

  final AppDestination destination;
  final bool pushed;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        PageHeader(title: destination.title, showBack: pushed),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.layoutGrid,
                    size: 48,
                    color: AppColors.gray300,
                  ),
                  const SizedBox(height: 16),
                  Text(destination.title, style: AppText.emptyTitle),
                  const SizedBox(height: 8),
                  Text(
                    'This screen is being built for the app.\nIt works on the GarageRunner web dashboard.',
                    textAlign: TextAlign.center,
                    style: AppText.emptyBody,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    return pushed ? Scaffold(body: body) : body;
  }
}
