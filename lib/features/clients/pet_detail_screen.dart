import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/page_header.dart';
import 'client_detail_screen.dart' show ActivityCard, ClientDetailScreen;
import 'client_sheets.dart';
import 'clients_store.dart';
import 'pet_actions.dart';
import 'clients_widgets.dart';
import '../../core/widgets/status_bar.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/names.dart';

/// A pet inside the client page (the web's expanded pet timeline):
/// Pet Profile, Appointment History, Medical Records, Documents, Receipts.
class PetDetailScreen extends ConsumerStatefulWidget {
  const PetDetailScreen({
    super.key,
    required this.clientId,
    required this.petId,
    this.fromClient = false,
  });

  final int clientId;
  final int petId;

  /// Opened from the client's own profile: the pet parent link goes back
  /// to it instead of opening the profile a second time.
  final bool fromClient;

  static const tabs = [
    'Pet Profile',
    'Appointment History',
    'Medical Records',
    'Documents',
    'Receipts',
  ];

  @override
  ConsumerState<PetDetailScreen> createState() => _PetDetailState();
}

class _PetDetailState extends ConsumerState<PetDetailScreen> {
  final _scroll = ScrollController();
  final _heroKey = GlobalKey();

  String get _view => 'pet-view-${widget.petId}';

  @override
  void initState() {
    super.initState();
    // Signed in: load the client (and so this pet) on every open, so the
    // page works from anywhere, not only from a client already loaded.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDetail());
  }

