import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import 'client_detail_screen.dart';
import 'pet_detail_screen.dart' show PetDetailScreen;
import 'client_sheets.dart';
import 'clients_store.dart';
import 'clients_widgets.dart';
import '../../core/widgets/status_bar.dart';
import '../../core/widgets/app_refresh.dart';

/// Clients list (`app/pr/customers/page.tsx`, mobile and desktop
/// features): search, filters, imports, stat tiles, group tabs, cards
/// with per-client actions, multi-select and paging.
class ClientsScreen extends ConsumerWidget {
  const ClientsScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(clientsStore);
    final visible = s.visible;
    final count = s.resultCount;
    final firstLoad = s.loading && visible.isEmpty;

    return ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          s.selecting
              ? StatusBarStyle(
                  light: true,
                  child: _SelectionHeader(count: s.selected.length),
                )
              : PageHeader(
                  showBack: pushed,
                  actions: [
                    // Same pair as Invoices: outlined Import, solid create.
                    AppButton.negative(
                      label: 'Import',
                      icon: LucideIcons.fileInput,
                      size: AppButtonSize.small,
                      onPressed: () => openImportSheet(
                        context,
                        'Import Documents',
                        'Upload a ZIP of pet records. Files are matched to '
                            'pets by the names in the sheet inside.',
                      ),
                    ),
                    AppButton.positive(
                      label: 'Create Client',
                      icon: LucideIcons.plus,
                      size: AppButtonSize.small,
                      onPressed: () => createClient(context, ref),
                    ),
                  ],
                ),
          Expanded(
            child: AppRefresh(
              onRefresh: s.remote
                  ? ref.read(clientsStore.notifier).refresh
                  : mockRefresh,
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  const SliverToBoxAdapter(child: _SearchRow()),
                  const SliverToBoxAdapter(child: _StatsStrip()),
                  const SliverToBoxAdapter(child: _Tabs()),
                  SliverToBoxAdapter(child: _ResultBar(count: count)),
                  if (s.error != null)
                    SliverToBoxAdapter(
                      child: ListLoadError(
                        message: s.error!,
                        onRetry: ref.read(clientsStore.notifier).reload,
                      ),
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
                  else if (visible.isEmpty && s.error == null)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: SectionCard(
                          child: EmptyNote(
                            icon: LucideIcons.userSearch,
                            text: 'No customers found',
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    sliver: SliverList.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (_, i) => ClientCard(client: visible[i]),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: ListPager(
                      shown: visible.length,
                      total: count,
                      perPage: s.perPage,
                      loading: s.loading && visible.isNotEmpty,
                      onLoadMore: ref.read(clientsStore.notifier).loadMore,
                      onPerPage: ref.read(clientsStore.notifier).setPerPage,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Add Client" from anywhere (clients list, home, menu, Create New):
/// opens the New Client form, then the new client's profile.
Future<void> createClient(BuildContext context, WidgetRef ref) async {
  final id = await openClientForm(context, ref);
  if (id != null && context.mounted) openClient(context, id);
}

void openClient(BuildContext context, int id) {
  if (_links(context) case final links?) return links.client(context, id);
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ClientDetailScreen(clientId: id)),
  );
}

/// Opens pet [petId] of client [clientId].
void openPetProfile(BuildContext context, int clientId, int petId) {
  if (_links(context) case final links?) {
    return links.pet(context, clientId, petId);
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PetDetailScreen(clientId: clientId, petId: petId),
    ),
  );
}

/// Where client and pet links go when the app keeps its own (GarageRunner:
/// its customers and vehicles).
typedef ProfileLinks = ({
  void Function(BuildContext context, int id) client,
  void Function(BuildContext context, int clientId, int petId) pet,
});

final profileLinksProvider = Provider<ProfileLinks?>((_) => null);

ProfileLinks? _links(BuildContext context) => ProviderScope.containerOf(
  context,
  listen: false,
).read(profileLinksProvider);

/// Replaces the header while clients are selected (the web's bulk
/// "Add to a group" / "Delete Clients" bar).
class _SelectionHeader extends ConsumerWidget {
  const _SelectionHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(clientsStore.notifier);
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      height: 56 + top,
      padding: EdgeInsets.only(top: top, left: 4, right: 8),
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Tone.navySoft, Tone.navy]),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: store.clearSelection,
            icon: const Icon(LucideIcons.x, color: Colors.white),
          ),
          Expanded(
            child: Text(
              '$count selected',
              style: AppText.base.copyWith(
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Select all',
            onPressed: store.selectAllVisible,
            icon: const Icon(LucideIcons.listChecks, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Add to a group',
            onPressed: () => openAddToGroupSheet(
              context,
              ref,
              ref.read(clientsStore).selected,
            ),
            icon: const Icon(LucideIcons.folderPlus, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Delete Clients',
            onPressed: () async {
              final ids = ref.read(clientsStore).selected;
              final ok = await confirmAction(
                context,
                title: 'Delete Clients',
                message:
                    'Are you sure you want to delete ${ids.length} client(s)?',
              );
              if (!ok) return;
              final err = await store.deleteClients(ids);
              if (context.mounted) showFailure(context, err);
            },
            icon: const Icon(LucideIcons.trash2, color: Color(0xFFFDA4AF)),
          ),
        ],
      ),
    );
  }
}

class _SearchRow extends ConsumerWidget {
  const _SearchRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filterCount = ref.watch(clientsStore.select((s) => s.filters.count));
    return Container(
      color: Colors.transparent,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: AppSearchField(
              hint: 'Search name, phone, pet...',
              onChanged: ref.read(clientsStore.notifier).setQuery,
            ),
          ),
          const SizedBox(width: 10),
          Stack(
            clipBehavior: Clip.none,
            children: [
              SquareIconButton(
                icon: LucideIcons.slidersHorizontal,
                active: filterCount > 0,
                onTap: () => openFiltersSheet(context, ref),
              ),
              if (filterCount > 0)
                Positioned(
                  right: -5,
                  top: -5,
                  child: Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$filterCount',
                      style: AppText.xs.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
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
                    'Import Clients',
                    'Upload a CSV or Excel sheet of clients and their pets.',
                  ),
                ),
                MenuAction(
                  'Import Treatments',
                  LucideIcons.fileArchive,
                  () => openImportSheet(
                    context,
                    'Import Treatments',
                    'Upload past vaccinations, deworming and visits to '
                        'attach to existing pets.',
                  ),
                ),
                MenuAction(
                  'Import Documents',
                  LucideIcons.files,
                  () => openImportSheet(
                    context,
                    'Import Documents',
                    'Upload a ZIP of pet records.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SquareIconButton extends StatelessWidget {
  const SquareIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? Tone.wash : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: active ? Tone.navy : Tone.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 18, color: active ? Tone.navy : Tone.body),
        ),
      ),
    );
  }
}

