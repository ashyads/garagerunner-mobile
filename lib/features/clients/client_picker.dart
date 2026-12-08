import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common.dart';
import '../appointments/new_appointment_store.dart' show clientSearchStore;

/// What the client picker returns: a client, or "New Client" (no id).
typedef ClientPick = ({int? id, String name});

/// The web's `ClientPicker` as a sheet: search the clinic's clients by
/// name or phone. With [allowCreate], a New Client row leads the list and
/// picking it returns a pick without an id.
Future<ClientPick?> pickClient(
  BuildContext context, {
  String title = 'Select Client',
  String? subtitle,
  bool allowCreate = false,
}) => showModalBottomSheet<ClientPick>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.white,
  barrierColor: Tone.navy.withValues(alpha: 0.45),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) =>
      _ClientPicker(title: title, subtitle: subtitle, allowCreate: allowCreate),
);

class _ClientPicker extends ConsumerWidget {
  const _ClientPicker({
    required this.title,
    required this.subtitle,
    required this.allowCreate,
  });

  final String title;
  final String? subtitle;
  final bool allowCreate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(clientSearchStore);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.gray300,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppText.lg.copyWith(
                            fontWeight: FontWeight.w700,
                            color: Tone.ink,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 20),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppSearchField(
                hint: 'Search by name or phone',
                onChanged: ref.read(clientSearchStore.notifier).setQuery,
              ),
            ),
            if (allowCreate)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: _NewClientRow(
                  onTap: () => Navigator.of(context).pop((id: null, name: '')),
                ),
              ),
            const SizedBox(height: 8),
            if (s.loading)
              const LinearProgressIndicator(
                minHeight: 2,
                color: AppColors.action,
                backgroundColor: AppColors.gray100,
              ),
            Expanded(
              child: s.error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          s.error!,
                          textAlign: TextAlign.center,
                          style: AppText.sm.copyWith(color: Tone.negative),
                        ),
                      ),
                    )
                  : s.results.isEmpty && !s.loading
                  ? Center(
                      child: Text(
                        'No clients found',
                        style: AppText.sm.copyWith(color: AppColors.gray500),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        4,
                        12,
                        20 + MediaQuery.paddingOf(context).bottom,
                      ),
                      itemCount: s.results.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: AppColors.gray100),
                      itemBuilder: (_, i) {
                        final c = s.results[i];
                        final pets = [
                          for (final p in c.pets)
                            if (!p.deceased) p.name,
                        ];
                        return ListTile(
                          onTap: () => Navigator.of(
                            context,
                          ).pop((id: c.id, name: c.name)),
                          leading: InitialsAvatar(
                            name: c.name,
                            size: 36,
                            fontSize: 13,
                          ),
                          title: Text(
                            c.name,
                            style: AppText.sm.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Tone.ink,
                            ),
                          ),
                          subtitle: Text(
                            [
                              c.phoneDisplay.trim(),
                              pets.isEmpty ? 'No Pet' : pets.join(', '),
                            ].where((v) => v.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "New Client": add the pet parent first.
class _NewClientRow extends StatelessWidget {
  const _NewClientRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Tone.selectedWash,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Tone.accent,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.plus,
                size: 18,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'New Client',
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                    ),
                  ),
                  Text(
                    'Not on the list? Add the pet parent first',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                ],
              ),
            ),
            const Icon(LucideIcons.chevronRight, size: 18, color: Tone.muted),
          ],
        ),
      ),
    ),
  );
}
