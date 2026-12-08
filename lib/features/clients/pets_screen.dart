import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../session/session_store.dart';
import 'client_picker.dart';
import 'client_sheets.dart' show openClientForm, openImportSheet, openPetForm;
import 'clients_store.dart' show clientsStore;
import 'clients_api.dart';
import 'clients_screen.dart';
import 'clients_widgets.dart';
import 'pet_detail_screen.dart';
import 'pets_store.dart';

/// All Pets (`app/pr/customers/pets/page.tsx`, mobile view): search,
/// Import, Create Client, the four stat tiles and one card per pet with
/// everything the web's table row shows. A pet opens its profile.
class PetsScreen extends ConsumerWidget {
  const PetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(petsStore);
    final store = ref.read(petsStore.notifier);
    final canCreate = ref.watch(
      sessionStore.select((x) => x.can('clients.create')),
    );
    final firstLoad = s.loading && s.pets.isEmpty;

    return Scaffold(
      backgroundColor: Tone.canvas,
      appBar: PageHeader(
        title: 'All Pets',
        showBack: true,
        actions: [
          if (canCreate)
            HeaderIconButton(
              icon: LucideIcons.userPlus,
              tooltip: 'Create Client',
              onTap: () => createClient(context, ref),
            ),
          AppButton.positive(
            label: 'Create Pet',
            icon: LucideIcons.plus,
            size: AppButtonSize.small,
            onPressed: () => createPet(context, ref),
          ),
        ],
      ),
      body: AppRefresh(
        onRefresh: store.refresh,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            const SliverToBoxAdapter(child: _SearchRow()),
            const SliverToBoxAdapter(child: _StatsStrip()),
            if (s.error != null)
              SliverToBoxAdapter(
                child: ListLoadError(message: s.error!, onRetry: store.reload),
              ),
            if (firstLoad)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ),
                ),
              )
            else if (s.pets.isEmpty && s.error == null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: SectionCard(
                    child: EmptyNote(
                      icon: LucideIcons.pawPrint,
                      text: s.query.trim().isEmpty
                          ? 'No pets yet'
                          : 'No pets match your search',
                    ),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              sliver: SliverList.separated(
                itemCount: s.pets.length,
                separatorBuilder: (_, _) => const SizedBox(height: 16),
                itemBuilder: (_, i) => PetCard(pet: s.pets[i]),
              ),
            ),
            SliverToBoxAdapter(
              child: ListPager(
                shown: s.pets.length,
                total: s.total,
                perPage: s.perPage,
                loading: s.loading && s.pets.isNotEmpty,
                onLoadMore: store.loadMore,
                onPerPage: store.setPerPage,
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
            ),
          ],
        ),
      ),
    );
  }
}

/// Create Pet: one sheet at a time, each closing before the next opens.
/// Pick the pet parent (or New Client, whose form leads back here once
/// saved; cancelling it returns to the list), then Add New Pet for them.
Future<void> createPet(BuildContext context, WidgetRef ref) async {
  // Let a closing sheet slide away before the next one rises.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 260));
  while (true) {
    if (!context.mounted) return;
    final pick = await pickClient(
      context,
      title: 'Add New Pet',
      subtitle: 'Who is the pet parent?',
      allowCreate: true,
    );
    if (pick == null || !context.mounted) return;
    var clientId = pick.id;
    var name = pick.name;
    if (clientId == null) {
      await settle();
      if (!context.mounted) return;
      clientId = await openClientForm(context, ref);
      if (!context.mounted) return;
      if (clientId == null) {
        await settle();
        continue;
      }
      name = ref.read(clientsStore).byId(clientId)?.name ?? '';
    }
    await settle();
    if (!context.mounted) return;
    await openPetForm(context, ref, clientId, ownerName: name);
    if (context.mounted) ref.read(petsStore.notifier).refresh();
    return;
  }
}