/// The four stat tiles, swipeable. Total sits on the brand navy (as Home's
/// hero); the rest are quiet white surfaces.
class _StatsStrip extends ConsumerWidget {
  const _StatsStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(clientsStore);
    const tiles = [
      (ClientStat.total, 'Total clients', LucideIcons.users),
      (ClientStat.newClients, 'New clients', LucideIcons.userPlus),
      (ClientStat.active, 'Active clients', LucideIcons.activity),
      (
        ClientStat.avgAppointments,
        'Avg. appointments / client',
        LucideIcons.calendarCheck,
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
          final (stat, title, icon) = tiles[i];
          final v = s.stat(stat);
          return StatTile(
            title: title,
            icon: icon,
            value: v.value,
            growth: v.growth,
            hero: i == 0,
            period: stat == ClientStat.total ? null : s.periods[stat],
            onPeriod: () => showActionMenu(
              context,
              title: title,
              actions: [
                for (final p in StatPeriod.values)
                  MenuAction(
                    p.label,
                    s.periods[stat] == p
                        ? LucideIcons.circleCheck
                        : LucideIcons.circle,
                    () => ref.read(clientsStore.notifier).setPeriod(stat, p),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.title,
    required this.icon,
    required this.value,
    required this.growth,
    required this.hero,
    this.period,
    this.onPeriod,
    this.note,
  });

  final String title;
  final IconData icon;
  final String value;
  final double? growth;
  final bool hero;
  final StatPeriod? period;
  final VoidCallback? onPeriod;

  /// A fixed caption at the top right ("This month") when there's no
  /// period to pick.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final fg = hero ? Colors.white : Tone.ink;
    final sub = hero ? Colors.white.withValues(alpha: 0.6) : Tone.muted;
    final up = (growth ?? 0) >= 0;
    final trend = hero
        ? Colors.white.withValues(alpha: 0.8)
        : (up ? Tone.positive : Tone.negative);
    return Container(
      width: 172,
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      decoration: hero
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Tone.navySoft, Tone.navy, Tone.navyDeep],
              ),
              border: Border.all(color: const Color(0xFF1E2A66)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x330A1238),
                  blurRadius: 24,
                  spreadRadius: -6,
                  offset: Offset(0, 12),
                ),
              ],
            )
          : surface(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: hero
                      ? Colors.white.withValues(alpha: 0.08)
                      : Tone.wash,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: hero
                        ? Colors.white.withValues(alpha: 0.1)
                        : Tone.hairline,
                  ),
                ),
                child: Icon(
                  icon,
                  size: 14,
                  color: hero
                      ? Colors.white.withValues(alpha: 0.85)
                      : Tone.body,
                ),
              ),
              const SizedBox(width: 6),
              if (period == null && note != null)
                Expanded(
                  child: Text(
                    note!,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(fontSize: 11, color: sub),
                  ),
                ),
              if (period != null)
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: onPeriod,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                period!.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.xs.copyWith(
                                  fontSize: 11,
                                  color: sub,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(LucideIcons.chevronDown, size: 12, color: sub),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              // Long values ("Maruti Suzuki") shrink to fit the tile.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: AppText.xxl.copyWith(
                      fontSize: 26,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: fg,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
              ),
              if (growth != null) ...[
                const SizedBox(width: 8),
                Icon(
                  up ? LucideIcons.trendingUp : LucideIcons.trendingDown,
                  size: 12,
                  color: trend,
                ),
                const SizedBox(width: 3),
                Text(
                  '${growth!.abs().toStringAsFixed(1)}%',
                  style: AppText.xs.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: trend,
                    fontFeatures: tabular,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.xs.copyWith(fontWeight: FontWeight.w500, color: sub),
          ),
        ],
      ),
    );
  }
}

