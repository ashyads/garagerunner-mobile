import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../auth/auth_store.dart';
import '../auth/auth_user.dart';
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart' show toast;
import '../session/workspace_api.dart';

const _draftKey = 'workspace-switch';

/// The web's workspace popover as a sheet: every workspace the user is in,
/// the business profiles, and a tap to switch.
Future<void> openWorkspaceSwitcher(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      barrierColor: Tone.navy.withValues(alpha: 0.45),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _Switcher(),
    );

class _Switcher extends ConsumerWidget {
  const _Switcher();

  Future<void> _switch(BuildContext context, WidgetRef ref, Workspace w) async {
    final api = ref.read(workspaceApiProvider);
    final draft = ref.read(draftStore(_draftKey).notifier);
    if (api == null || ref.read(draftStore(_draftKey))['busy'] == w.id) return;
    draft.set('busy', w.id);
    try {
      await api.setPrimary(w.id);
      await ref.read(authStore.notifier).reloadUser();
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    } on ApiException catch (e) {
      if (context.mounted) toast(context, e.message);
    } finally {
      draft.set('busy', null);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStore.select((s) => s.user));
    final busy = ref.watch(draftStore(_draftKey).select((d) => d['busy']));
    final current = user?.workspace;
    final logo = ref.watch(workspaceLogoProvider).value;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Tone.hairline,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Workspaces',
            style: AppText.lg.copyWith(
              color: Tone.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final w in user?.workspaces ?? const <Workspace>[])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _WorkspaceTile(
                      workspace: w,
                      selected: w.id == current?.id,
                      busy: busy == w.id,
                      logo: w.id == current?.id ? logo : null,
                      onTap: w.id == current?.id || busy != null
                          ? null
                          : () => _switch(context, ref, w),
                    ),
                  ),
                if ((user?.profiles ?? const []).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Profiles',
                    style: AppText.sm.copyWith(
                      color: Tone.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final p in user!.profiles)
                    _ProfileRow(
                      name: p,
                      active:
                          p.toLowerCase() ==
                          (user.businessType ?? '').toLowerCase(),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceTile extends StatelessWidget {
  const _WorkspaceTile({
    required this.workspace,
    required this.selected,
    required this.busy,
    required this.logo,
    required this.onTap,
  });

  final Workspace workspace;
  final bool selected;
  final bool busy;
  final ImageProvider? logo;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final w = workspace;
    return Material(
      color: selected ? Tone.wash : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? AppColors.primary : Tone.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              WorkspaceBadge(name: w.name, logo: logo, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      w.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sm.copyWith(
                        color: Tone.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (w.roles.isNotEmpty) w.roles.join(', '),
                        if (w.pending) 'Verification pending',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.xs.copyWith(
                        color: w.pending ? AppColors.red600 : Tone.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (busy)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  selected ? LucideIcons.circleCheck : LucideIcons.circle,
                  size: 22,
                  color: selected ? AppColors.primary : Tone.faint,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.name, required this.active});

  final String name;
  final bool active;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        const Icon(LucideIcons.cornerDownRight, size: 18, color: Tone.faint),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            name,
            style: AppText.sm.copyWith(
              color: active ? Tone.ink : Tone.muted,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
        Icon(
          active ? LucideIcons.circleCheck : LucideIcons.circle,
          size: 20,
          color: active ? AppColors.primary : Tone.faint,
        ),
      ],
    ),
  );
}

/// Workspace logo, or its initials on the brand blue.
class WorkspaceBadge extends StatelessWidget {
  const WorkspaceBadge({
    super.key,
    required this.name,
    required this.logo,
    this.size = 44,
    this.onDark = false,
  });

  final String name;
  final ImageProvider? logo;
  final double size;

  /// On the navy menu: translucent white instead of brand blue.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.27);
    if (logo != null) {
      return ClipRRect(
        borderRadius: radius,
        child: Container(
          width: size,
          height: size,
          color: Colors.white,
          child: Image(
            image: logo!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _initials(radius),
          ),
        ),
      );
    }
    return _initials(radius);
  }

  Widget _initials(BorderRadius radius) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: onDark ? Colors.white.withValues(alpha: 0.15) : AppColors.primary,
      borderRadius: radius,
    ),
    child: Text(
      initialsOf(name),
      style: AppText.sm.copyWith(
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    ),
  );
}

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  return parts.take(2).map((p) => p[0].toUpperCase()).join();
}