/// Search, and the ⋮ menu with Import (the web's mobile header row).
class _SearchRow extends ConsumerWidget {
  const _SearchRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canImport = ref.watch(
      sessionStore.select((x) => x.can('clients.import')),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: AppSearchField(
              hint: 'Search pet, breed, client...',
              onChanged: ref.read(petsStore.notifier).setQuery,
            ),
          ),
          if (canImport) ...[
            const SizedBox(width: 8),
            SquareIconButton(
              icon: LucideIcons.ellipsisVertical,
              onTap: () => showActionMenu(
                context,
                actions: [
                  MenuAction(
                    'Import',
                    LucideIcons.fileDown,
                    () => openImportSheet(
                      context,
                      'Import Pets',
                      'Upload a CSV or Excel sheet of pets.',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Total Pets, Top Species, Follow Ups Scheduled, New FurrCrew Clients.
class _StatsStrip extends ConsumerWidget {
  const _StatsStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(petsStore.select((s) => s.stats));
    final tiles = [
      ('Total Pets', LucideIcons.pawPrint, '${st.totalPets}', null),
      (
        'Top Species',
        LucideIcons.trophy,
        st.topSpecies.isEmpty ? '-' : st.topSpecies,
        'This month',
      ),
      (
        'Follow Ups Scheduled',
        LucideIcons.calendarClock,
        '${st.followUps}',
        'This month',
      ),
      (
        'New FurrCrew Clients',
        LucideIcons.userPlus,
        '${st.newClients}',
        'This month',
      ),
    ];
    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
        itemCount: tiles.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final (title, icon, value, note) = tiles[i];
          return StatTile(
            title: title,
            icon: icon,
            value: value,
            growth: null,
            hero: i == 0,
            note: note,
          );
        },
      ),
    );
  }
}

/// One pet: who it is, whose it is, how to reach them and its visits.
class PetCard extends StatelessWidget {
  const PetCard({super.key, required this.pet});

  final PetRow pet;

  @override
  Widget build(BuildContext context) {
    final p = pet;
    final meta = AppText.xs.copyWith(color: Tone.muted);
    final last = p.lastVisit?.toLocal();
    return Container(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  PetDetailScreen(clientId: p.clientId, petId: p.id),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── The pet ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 0),
                child: Row(
                  children: [
                    PetAvatar.of(
                      species: p.species,
                      deceased: p.deceased,
                      size: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.base.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: Tone.ink,
                                  ),
                                ),
                              ),
                              if (p.deceased) ...[
                                const SizedBox(width: 8),
                                deceasedPill,
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (p.species.isNotEmpty) p.species,
                              p.breed.isEmpty ? '-' : p.breed,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: meta,
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      LucideIcons.chevronRight,
                      size: 18,
                      color: Tone.faint,
                    ),
                  ],
                ),
              ),

              // ── The client and how to reach them ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Part of the card: a tap anywhere opens the pet.
                    SizedBox(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            const Icon(
                              LucideIcons.user,
                              size: 14,
                              color: Tone.muted,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                p.clientName.isEmpty ? '-' : p.clientName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.sm.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: Tone.ink,
                                ),
                              ),
                            ),
                            if (p.linked) ...[
                              const SizedBox(width: 6),
                              const AppUserBadge(),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _ContactLine(LucideIcons.mail, p.email),
                    const SizedBox(height: 4),
                    _ContactLine(LucideIcons.phone, p.phone),
                  ],
                ),
              ),

              // ── Visits ──
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FB),
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  children: [
                    CardStat(
                      label: 'Total Visits',
                      value:
                          '${p.totalVisits} '
                          '${p.totalVisits == 1 ? 'visit' : 'visits'}',
                    ),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Last Visit',
                      value: last == null
                          ? '-'
                          : DateFormat('dd MMM yyyy').format(last),
                    ),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Time',
                      value: last == null
                          ? '-'
                          : DateFormat('hh:mm a').format(last),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactLine extends StatelessWidget {
  const _ContactLine(this.icon, this.value);

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 13, color: Tone.faint),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          value.isEmpty ? '-' : value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.xs.copyWith(color: Tone.body),
        ),
      ),
    ],
  );
}