/// All / High Paying / FurrCrew / Priority / client groups, + new group,
/// pencil to edit the open group.
class _Tabs extends ConsumerWidget {
  const _Tabs();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(clientsStore);
    final store = ref.read(clientsStore.notifier);
    Widget tab(
      String label,
      bool active,
      VoidCallback onTap, {
      IconData? icon,
    }) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: active ? Tone.navy : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(99),
          side: BorderSide(color: active ? Tone.navy : Tone.hairline),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 13,
                    color: active
                        ? Colors.white.withValues(alpha: 0.85)
                        : Tone.muted,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: AppText.sm.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: active ? Colors.white : Tone.body,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    bool on(ClientTab t) => s.groupId == null && s.tab == t;
    final group = s.groupId == null ? null : s.groupById(s.groupId!);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Row(
        children: [
          tab('All', on(ClientTab.all), () => store.setTab(ClientTab.all)),
          tab(
            'High Paying',
            on(ClientTab.highPaying),
            () => store.setTab(ClientTab.highPaying),
            icon: LucideIcons.star,
          ),
          tab(
            'FurrCrew',
            on(ClientTab.furrcrew),
            () => store.setTab(ClientTab.furrcrew),
            icon: LucideIcons.smartphone,
          ),
          tab(
            'Priority',
            on(ClientTab.priority),
            () => store.setTab(ClientTab.priority),
            icon: LucideIcons.flag,
          ),
          for (final g in s.groups)
            tab(
              g.name,
              s.groupId == g.id,
              () => store.setGroupTab(g.id),
              icon: LucideIcons.folder,
            ),
          _TabIcon(
            icon: LucideIcons.plus,
            tooltip: 'New Client Group',
            onTap: () => openGroupForm(context, ref),
          ),
          if (group != null) ...[
            const SizedBox(width: 8),
            _TabIcon(
              icon: LucideIcons.pencil,
              tooltip: 'Edit group',
              onTap: () => openGroupForm(context, ref, group: group),
            ),
          ],
        ],
      ),
    );
  }
}

