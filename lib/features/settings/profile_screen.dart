import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/media/image_pick.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_menu.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/status_bar.dart';
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart'
    show ChoiceChipX, FormCard, notConnected, showFormSheet, toast;
import 'attendance_screen.dart' show AttendanceCalendar;
import 'profile_store.dart';
import 'roles_screen.dart' show PermissionGroupCard;
import 'settings_store.dart';
import 'settings_widgets.dart';

const _view = 'my-profile';
final _inr = NumberFormat.decimalPattern('en_IN');

/// My Profile: the signed-in member's staff page, as the web opens it from
/// Settings: Overview, Education, Shift Plan, Attendance, Work History and
/// Permissions.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _scroll = ScrollController();
  final _heroKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Same as the pet profile: past the hero, a new tab opens at its top
  /// with the tabs still stuck; a short tab eases down to its end.
  void _setTab(String tab) {
    final hero = _heroKey.currentContext?.size?.height;
    if (_scroll.hasClients && hero != null && _scroll.offset > hero) {
      _scroll.jumpTo(hero);
    }
    ref.read(draftStore(_view).notifier).set('tab', tab);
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
    final p = ref.watch(profileStore.select((s) => s.profile));
    final tabs = [
      'Overview',
      if (p.showsEducation) 'Education',
      'Shift Plan',
      'Attendance',
      'Work History',
      'Permissions',
    ];
    final picked = ref.watch(draftStore(_view).select((d) => d['tab']));
    final tab = tabs.contains(picked) ? picked as String : tabs.first;

    return Scaffold(
      backgroundColor: Tone.canvas,
      body: AppRefresh(
        onRefresh: mockRefresh,
        topInset: MediaQuery.paddingOf(context).top,
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(
              child: StatusBarStyle(
                light: true,
                child: KeyedSubtree(
                  key: _heroKey,
                  child: _Hero(profile: p),
                ),
              ),
            ),
            // Sticky tabs that stop just below the status bar.
            SliverLayoutBuilder(
              builder: (context, sc) {
                final statusBar = MediaQuery.paddingOf(context).top;
                final y = sc.scrollOffset > 0
                    ? -sc.scrollOffset
                    : sc.viewportMainAxisExtent - sc.remainingPaintExtent;
                return SliverPersistentHeader(
                  pinned: true,
                  delegate: _TabsDelegate(
                    tabs: tabs,
                    selected: tab,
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
                  'Education' => _EducationTab(profile: p),
                  'Shift Plan' => _ShiftTab(profile: p),
                  'Attendance' => const _AttendanceTab(),
                  'Work History' => const _WorkTab(),
                  'Permissions' => _PermissionsTab(profile: p),
                  _ => _OverviewTab(profile: p),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabsDelegate extends SliverPersistentHeaderDelegate {
  _TabsDelegate({
    required this.tabs,
    required this.selected,
    required this.onTap,
    this.inset = 0,
  });

  final List<String> tabs;
  final String selected;
  final ValueChanged<String> onTap;
  final double inset;

  static const _height = 58.0;

  @override
  double get minExtent => _height + inset;
  @override
  double get maxExtent => _height + inset;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    return Container(
      padding: EdgeInsets.only(top: inset),
      decoration: BoxDecoration(
        color: Tone.canvas,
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
          selected: tabs[i] == selected,
          onTap: () => onTap(tabs[i]),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_TabsDelegate old) =>
      old.selected != selected ||
      old.inset != inset ||
      old.tabs.length != tabs.length;
}

// ── Hero ──────────────────────────────────────────────────────────────────

class _Hero extends ConsumerWidget {
  const _Hero({required this.profile});

  final StaffProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = profile;
    final top = MediaQuery.paddingOf(context).top;

    void photoMenu() => ImagePick.choose(
      context,
      title: 'Profile photo',
      onPicked: (path) {
        ref.read(profileStore.notifier).setPhoto(path);
        toast(context, 'Profile photo updated');
      },
      extra: [
        if (p.hasPhoto)
          MenuAction('Delete photo', LucideIcons.trash2, () async {
            final ok = await showConfirmSheet(
              context,
              title: 'Delete Profile Image',
              message:
                  'Are you sure you want to delete this profile image? '
                  'This action cannot be undone.',
              icon: LucideIcons.trash2,
            );
            if (ok) ref.read(profileStore.notifier).removePhoto();
          }, danger: true),
      ],
    );

    void options() => showActionMenu(
      context,
      title: 'Options',
      actions: [
        MenuAction(
          'Delete Staff',
          LucideIcons.trash2,
          () {},
          danger: true,
          enabled: false,
          hint: "You can't delete your own profile",
        ),
      ],
    );

    return Container(
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, 22),
      decoration: const BoxDecoration(
        gradient: Tone.navyGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _Glass(
                icon: LucideIcons.arrowLeft,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const Spacer(),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _openEditor(context, ref),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.pencil,
                          size: 14,
                          color: Tone.navy,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Edit Information',
                          style: AppText.xs.copyWith(
                            color: Tone.navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _Glass(icon: LucideIcons.ellipsisVertical, onTap: options),
            ],
          ),
          const SizedBox(height: 18),
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                width: 88,
                height: 88,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                    width: 2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: p.photoPath != null
                    ? Image.file(
                        File(p.photoPath!),
                        width: 88,
                        height: 88,
                        fit: BoxFit.cover,
                        // A removed temp file falls back to initials.
                        errorBuilder: (_, _, _) => _initialsText(p.name),
                      )
                    : _initialsText(p.name),
              ),
              Positioned(
                bottom: -12,
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  elevation: 2,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: photoMenu,
                    child: const SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(
                        LucideIcons.camera,
                        size: 15,
                        color: Tone.navy,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            p.name,
            textAlign: TextAlign.center,
            style: AppText.xl.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            alignment: WrapAlignment.center,
            children: [_HeroPill(p.role), _HeroPill('Staff #${p.id}')],
          ),
        ],
      ),
    );
  }

  static Widget _initialsText(String name) => Text(
    _initials(name),
    style: AppText.xxl.copyWith(
      color: Colors.white,
      fontWeight: FontWeight.w700,
    ),
  );

  static String _initials(String name) => name
      .replaceAll(RegExp(r'^(Dr\.?)\s+'), '')
      .split(RegExp(r'\s+'))
      .where((x) => x.isNotEmpty)
      .take(2)
      .map((x) => x[0].toUpperCase())
      .join();
}

class _HeroPill extends StatelessWidget {
  const _HeroPill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: AppText.xs.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.12),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 18, color: Colors.white),
        ),
      ),
    );
  }
}