  Future<void> _loadDetail() async {
    if (!mounted || !ref.read(clientsStore).remote) return;
    final draft = ref.read(draftStore(_view).notifier);
    draft.setAll({'loading': true, 'error': null});
    final error = await ref
        .read(clientsStore.notifier)
        .loadDetail(widget.clientId);
    if (!mounted) return;
    draft.setAll({'loading': false, 'error': error});
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Same as the client profile: scrolled past the tabs, the new tab opens
  /// at its top with the tabs still stuck; a short tab eases the page down
  /// to its end instead of springing back.
  void _setTab(int i) {
    final hero = _heroKey.currentContext?.size?.height;
    if (_scroll.hasClients && hero != null && _scroll.offset > hero) {
      _scroll.jumpTo(hero);
    }
    ref.read(draftStore(_view).notifier).set('tab', i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      if (p.pixels > p.maxScrollExtent) {
        _scroll.animateTo(
          p.maxScrollExtent,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(clientsStore).byId(widget.clientId);
    final p = c?.pets.where((x) => x.id == widget.petId).firstOrNull;
    final view = ref.watch(draftStore(_view));
    if (c == null || p == null) {
      final loading =
          view['loading'] == true ||
          (view['loading'] == null && ref.watch(clientsStore).remote);
      final error = view['error'] as String?;
      return Scaffold(
        backgroundColor: const Color(0xFFF3F5FA),
        appBar: const PageHeader(title: 'Pet Profile', showBack: true),
        body: Center(
          child: loading
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        error ?? 'Pet not found',
                        textAlign: TextAlign.center,
                        style: AppText.sm.copyWith(color: Tone.muted),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 16),
                        AppButton.negative(
                          label: 'Try Again',
                          icon: LucideIcons.refreshCw,
                          onPressed: _loadDetail,
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      );
    }
    final tab = (view['tab'] as int?) ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F5FA),
      body: AppRefresh(
        onRefresh: ref.watch(clientsStore).remote ? _loadDetail : mockRefresh,
        topInset: MediaQuery.paddingOf(context).top,
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(
              child: StatusBarStyle(
                light: true,
                child: KeyedSubtree(
                  key: _heroKey,
                  child: _PetHero(
                    client: c,
                    pet: p,
                    fromClient: widget.fromClient,
                  ),
                ),
              ),
            ),
            // Sticky tabs that stop just below the status bar (see the
            // client profile for how the inset is worked out).
            SliverLayoutBuilder(
              builder: (context, sc) {
                final statusBar = MediaQuery.paddingOf(context).top;
                final y = sc.scrollOffset > 0
                    ? -sc.scrollOffset
                    : sc.viewportMainAxisExtent - sc.remainingPaintExtent;
                return SliverPersistentHeader(
                  pinned: true,
                  delegate: _PetTabsDelegate(
                    index: tab,
                    onTap: _setTab,
                    inset: (statusBar - y).clamp(0, statusBar).toDouble(),
                  ),
                );
              },
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
              sliver: SliverToBoxAdapter(
                child: switch (tab) {
                  0 => _Profile(pet: p),
                  1 => _History(client: c, pet: p),
                  2 => _Medical(pet: p),
                  3 => _Documents(pet: p),
                  _ => _Receipts(client: c, pet: p),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pinned row of tab chips on the page canvas.
class _PetTabsDelegate extends SliverPersistentHeaderDelegate {
  _PetTabsDelegate({required this.index, required this.onTap, this.inset = 0});

  final int index;
  final ValueChanged<int> onTap;

  /// Extra top space that keeps the chips clear of the status bar.
  final double inset;

  static const _height = 58.0;

  @override
  double get minExtent => _height + inset;
  @override
  double get maxExtent => _height + inset;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    const tabs = PetDetailScreen.tabs;
    return Container(
      padding: EdgeInsets.only(top: inset),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F5FA),
        // A hairline once content scrolls underneath.
        border: Border(
          bottom: BorderSide(
            color: shrink > 0 ? Tone.hairline : Colors.transparent,
          ),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        itemCount: tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => ChoiceChipX(
          label: tabs[i],
          selected: index == i,
          onTap: () => onTap(i),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_PetTabsDelegate old) =>
      old.index != index || old.inset != inset;
}

class _PetHero extends ConsumerWidget {
  const _PetHero({
    required this.client,
    required this.pet,
    required this.fromClient,
  });

  final Client client;
  final Pet pet;
  final bool fromClient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = pet;
    final top = MediaQuery.paddingOf(context).top;
    final base = p.deceased ? AppColors.textSecondary : p.avatar;
    final dark = Color.lerp(base, AppColors.sidebar, 0.55)!;

    return Container(
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, dark],
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Glass(
                icon: LucideIcons.arrowLeft,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const Spacer(),
              if (!p.deceased) ...[
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => notConnected(context, 'Walk-in recording'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(LucideIcons.footprints, size: 16, color: dark),
                          const SizedBox(width: 6),
                          Text(
                            'Record Walk-In',
                            style: AppText.xs.copyWith(
                              fontWeight: FontWeight.w700,
                              color: dark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              _Glass(
                icon: LucideIcons.ellipsisVertical,
                onTap: () => _petActions(context, ref, client, p),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.25),
                ),
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(speciesIcon(p.species), size: 36, color: base),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            p.name,
                            style: AppText.xxl.copyWith(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (p.deceased) ...[
                          const SizedBox(width: 8),
                          const Pill(
                            'Deceased',
                            fg: AppColors.textSecondary,
                            bg: Colors.white,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      '${titleName(p.species)} · ${titleName(p.breed)}',
                      style: AppText.sm.copyWith(color: Colors.white70),
                    ),
                    const SizedBox(height: 8),
                    _ParentLink(
                      name: client.name,
                      onTap: fromClient
                          ? () => Navigator.of(context).maybePop()
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ClientDetailScreen(clientId: client.id),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _HeroFact(label: 'Age', value: p.age),
              _HeroFact(label: 'Sex', value: p.sex),
              _HeroFact(
                label: 'Weight',
                value:
                    '${p.weightKg.toStringAsFixed(p.weightKg < 1 ? 2 : 1)} kg',
              ),
              _HeroFact(label: 'Neutered', value: p.neutered ? 'Yes' : 'No'),
            ],
          ),
          if (p.deceased) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Date of passing: ${dayLabel(p.deceasedOn)}'
                '${p.deceasedNotes.isEmpty ? '' : '\nNotes: ${p.deceasedNotes}'}',
                style: AppText.xs.copyWith(color: Colors.white),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The pet parent, on frosted glass: opens their profile (or, when the
/// pet was opened from it, goes back there).
class _ParentLink extends StatelessWidget {
  const _ParentLink({required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.16),
    shape: StadiumBorder(
      side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 5, 8, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.user, size: 13, color: Colors.white),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.xs.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              LucideIcons.chevronRight,
              size: 14,
              color: Colors.white70,
            ),
          ],
        ),
      ),
    ),
  );
}

/// Pet ⋮ menu: Edit Pet, Transfer Ownership, Merge Pet, Mark as Deceased / Living,
/// Delete Pet.
void _petActions(BuildContext context, WidgetRef ref, Client c, Pet p) {
  showActionMenu(
    context,
    title: p.name,
    actions: [
      MenuAction(
        'Edit Pet',
        LucideIcons.squarePen,
        () => openPetForm(context, ref, c.id, pet: p),
        hint: 'Name, breed, sex, birthday and more',
      ),
      MenuAction(
        'Transfer Ownership',
        LucideIcons.arrowRightLeft,
        () => openTransferSheet(context, ref, c.id, p),
      ),
      MenuAction(
        'Merge Pet',
        LucideIcons.merge,
        () => openMergeSheet(context, ref, c, p),
        enabled: !p.deceased,
        hint: p.deceased ? 'Deceased pets cannot be merged' : null,
      ),
      p.deceased
          ? MenuAction('Mark as Living', LucideIcons.heartPulse, () async {
              final ok = await confirmAction(
                context,
                title: 'Mark as Living',
                message: 'Restore ${p.name} as a living pet?',
                confirm: 'Confirm',
                danger: false,
              );
              if (!ok) return;
              final err = await setPetLifeStatus(
                ref,
                c.id,
                p.id,
                deceased: false,
              );
              if (err != null && context.mounted) toast(context, err);
            })
          : MenuAction(
              'Mark as Deceased',
              LucideIcons.heartCrack,
              () => openDeceasedSheet(context, ref, c.id, p),
            ),
      MenuAction('Delete Pet(${p.name})', LucideIcons.trash2, () async {
        final ok = await confirmAction(
          context,
          title: 'Delete Pet',
          message: '${p.name} and all their records will be removed.',
        );
        if (!ok || !context.mounted) return;
        final err = await deletePet(ref, c.id, p.id);
        if (!context.mounted) return;
        if (err != null) {
          toast(context, err);
          return;
        }
        Navigator.of(context).pop();
      }, danger: true),
    ],
  );
}

class _Glass extends StatelessWidget {
  const _Glass({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.18),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 19, color: Colors.white),
        ),
      ),
    );
  }
}

class _HeroFact extends StatelessWidget {
  const _HeroFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            Text(
              label,
              style: AppText.xs.copyWith(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Pet Profile ──────────────────────────────────────────────────────────

class _Profile extends StatelessWidget {
  const _Profile({required this.pet});

  final Pet pet;

  @override
  Widget build(BuildContext context) {
    final p = pet;
    String or(String v) => v.isEmpty ? '-' : v;
    String withUnit(num? v, String unit) => v == null ? '-' : '$v $unit';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _LastTile(
              title: 'Last Vaccination',
              icon: LucideIcons.syringe,
              color: const Color(0xFF059669),
              entry: p.vaccinations.firstOrNull,
            ),
            const SizedBox(width: 10),
            _LastTile(
              title: 'Last Deworming',
              icon: LucideIcons.pill,
              color: const Color(0xFFD97706),
              entry: p.dewormings.firstOrNull,
            ),
            const SizedBox(width: 10),
            _LastTile(
              title: 'Last Lab Test',
              icon: LucideIcons.flaskConical,
              color: const Color(0xFF7C3AED),
              entry: p.labTests.firstOrNull,
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Pet Details',
          icon: LucideIcons.pawPrint,
          child: InfoGrid(
            tiles: [
              InfoTile(label: 'Name', value: p.name),
              InfoTile(label: 'Species', value: titleName(p.species)),
              InfoTile(label: 'Breed', value: titleName(p.breed)),
              InfoTile(label: 'Sex', value: p.sex),
              InfoTile(
                label: 'Age/D.O.B',
                value: '${p.age} · ${dayLabel(p.dob)}',
              ),
              InfoTile(label: 'Color', value: or(p.color)),
              InfoTile(
                label: 'Neutered/Spayed',
                value: p.neutered ? 'Yes' : 'No',
              ),
              InfoTile(label: 'Microchip ID', value: or(p.microchip)),
              InfoTile(label: 'Blood Type', value: or(p.bloodType)),
              InfoTile(label: 'Activity Level', value: or(p.activityLevel)),
              InfoTile(label: 'Behaviour', value: or(p.behaviour)),
              InfoTile(label: 'Distinctive Marks', value: or(p.marks)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Vitals',
          icon: LucideIcons.heartPulse,
          child: InfoGrid(
            tiles: [
              InfoTile(
                label: 'Weight',
                value: '${p.weightKg.toStringAsFixed(1)} kg',
              ),
              InfoTile(label: 'Height', value: withUnit(p.heightCm, 'cm')),
              InfoTile(
                label: 'Temperature',
                value: withUnit(p.temperature, '°C'),
              ),
              InfoTile(
                label: 'Heart Rate',
                value: withUnit(p.heartRate, 'bpm'),
              ),
              InfoTile(
                label: 'Respiratory Rate',
                value: withUnit(p.respiratoryRate, '/min'),
              ),
              InfoTile(label: 'Mentation', value: or(p.mentation)),
              InfoTile(
                label: 'Mucous Membrane Color',
                value: or(p.mucousMembrane),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LastTile extends StatelessWidget {
  const _LastTile({
    required this.title,
    required this.icon,
    required this.color,
    required this.entry,
  });

  final String title;
  final IconData icon;
  final Color color;
  final MedicalEntry? entry;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        height: 132,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border(top: BorderSide(color: color, width: 3)),
          boxShadow: raisedShadows,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 2,
              style: AppText.xs.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const Spacer(),
            Text(
              entry?.title ?? 'None',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.slate900,
              ),
            ),
            Text(
              entry == null ? '-' : dayLabel(entry!.date),
              style: AppText.xs.copyWith(
                fontSize: 11,
                color: AppColors.slate500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Appointment History ──────────────────────────────────────────────────

class _History extends StatelessWidget {
  const _History({required this.client, required this.pet});

  final Client client;
  final Pet pet;

  @override
  Widget build(BuildContext context) {
    if (pet.soap.isEmpty) {
      return const SectionCard(
        child: EmptyNote(
          icon: LucideIcons.calendarX,
          text: 'No appointments yet',
        ),
      );
    }
    return Column(
      children: [
        for (final (i, n) in pet.soap.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.only(top: 18),
                        decoration: BoxDecoration(
                          color: i == 0 ? AppColors.primary : Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.primary,
                            width: 3,
                          ),
                        ),
                      ),
                      if (i < pet.soap.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            color: const Color(0xFFC7CCFD),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: SectionCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  dayTimeLabel(n.date),
                                  style: AppText.sm.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.slate900,
                                  ),
                                ),
                              ),
                              Pill(
                                n.vet,
                                fg: AppColors.primary,
                                bg: const Color(0xFFEEF0FF),
                                icon: LucideIcons.stethoscope,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _Soap('S', 'Subjective', n.subjective),
                          _Soap('O', 'Objective', n.objective),
                          _Soap('A', 'Assessment', n.assessment),
                          _Soap('P', 'Plan', n.plan),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Soap extends StatelessWidget {
  const _Soap(this.letter, this.label, this.text);

  final String letter;
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.slate100,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              letter,
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.slate600,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label  ',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.slate500,
                    ),
                  ),
                  TextSpan(text: text),
                ],
              ),
              style: AppText.sm.copyWith(color: AppColors.slate700),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Medical Records ──────────────────────────────────────────────────────

class _Medical extends ConsumerWidget {
  const _Medical({required this.pet});

  final Pet pet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = 'pet-view-${pet.id}';
    final sub = (ref.watch(draftStore(key))['med'] as int?) ?? 0;
    const labels = [
      'SOAP',
      'Prescriptions',
      'Vaccination',
      'Deworming',
      'Lab Tests',
    ];
    final entries = switch (sub) {
      1 => pet.prescriptions,
      2 => pet.vaccinations,
      3 => pet.dewormings,
      4 => pet.labTests,
      _ => const <MedicalEntry>[],
    };
    final (icon, color) = switch (sub) {
      1 => (LucideIcons.pill, const Color(0xFF0EA5E9)),
      2 => (LucideIcons.syringe, const Color(0xFF059669)),
      3 => (LucideIcons.bug, const Color(0xFFD97706)),
      _ => (LucideIcons.flaskConical, const Color(0xFF7C3AED)),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFE4E8F1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  GestureDetector(
                    onTap: () =>
                        ref.read(draftStore(key).notifier).set('med', i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: sub == i ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        labels[i],
                        style: AppText.sm.copyWith(
                          fontWeight: sub == i
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: sub == i
                              ? AppColors.primary
                              : AppColors.slate500,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (sub == 0)
          _History(client: _noClient, pet: pet)
        else if (entries.isEmpty)
          SectionCard(
            child: EmptyNote(
              icon: icon,
              text: 'No ${labels[sub].toLowerCase()} records',
            ),
          )
        else
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: SectionCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, size: 20, color: color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.title,
                            style: AppText.sm.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.slate900,
                            ),
                          ),
                          if (e.detail.isNotEmpty)
                            Text(
                              e.detail,
                              style: AppText.xs.copyWith(
                                color: AppColors.slate600,
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            '${dayLabel(e.date)}'
                            '${e.by.isEmpty ? '' : ' · ${e.by}'}',
                            style: AppText.xs.copyWith(
                              color: AppColors.slate400,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (e.due != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Next due',
                            style: AppText.xs.copyWith(
                              fontSize: 10,
                              color: AppColors.slate400,
                            ),
                          ),
                          Text(
                            relativeDay(e.due),
                            style: AppText.xs.copyWith(
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

final _noClient = Client(id: 0, name: '', phone: '', createdAt: DateTime(2000));

// ── Documents ────────────────────────────────────────────────────────────

class _Documents extends StatelessWidget {
  const _Documents({required this.pet});

  final Pet pet;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton.negative(
          label: 'Upload Document',
          icon: LucideIcons.upload,
          expand: true,
          onPressed: () => notConnected(context, 'Document upload'),
        ),
        const SizedBox(height: 14),
        if (pet.documents.isEmpty)
          const SectionCard(
            child: EmptyNote(icon: LucideIcons.files, text: 'No documents yet'),
          ),
        for (final d in pet.documents)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SectionCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: d.kind == 'PDF'
                          ? const Color(0xFFFEE2E2)
                          : const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      d.kind == 'PDF'
                          ? LucideIcons.fileText
                          : LucideIcons.image,
                      color: d.kind == 'PDF'
                          ? const Color(0xFFDC2626)
                          : const Color(0xFF0284C7),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.name,
                          style: AppText.sm.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.slate900,
                          ),
                        ),
                        Text(
                          '${dayLabel(d.date)} · '
                          '${d.sizeKb >= 1024 ? '${(d.sizeKb / 1024).toStringAsFixed(1)} MB' : '${d.sizeKb} KB'}',
                          style: AppText.xs.copyWith(color: AppColors.slate500),
                        ),
                      ],
                    ),
                  ),
                  MiniIconButton(
                    icon: LucideIcons.download,
                    tooltip: 'Download',
                    onTap: () => notConnected(context, 'Download'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ── Receipts ─────────────────────────────────────────────────────────────

class _Receipts extends StatelessWidget {
  const _Receipts({required this.client, required this.pet});

  final Client client;
  final Pet pet;

  @override
  Widget build(BuildContext context) {
    final rows =
        [
            ...client.services,
            ...client.products,
          ].where((r) => r.petName == pet.name).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final total = rows.fold<double>(0, (a, r) => a + r.total);
    if (rows.isEmpty) {
      return const SectionCard(
        child: EmptyNote(icon: LucideIcons.receipt, text: 'No receipts yet'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [Color(0xFF2433E0), AppColors.sidebar],
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${rows.length} receipts',
                  style: AppText.sm.copyWith(color: Colors.white70),
                ),
              ),
              Text(
                rupees(total),
                style: AppText.xl.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: ActivityCard(row: r),
          ),
      ],
    );
  }
}