class _TabIcon extends StatelessWidget {
  const _TabIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(side: BorderSide(color: Tone.hairline)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 15, color: Tone.body),
          ),
        ),
      ),
    );
  }
}

/// "24 clients" plus the applied filters with a clear link.
class _ResultBar extends ConsumerWidget {
  const _ResultBar({required this.count});

  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(clientsStore.select((s) => s.filters));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
      child: Row(
        children: [
          Flexible(
            child: Text(
              '$count client${count == 1 ? '' : 's'}'.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.xs.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
                color: Tone.muted,
              ),
            ),
          ),
          if (f.count > 0) ...[
            const SizedBox(width: 8),
            Text(
              '· ${f.count} filter${f.count == 1 ? '' : 's'}',
              style: AppText.xs.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Tone.accent,
              ),
            ),
            const Spacer(),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: ref.read(clientsStore.notifier).resetFilters,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  'Clear',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.body,
                  ),
                ),
              ),
            ),
          ] else ...[
            const Spacer(),
            Flexible(
              child: Text(
                'Hold to select',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.xs.copyWith(fontSize: 11, color: Tone.faint),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One client, in the invoice card's three bands: who (avatar, name,
/// markers, phone, actions), their pets as chips, and a tinted strip with
/// visits, last seen and money due or the next visit.
class ClientCard extends ConsumerWidget {
  const ClientCard({super.key, required this.client});

  final Client client;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = client;
    final s = ref.watch(clientsStore);
    final selected = s.selected.contains(c.id);
    final store = ref.read(clientsStore.notifier);
    final pets = c.sortedPets;
    const shown = 2;
    final meta = AppText.xs.copyWith(color: Tone.muted);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: raisedSurface(border: selected ? Tone.accent : null),
      child: Material(
        color: selected ? const Color(0xFFF7F8FE) : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: s.selecting
              ? () => store.toggleSelect(c.id)
              : () => openClient(context, c.id),
          onLongPress: () => store.toggleSelect(c.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Who ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 4, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    selected
                        ? Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Tone.navy,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              LucideIcons.check,
                              size: 20,
                              color: Colors.white,
                            ),
                          )
                        : ClientAvatar(name: c.name, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.base.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: Tone.ink,
                                    ),
                                  ),
                                ),
                                if (c.isPriority) ...[
                                  const SizedBox(width: 6),
                                  const Tooltip(
                                    message: 'Priority client',
                                    child: Icon(
                                      LucideIcons.flag,
                                      size: 13,
                                      color: Tone.negative,
                                    ),
                                  ),
                                ],
                                if (c.isHighPaying) ...[
                                  const SizedBox(width: 6),
                                  const Tooltip(
                                    message: 'High paying',
                                    child: Icon(
                                      Icons.star_rounded,
                                      size: 15,
                                      color: Tone.gold,
                                    ),
                                  ),
                                ],
                                if (c.isAppUser) ...[
                                  const SizedBox(width: 6),
                                  const AppUserBadge(),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  LucideIcons.phone,
                                  size: 12,
                                  color: Tone.faint,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    c.phoneDisplay,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: meta.copyWith(fontFeatures: tabular),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actions for ${c.name}',
                      onPressed: () => clientActions(context, ref, c),
                      icon: const Icon(
                        LucideIcons.ellipsisVertical,
                        size: 18,
                        color: Tone.body,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Pets ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: pets.isEmpty
                    ? Row(
                        children: [
                          const Icon(
                            LucideIcons.pawPrint,
                            size: 13,
                            color: Tone.faint,
                          ),
                          const SizedBox(width: 6),
                          Text('No pets yet', style: meta),
                        ],
                      )
                    // One line, always: chips shrink (names ellipsize)
                    // so "+N more" sits beside them and every card keeps
                    // the same height.
                    : Row(
                        children: [
                          for (final (i, p) in pets.take(shown).indexed) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Flexible(
                              child: PetChip(
                                name: p.name,
                                breed: p.breed,
                                species: p.species,
                                deceased: p.deceased,
                              ),
                            ),
                          ],
                          if (pets.length > shown) ...[
                            const SizedBox(width: 6),
                            Container(
                              height: 40,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Tone.wash,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '+${pets.length - shown} more',
                                style: AppText.xs.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: Tone.body,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),

              // ── Visits and money ──
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FB),
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  children: [
                    CardStat(label: 'Visits', value: '${c.totalVisits}'),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Last seen',
                      value: relativeDay(c.lastVisit),
                    ),
                    const CardStatDivider(),
                    c.due > 0
                        ? CardStat(
                            label: 'Due',
                            value: rupees(c.due),
                            color: Tone.negative,
                          )
                        : CardStat(
                            label: 'Next visit',
                            value: c.nextVisit == null
                                ? '—'
                                : relativeDay(c.nextVisit),
                            color: c.nextVisit == null ? null : Tone.accent,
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

/// Small "App" marker for FurrCrew app users.
class AppUserBadge extends StatelessWidget {
  const AppUserBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'FurrCrew app user',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFD5D9F5)),
        ),
        child: Text(
          'APP',
          style: AppText.xs.copyWith(
            fontSize: 9,
            height: 1.3,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: Tone.accent,
          ),
        ),
      ),
    );
  }
}