// ── Shared bits ───────────────────────────────────────────────────────────

/// White panel with a title (and optional subtitle and trailing).
class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.padded = true,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: surface(radius: 18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppText.base.copyWith(
                          color: Tone.ink,
                          fontWeight: FontWeight.w700,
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
                ?trailing,
              ],
            ),
          ),
          Padding(
            padding: padded
                ? const EdgeInsets.fromLTRB(16, 0, 16, 16)
                : EdgeInsets.zero,
            child: child,
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: AppText.sm.copyWith(color: Tone.muted)),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: AppText.sm.copyWith(
                color: Tone.ink,
                fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Tone.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: AppText.xs.copyWith(
          color: Tone.accent,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28),
      decoration: BoxDecoration(
        color: Tone.wash,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Tone.hairline),
      ),
      child: Column(
        children: [
          Icon(icon, size: 24, color: Tone.faint),
          const SizedBox(height: 8),
          Text(text, style: AppText.sm.copyWith(color: Tone.muted)),
        ],
      ),
    );
  }
}

String _minutes(int m) => fmtTime(DateTime(2000, 1, 1, m ~/ 60, m % 60));

// ── Overview ──────────────────────────────────────────────────────────────

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.profile});

  final StaffProfile profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Panel(
          title: 'Personal information',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Field('Name', p.name, strong: true),
              _Field('Email ID', p.email),
              _Field('Role', p.role),
              _Field('Sex', p.gender),
              _Field('Mobile Number', p.phone),
              _Field('Address', p.address),
              const Divider(height: 22, color: Tone.hairline),
              Text(
                'Expertise / Specialisations',
                style: AppText.sm.copyWith(color: Tone.muted),
              ),
              const SizedBox(height: 8),
              if (p.expertises.isEmpty)
                Text('—', style: AppText.sm.copyWith(color: Tone.ink))
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final e in p.expertises) _Tag(e)],
                ),
            ],
          ),
        ),
        _Panel(
          title: 'Experience',
          subtitle: 'Total years of experience',
          child: _ValueBox(
            label: 'Total Experience',
            value: p.experience == null ? '—' : '${p.experience} Years',
          ),
        ),
        if (p.license.isNotEmpty)
          _Panel(
            title: 'License Number',
            subtitle: "Issued doctor's license number",
            child: _ValueBox(
              label: "Doctor's License Number",
              value: p.license,
            ),
          ),
        _Panel(
          title: 'About Yourself',
          subtitle: 'Brief description of staff member',
          child: _ValueBox(
            label: 'About Yourself',
            value: p.about.isEmpty ? '—' : p.about,
          ),
        ),
        if (p.documents.isNotEmpty)
          _Panel(
            title: 'Verification Documents',
            child: Column(
              children: [
                for (final d in StaffDoc.values)
                  if (p.documents.contains(d)) _DocTile(doc: d),
              ],
            ),
          ),
        _Gallery(images: p.gallery),
        if (!p.isReceptionist) ...[
          const _ServicesPanel(),
          _Panel(
            title: 'Species Selection',
            subtitle: 'Species that this staff member caters to',
            child: p.species.isEmpty
                ? Text(
                    'No species selected',
                    style: AppText.sm.copyWith(color: Tone.muted),
                  )
                : Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in p.species) _Tag(speciesLabels[s] ?? s),
                    ],
                  ),
          ),
          if (p.achievements.isNotEmpty)
            _Panel(
              title: 'Achievements',
              child: Column(
                children: [
                  for (final a in p.achievements)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Tone.wash,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.title,
                                  style: AppText.sm.copyWith(
                                    color: Tone.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  a.year,
                                  style: AppText.xs.copyWith(color: Tone.muted),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFF7E0),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              LucideIcons.award,
                              size: 18,
                              color: Tone.gold,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _ValueBox extends StatelessWidget {
  const _ValueBox({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Tone.wash,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Tone.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.xs.copyWith(color: Tone.muted)),
          const SizedBox(height: 3),
          Text(
            value,
            style: AppText.sm.copyWith(
              color: Tone.ink,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile({required this.doc});

  final StaffDoc doc;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Tone.hairline),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Tone.wash,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              doc == StaffDoc.other ? LucideIcons.fileText : LucideIcons.idCard,
              size: 18,
              color: Tone.navy,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              doc.label,
              style: AppText.sm.copyWith(
                color: Tone.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          AppButton.positive(
            label: 'View Document',
            size: AppButtonSize.small,
            onPressed: () => notConnected(context, 'Document viewer'),
          ),
        ],
      ),
    );
  }
}

/// Staff Gallery: add, remove and long-press drag to reorder.
class _Gallery extends ConsumerWidget {
  const _Gallery({required this.images});

  final List<GalleryImage> images;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(profileStore.notifier);
    const size = 96.0;
    return _Panel(
      title: 'Staff Gallery',
      subtitle: 'Images of this staff member · hold and drag to reorder',
      child: SizedBox(
        height: size,
        child: ReorderableListView(
          scrollDirection: Axis.horizontal,
          buildDefaultDragHandles: false,
          onReorder: store.moveGalleryImage,
          proxyDecorator: (child, _, _) =>
              Material(color: Colors.transparent, child: child),
          footer: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => showActionMenu(
                context,
                title: 'Add to gallery',
                actions: [
                  MenuAction('Take photo', LucideIcons.camera, () async {
                    final p = await ImagePick.one(context, ImageSource.camera);
                    if (p != null) store.addGalleryImages([p]);
                  }),
                  MenuAction(
                    'Choose from library',
                    LucideIcons.images,
                    () async {
                      final ps = await ImagePick.many(context);
                      store.addGalleryImages(ps);
                      if (ps.isNotEmpty && context.mounted) {
                        toast(
                          context,
                          ps.length == 1
                              ? 'Image added'
                              : '${ps.length} images added',
                        );
                      }
                    },
                  ),
                ],
              ),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: Tone.wash,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Tone.hairline),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(LucideIcons.imagePlus, color: Tone.navy),
                    const SizedBox(height: 4),
                    Text('Add', style: AppText.xs.copyWith(color: Tone.body)),
                  ],
                ),
              ),
            ),
          ),
          children: [
            for (final (i, g) in images.indexed)
              ReorderableDelayedDragStartListener(
                key: ValueKey(g.id),
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Stack(
                    children: [
                      Container(
                        width: size,
                        height: size,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Color(g.color),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: g.path != null
                            ? Image.file(
                                File(g.path!),
                                fit: BoxFit.cover,
                                cacheWidth: 300,
                                errorBuilder: (_, _, _) => const Icon(
                                  LucideIcons.imageOff,
                                  color: Tone.faint,
                                ),
                              )
                            : Icon(
                                LucideIcons.image,
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Material(
                          color: Colors.white,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => store.removeGalleryImage(g.id),
                            child: const SizedBox(
                              width: 24,
                              height: 24,
                              child: Icon(
                                LucideIcons.x,
                                size: 13,
                                color: Tone.negative,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Connected Service: switch a service on and set this member's price.
class _ServicesPanel extends ConsumerWidget {
  const _ServicesPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(profileStore);
    final store = ref.read(profileStore.notifier);
    final cats = s.serviceCategories;
    return _Panel(
      title: 'Connected Service',
      subtitle:
          '${s.services.where((x) => x.active).length} of '
          '${s.services.length} services offered',
      padded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              children: [
                ChoiceChipX(
                  label: 'All',
                  selected: s.serviceTab == null,
                  onTap: () => store.setServiceTab(null),
                ),
                for (final c in cats) ...[
                  const SizedBox(width: 8),
                  ChoiceChipX(
                    label: c,
                    selected: s.serviceTab == c,
                    onTap: () => store.setServiceTab(c),
                  ),
                ],
              ],
            ),
          ),
          for (final sv in s.visibleServices) ...[
            const Divider(height: 1, color: Tone.hairline),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sv.name,
                              style: AppText.sm.copyWith(
                                color: sv.active ? Tone.ink : Tone.body,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${sv.category} · list ₹${_inr.format(sv.basePrice)}',
                              style: AppText.xs.copyWith(color: Tone.muted),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: sv.active,
                        activeTrackColor: Tone.positive,
                        onChanged: (v) {
                          store.toggleService(sv.id, v);
                          toast(context, 'Service updated');
                        },
                      ),
                    ],
                  ),
                  if (sv.active)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, right: 4),
                      child: AppInput(
                        key: ValueKey('price-${sv.id}'),
                        label: 'Your price',
                        hideLabel: true,
                        hint: 'Your price',
                        prefixText: '₹ ',
                        numeric: true,
                        keyboardType: TextInputType.number,
                        initialValue: '${sv.effectivePrice}',
                        onChanged: (v) {
                          final n = int.tryParse(v.trim());
                          if (n != null) store.setServicePrice(sv.id, n);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (s.visibleServices.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'No services in this category yet.',
                textAlign: TextAlign.center,
                style: AppText.sm.copyWith(color: Tone.muted),
              ),
            ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

// ── Education ─────────────────────────────────────────────────────────────

class _EducationTab extends StatelessWidget {
  const _EducationTab({required this.profile});

  final StaffProfile profile;

  @override
  Widget build(BuildContext context) {
    final list = profile.educations;
    return _Panel(
      title: 'Education History',
      child: list.isEmpty
          ? const _Empty(
              LucideIcons.graduationCap,
              'No education details added yet',
            )
          : Column(
              children: [
                for (final e in list)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Tone.wash,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Tone.hairline),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Tone.accent.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            LucideIcons.graduationCap,
                            size: 18,
                            color: Tone.accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.degree,
                                style: AppText.sm.copyWith(
                                  color: Tone.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                e.institution,
                                style: AppText.xs.copyWith(color: Tone.body),
                              ),
                              const SizedBox(height: 8),
                              StatusPill(
                                '${e.startYear ?? '—'} — '
                                '${e.endYear ?? 'Present'}',
                                color: Tone.muted,
                                icon: LucideIcons.calendar,
                              ),
                            ],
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

// ── Shift plan ────────────────────────────────────────────────────────────

class _ShiftTab extends StatelessWidget {
  const _ShiftTab({required this.profile});

  final StaffProfile profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return _Panel(
      title: 'Shift Plan',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Open 24x7', style: AppText.xs.copyWith(color: Tone.body)),
          Switch(
            value: p.openAllDay,
            activeTrackColor: Tone.positive,
            onChanged: null,
          ),
        ],
      ),
      child: Opacity(
        opacity: p.openAllDay ? 0.4 : 1,
        child: p.shifts.isEmpty
            ? Text(
                'No shifts assigned.',
                style: AppText.sm.copyWith(color: Tone.muted),
              )
            : Column(
                children: [
                  for (final (i, s) in p.shifts.indexed)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Tone.hairline),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            s.name.isEmpty ? 'Shift ${i + 1}' : s.name,
                            style: AppText.sm.copyWith(
                              color: Tone.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              for (var d = 0; d < 7; d++) ...[
                                if (d > 0) const SizedBox(width: 4),
                                Expanded(
                                  child: _DayPill(d, s.days.contains(d)),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _TimeBox(
                                  'Shift Start Time',
                                  _minutes(s.start),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _TimeBox(
                                  'Shift End Time',
                                  _minutes(s.end),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _DayPill extends StatelessWidget {
  const _DayPill(this.day, this.on);

  final int day;
  final bool on;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? Tone.navy : Tone.wash,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: on ? Tone.navy : Tone.hairline),
      ),
      child: Text(
        shiftDays[day],
        style: AppText.xs.copyWith(
          color: on ? Colors.white : Tone.body,
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppFieldLabel(label),
        const SizedBox(height: 6),
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Tone.wash,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Tone.hairline),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.clock, size: 15, color: Tone.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sm.copyWith(
                    color: Tone.ink,
                    fontWeight: FontWeight.w600,
                    fontFeatures: tabular,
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

// ── Attendance ────────────────────────────────────────────────────────────

class _AttendanceTab extends ConsumerWidget {
  const _AttendanceTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsStore);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.isOwner) ...[
          Align(
            alignment: Alignment.centerRight,
            child: AppButton.negative(
              label: 'Request History',
              icon: LucideIcons.history,
              onPressed: () => _openLeaveHistory(context),
            ),
          ),
          const SizedBox(height: 12),
        ],
        AttendanceCalendar(state: s, counts: true),
      ],
    );
  }
}

/// `LeaveHistoryModal`: every request, with Approve / Reject on pending.
void _openLeaveHistory(BuildContext context) {
  showFormSheet<void>(
    context,
    title: 'Leave(s) History',
    icon: LucideIcons.history,
    body: (sheet) => Consumer(
      builder: (sheet, ref, _) {
        final s = ref.watch(settingsStore);
        final store = ref.read(settingsStore.notifier);
        final leaves = [...s.leaves]
          ..sort((a, b) => b.start.compareTo(a.start));
        if (leaves.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Text(
              'No leave requests found.',
              textAlign: TextAlign.center,
              style: AppText.sm.copyWith(color: Tone.muted),
            ),
          );
        }
        String range(LeaveRequest l) {
          String one(DateTime d) =>
              l.allDay ? fmtDay(d) : '${fmtDay(d)}, ${fmtTime(d)}';
          return l.multipleDays || !l.allDay
              ? '${one(l.start)} – ${one(l.end)}'
              : fmtDay(l.start);
        }

        return Column(
          children: [
            for (final (i, l) in leaves.indexed)
              _TimelineRow(
                last: i == leaves.length - 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      range(l),
                      style: AppText.sm.copyWith(
                        color: Tone.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Reason : ${l.reason.isEmpty ? 'No reason provided' : l.reason}',
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                    const SizedBox(height: 8),
                    if (l.status == LeaveStatus.pending && s.isOwner)
                      Row(
                        children: [
                          Expanded(
                            child: AppButton.negative(
                              label: 'Reject',
                              size: AppButtonSize.small,
                              expand: true,
                              onPressed: () => store.setLeaveStatus(
                                l.id,
                                LeaveStatus.rejected,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AppButton.positive(
                              label: 'Approve',
                              size: AppButtonSize.small,
                              expand: true,
                              onPressed: () => store.setLeaveStatus(
                                l.id,
                                LeaveStatus.approved,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      StatusPill(
                        switch (l.status) {
                          LeaveStatus.pending => 'Pending',
                          LeaveStatus.approved => 'Approved',
                          LeaveStatus.rejected => 'Rejected',
                          LeaveStatus.revoked => 'Revoked',
                        },
                        color: switch (l.status) {
                          LeaveStatus.approved => Tone.positive,
                          LeaveStatus.rejected => Tone.negative,
                          LeaveStatus.pending => const Color(0xFFB7791F),
                          LeaveStatus.revoked => Tone.muted,
                        },
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// Dot and line on the left, content on the right.
class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.child, required this.last});

  final Widget child;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                const SizedBox(height: 5),
                Container(
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(
                    color: Tone.accent,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!last)
                  Expanded(child: Container(width: 1, color: Tone.hairline)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 18),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Work history ──────────────────────────────────────────────────────────

class _WorkTab extends ConsumerWidget {
  const _WorkTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(profileStore);
    final store = ref.read(profileStore.notifier);
    final name = s.profile.name;
    final entries = s.workOnDay;

    Future<void> pickDate() async {
      final d = await showDatePicker(
        context: context,
        initialDate: s.workDate,
        firstDate: DateTime(2020),
        lastDate: DateTime.now().add(const Duration(days: 365)),
      );
      if (d != null) store.setWorkDate(d);
    }

    InlineSpan strong(String t) => TextSpan(
      text: t,
      style: const TextStyle(color: Tone.ink, fontWeight: FontWeight.w600),
    );

    TextSpan line(WorkEntry w) {
      final time = fmtTime(w.at);
      return switch (w.kind) {
        WorkKind.appointments => TextSpan(
          children: [
            strong(name),
            TextSpan(
              text:
                  ' ${switch (w.status) {
                    'Completed' => 'completed the appointment with',
                    'Created' => 'created an appointment for',
                    _ => '${w.status.toLowerCase()} the appointment with',
                  }} ',
            ),
            strong('"${w.customer}"'),
            TextSpan(text: ' at $time'),
          ],
        ),
        WorkKind.inventory => TextSpan(
          children: [
            strong(w.invoice),
            const TextSpan(text: ' generated for '),
            strong('"${w.customer}"'),
            const TextSpan(text: ' amounting to '),
            strong('₹${_inr.format(w.amount)}'),
            TextSpan(text: ' at $time'),
          ],
        ),
        WorkKind.enquiries => TextSpan(
          children: [
            strong('Enquiry'),
            const TextSpan(text: ' received from '),
            strong('"${w.customer}"'),
            TextSpan(text: ' (${w.contact}) at $time'),
          ],
        ),
      };
    }

    Widget navBtn(IconData icon, int by) => Material(
      color: Tone.wash,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => store.shiftWorkDate(by),
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(icon, size: 16, color: Tone.body),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Segmented(
          options: const ['Appointments', 'Inventory', 'Enquiries'],
          index: s.workKind.index,
          onChanged: (i) => store.setWorkKind(WorkKind.values[i]),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(6),
          decoration: surface(radius: 14),
          child: Row(
            children: [
              navBtn(LucideIcons.chevronLeft, -1),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: pickDate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          LucideIcons.calendar,
                          size: 15,
                          color: Tone.navy,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          fmtDay(s.workDate),
                          style: AppText.sm.copyWith(
                            color: Tone.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              navBtn(LucideIcons.chevronRight, 1),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: surface(radius: 18),
          child: entries.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No work history found.',
                    textAlign: TextAlign.center,
                    style: AppText.sm.copyWith(color: Tone.muted),
                  ),
                )
              : Column(
                  children: [
                    for (final (i, w) in entries.indexed)
                      _TimelineRow(
                        last: i == entries.length - 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${fmtTime(w.at)} • ${fmtDay(w.at)}',
                              style: AppText.xs.copyWith(
                                color: Tone.muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text.rich(
                              line(w),
                              style: AppText.sm.copyWith(
                                color: Tone.body,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

// ── Permissions ───────────────────────────────────────────────────────────

class _PermissionsTab extends ConsumerWidget {
  const _PermissionsTab({required this.profile});

  final StaffProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsStore);
    final role = s.roles.where((r) => r.name == profile.role).firstOrNull;
    final granted = role?.permissionIds ?? const <int>{};
    final open = ref.watch(
      draftStore(_view).select((d) => d['open'] as Set<String>? ?? const {}),
    );
    final draft = ref.read(draftStore(_view).notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            'Access from the ${profile.role} role · '
            '${granted.length} of ${s.permissions.length} permissions',
            style: AppText.xs.copyWith(color: Tone.muted),
          ),
        ),
        for (final e in s.permissionGroups.entries) ...[
          PermissionGroupCard(
            name: e.key,
            items: e.value,
            selected: granted,
            open: open.contains(e.key),
            onToggleOpen: () => draft.set(
              'open',
              open.contains(e.key)
                  ? ({...open}..remove(e.key))
                  : {...open, e.key},
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

// ── Edit information ─────────────────────────────────────────────────────

void _openEditor(BuildContext context, WidgetRef ref) {
  final key = 'profile-edit-${DateTime.now().microsecondsSinceEpoch}';
  final start = ref.read(profileStore).profile;

  StaffProfile current() =>
      (ref.read(draftStore(key))['p'] as StaffProfile?) ?? start;

  showFormSheet<void>(
    context,
    title: 'Edit Information',
    subtitle: 'Staff #${start.id}',
    icon: LucideIcons.userPen,
    canvas: true,
    primary: 'Save Changes',
    onSubmit: () {
      final p = current();
      if (p.name.trim().isEmpty || p.phone.trim().isEmpty) {
        ref.read(draftStore(key).notifier).set('tried', true);
        toast(context, 'Name and mobile number are required');
        return;
      }
      ref.read(profileStore.notifier).save(p);
      Navigator.of(context).pop();
      toast(context, 'Profile updated');
    },
    body: (sheet) => Consumer(
      builder: (sheet, ref, _) {
        final d = ref.watch(draftStore(key));
        final draft = ref.read(draftStore(key).notifier);
        final p = (d['p'] as StaffProfile?) ?? start;
        final tried = d['tried'] == true;
        void set(StaffProfile next) => draft.set('p', next);

        Widget gap(Widget w) =>
            Padding(padding: const EdgeInsets.only(bottom: 14), child: w);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormCard(
              title: 'Personal',
              icon: LucideIcons.user,
              children: [
                gap(
                  AppInput(
                    label: 'Name',
                    required: true,
                    initialValue: p.name,
                    error: tried && p.name.trim().isEmpty
                        ? 'Name is required'
                        : null,
                    onChanged: (v) => set(current().copyWith(name: v)),
                  ),
                ),
                gap(
                  AppInput(
                    label: 'Email ID',
                    hint: 'name@clinic.com',
                    keyboardType: TextInputType.emailAddress,
                    initialValue: p.email,
                    onChanged: (v) => set(current().copyWith(email: v.trim())),
                  ),
                ),
                gap(
                  AppInput(
                    label: 'Mobile Number',
                    required: true,
                    keyboardType: TextInputType.phone,
                    initialValue: p.phone,
                    error: tried && p.phone.trim().isEmpty
                        ? 'Mobile number is required'
                        : null,
                    onChanged: (v) => set(current().copyWith(phone: v)),
                  ),
                ),
                gap(
                  AppDropdown<String>(
                    label: 'Sex',
                    icon: LucideIcons.user,
                    value: p.gender,
                    options: const [
                      DropOption('Male', 'Male'),
                      DropOption('Female', 'Female'),
                      DropOption('Other', 'Other'),
                    ],
                    onChanged: (v) => set(current().copyWith(gender: v)),
                  ),
                ),
                AppInput(
                  label: 'Address',
                  hint: 'House, street, area, city, PIN',
                  maxLines: 3,
                  initialValue: p.address,
                  onChanged: (v) => set(current().copyWith(address: v)),
                ),
              ],
            ),
            FormCard(
              title: 'Professional',
              icon: LucideIcons.briefcaseMedical,
              children: [
                gap(
                  AppInput(
                    label: 'Total Experience (years)',
                    hint: 'e.g. 5',
                    numeric: true,
                    keyboardType: TextInputType.number,
                    initialValue: p.experience?.toString() ?? '',
                    onChanged: (v) {
                      final n = int.tryParse(v.trim());
                      set(
                        n == null
                            ? current().copyWith(clearExperience: true)
                            : current().copyWith(experience: n),
                      );
                    },
                  ),
                ),
                if (p.showsEducation)
                  gap(
                    AppInput(
                      label: "Doctor's License Number",
                      hint: "Enter issued doctor's license number",
                      initialValue: p.license,
                      onChanged: (v) =>
                          set(current().copyWith(license: v.trim())),
                    ),
                  ),
                gap(
                  AppInput(
                    label: 'Expertise / Specialisations',
                    hint: 'Separate with commas',
                    initialValue: p.expertises.join(', '),
                    onChanged: (v) => set(
                      current().copyWith(
                        expertises: [
                          for (final x in v.split(','))
                            if (x.trim().isNotEmpty) x.trim(),
                        ],
                      ),
                    ),
                  ),
                ),
                AppInput(
                  label: 'About Yourself',
                  hint: 'Brief description of staff member',
                  maxLines: 4,
                  initialValue: p.about,
                  onChanged: (v) => set(current().copyWith(about: v)),
                ),
              ],
            ),
            FormCard(
              title: 'Species Selection',
              icon: LucideIcons.pawPrint,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in speciesLabels.entries)
                      ChoiceChipX(
                        label: e.value,
                        selected: p.species.contains(e.key),
                        onTap: () => set(
                          current().copyWith(
                            species: p.species.contains(e.key)
                                ? [
                                    for (final s in p.species)
                                      if (s != e.key) s,
                                  ]
                                : [...p.species, e.key],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