class CardStatDivider extends StatelessWidget {
  const CardStatDivider({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 24,
    margin: const EdgeInsets.symmetric(horizontal: 12),
    color: Tone.hairline,
  );
}

class CardStat extends StatelessWidget {
  const CardStat({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: AppText.xs.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: Tone.faint,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.sm.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color ?? Tone.ink,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// Per-client menu: Edit, Add to a Group, Add Advance, Delete.
void clientActions(BuildContext context, WidgetRef ref, Client c) {
  showActionMenu(
    context,
    title: c.name,
    actions: [
      MenuAction(
        'Edit Client',
        LucideIcons.pencil,
        () => openClientForm(context, ref, client: c),
      ),
      MenuAction(
        'Add to a Group',
        LucideIcons.folderPlus,
        () => openAddToGroupSheet(context, ref, {c.id}),
      ),
      MenuAction(
        'Add Advance Amount',
        LucideIcons.wallet,
        () => openAdvanceSheet(context, ref, c.id),
      ),
      MenuAction('Delete Client', LucideIcons.trash2, () async {
        final ok = await confirmAction(
          context,
          title: 'Delete Clients',
          message: 'Are you sure you want to delete 1 client(s)?',
        );
        if (!ok) return;
        final err = await ref.read(clientsStore.notifier).deleteClients({c.id});
        if (context.mounted) showFailure(context, err);
      }, danger: true),
    ],
  );
}

/// "Showing 20 of 24" with Load more and a page-size picker
/// (`AppPagination` on mobile).
/// "Load N more", "Showing x of y" and rows per page, under a paged list.
class ListPager extends StatelessWidget {
  const ListPager({
    super.key,
    required this.shown,
    required this.total,
    required this.perPage,
    required this.onLoadMore,
    required this.onPerPage,
    this.loading = false,
  });

  final int shown;
  final int total;
  final int perPage;
  final VoidCallback onLoadMore;
  final ValueChanged<int> onPerPage;

  /// The next page is on its way.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (total == 0) return const SizedBox(height: 24);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      child: Column(
        children: [
          if (shown < total)
            AppButton.negative(
              label: loading
                  ? 'Loading...'
                  : 'Load ${(total - shown).clamp(0, perPage)} More',
              icon: LucideIcons.chevronsDown,
              expand: true,
              onPressed: loading ? null : onLoadMore,
            ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Showing $shown of $total',
                style: AppText.xs.copyWith(color: AppColors.slate500),
              ),
              const SizedBox(width: 10),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => showActionMenu(
                  context,
                  title: 'Rows per Page',
                  actions: [
                    for (final n in [10, 20, 50, 100])
                      MenuAction(
                        '$n per Page',
                        n == perPage
                            ? LucideIcons.circleCheck
                            : LucideIcons.circle,
                        () => onPerPage(n),
                      ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(
                    '$perPage / page',
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A failed page load, with Retry.
class ListLoadError extends StatelessWidget {
  const ListLoadError({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Material(
        color: AppColors.red50,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onRetry,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.wifiOff,
                  size: 16,
                  color: AppColors.red600,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message,
                    style: AppText.sm.copyWith(color: AppColors.red600),
                  ),
                ),
                Text(
                  'Retry',
                  style: AppText.sm.copyWith(
                    color: AppColors.red600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
