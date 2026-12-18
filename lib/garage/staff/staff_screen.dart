import '../../core/api/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_screen.dart'
    show CardStat, CardStatDivider, StatTile;
import '../../features/clients/clients_widgets.dart';
import '../../features/documents/pdf_store.dart' show pdfToolsProvider;
import '../data/job_board_store.dart';
import '../inventory/inventory_screen.dart' show CountTabs, ResultLine;
import 'staff_api.dart';
import 'staff_data.dart';
import 'staff_form.dart';
import 'staff_profile_screen.dart';

/// Staff Management (the dashboard's `/settings/users`, phone view): total,
/// active, mechanics busy and pending invites up top; All · each role ·
/// Inactive; search by name, phone, email or role; a card per person that
/// opens their profile, with Edit, Change Role, Mark Leave,
/// Mark As Inactive and Remove. Add Staff, Invite User and Roles &
/// Permissions sit in the header.
class StaffScreen extends ConsumerStatefulWidget {
  const StaffScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<StaffScreen> createState() => _StaffState();
}

const _all = '__all';
const _inactive = '__inactive';

/// The dialler with their number; copied when the phone can't open one.
Future<void> callStaff(BuildContext context, WidgetRef ref, Staff s) async {
  final tel = '+91${s.digits}';
  final opened = await ref.read(pdfToolsProvider).openLink('tel:$tel');
  if (opened || !context.mounted) return;
  await Clipboard.setData(ClipboardData(text: tel));
  if (context.mounted) toast(context, 'Number copied');
}

Future<void> toggleStaff(BuildContext context, WidgetRef ref, Staff s) async {
  final server = ref.read(staffServer);
  if (server != null) {
    try {
      await server.setActive(s.id, !s.active);
    } on ApiException catch (e) {
      if (context.mounted) toast(context, e.message);
      return;
    }
  } else {
    ref.read(staffStore.notifier).toggle(s.id);
  }
  if (context.mounted) {
    toast(context, '${s.name} is now ${s.active ? 'inactive' : 'active'}');
  }
}

/// Removes [s], with Undo as on the web.
Future<void> removeStaff(BuildContext context, WidgetRef ref, Staff s) async {
  final server = ref.read(staffServer);
  if (server != null) {
    try {
      await server.remove(s.id);
      if (context.mounted) toast(context, '${s.name} removed');
    } on ApiException catch (e) {
      if (context.mounted) toast(context, e.message);
    }
    return;
  }
  final store = ref.read(staffStore.notifier);
  final at = store.remove(s.id);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('${s.name} removed'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => store.restore(s, at),
        ),
      ),
    );
}

/// The row menu (the web's `RowMenu`).
Future<void> staffMenu(
  BuildContext context,
  WidgetRef ref,
  Staff s, {
  VoidCallback? onLeave,
}) => showActionMenu(
  context,
  title: s.name,
  subtitle: s.role,
  actions: [
    MenuAction(
      'Edit Staff',
      LucideIcons.pencil,
      () => openStaffForm(context, staff: s),
    ),
    MenuAction(
      'Change Role',
      LucideIcons.userCog,
      () => openStaffForm(context, staff: s),
    ),
    MenuAction(
      'Mark Leave',
      LucideIcons.calendarCheck2,
      onLeave ?? () => openStaffProfile(context, s.id, section: 'attendance'),
    ),
    if (s.role != 'Owner') ...[
      MenuAction(
        s.active ? 'Mark As Inactive' : 'Mark As Active',
        s.active ? LucideIcons.userX : LucideIcons.userCheck,
        () => toggleStaff(context, ref, s),
      ),
      MenuAction(
        'Remove Staff',
        LucideIcons.trash2,
        () => removeStaff(context, ref, s),
        danger: true,
      ),
    ],
  ],
);

class _StaffState extends ConsumerState<StaffScreen> {
  String _query = '';
  String _tab = _all;

  @override
  Widget build(BuildContext context) {
    final staff = ref.watch(staffStore);
    final board = ref.watch(jobBoardStore);
    final q = _query.trim().toLowerCase().replaceAll(RegExp(r'\s'), '');
    final shown = [
      for (final s in staff)
        if ((_tab == _all ||
                (_tab == _inactive ? !s.active : s.role == _tab)) &&
            (q.isEmpty ||
                [s.name, s.email, s.phone, s.role]
                    .join('|')
                    .toLowerCase()
                    .replaceAll(RegExp(r'\s'), '')
                    .contains(q)))
          s,
    ];
    final active = staff.where((s) => s.active).toList();
    final mechanics = active.where((s) => s.role == 'Mechanic').toList();
    final busy = mechanics.where((s) => openJobs(board, s) > 0).length;
    final inactive = staff.length - active.length;
    final tiles = [
      (
        'Total Staff',
        LucideIcons.users,
        '${staff.length}',
        'Everyone on the roster',
      ),
      (
        'Active Staff',
        LucideIcons.userCheck,
        '${active.length}',
        '$inactive inactive or on leave',
      ),
      (
        'Mechanics Busy',
        LucideIcons.wrench,
        '$busy/${mechanics.length}',
        'Working on a job right now',
      ),
      (
        'Pending Invites',
        LucideIcons.mailPlus,
        '$pendingInvites',
        'Awaiting response',
      ),
    ];

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Staff Management',
            showBack: widget.pushed,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.ellipsis,
                tooltip: 'More',
                onTap: () => showActionMenu(
                  context,
                  title: 'Staff Management',
                  actions: [
                    MenuAction(
                      'Roles & Permissions',
                      LucideIcons.shield,
                      () => _roles(context),
                      hint: 'What each role can do',
                    ),
                    MenuAction(
                      'Invite User',
                      LucideIcons.mailPlus,
                      () => openInviteSheet(context),
                      hint: 'They get a link to set up their login',
                    ),
                    MenuAction(
                      'Bulk Import',
                      LucideIcons.fileUp,
                      () => toast(context, 'Bulk Import is coming soon'),
                      hint: 'Import from CSV file',
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppButton.positive(
                label: 'Add Staff',
                icon: LucideIcons.plus,
                size: AppButtonSize.small,
                onPressed: () => openStaffForm(context),
              ),
            ],
          ),
          Expanded(
            child: AppRefresh(
              onRefresh: mockRefresh,
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: AppSearchField(
                        hint: 'Search by staff name, phone, email or role',
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 148,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                        itemCount: tiles.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, i) {
                          final (title, icon, v, note) = tiles[i];
                          return StatTile(
                            title: title,
                            icon: icon,
                            value: v,
                            growth: null,
                            hero: i == 0,
                            note: note,
                          );
                        },
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: CountTabs<String>(
                      active: _tab,
                      tabs: [
                        (_all, 'All', LucideIcons.layoutGrid, staff.length),
                        for (final r in staffRoles)
                          (
                            r,
                            r == 'Owner' ? 'Owner' : '${r}s',
                            null,
                            staff.where((s) => s.role == r).length,
                          ),
                        (_inactive, 'Inactive', null, inactive),
                      ],
                      onTap: (t) => setState(() => _tab = t),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: ResultLine(
                      '${shown.length} staff member${shown.length == 1 ? '' : 's'}',
                    ),
                  ),
                  if (shown.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: SectionCard(
                          child: EmptyNote(
                            icon: LucideIcons.users,
                            text: 'No staff match.',
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      32 +
                          (widget.pushed
                              ? MediaQuery.paddingOf(context).bottom
                              : 0),
                    ),
                    sliver: SliverList.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) => StaffCard(staff: shown[i]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return widget.pushed ? Scaffold(body: body) : body;
  }

  /// Roles & Permissions: each role with what it does and how many have
  /// it; picking one filters the list to it.
  Future<void> _roles(BuildContext context) async {
    final staff = ref.read(staffStore);
    final picked = await showFormSheet<String>(
      context,
      title: 'Roles & Permissions',
      subtitle: 'What each role can do, and staff admin tools',
      icon: LucideIcons.shield,
      tall: false,
      footer: (sheet) => const SizedBox(height: 12),
      body: (sheet) => Column(
        children: [
          for (final r in staffRoles)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: roleInfo(r).bg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  switch (r) {
                    'Owner' => LucideIcons.shield,
                    'Manager' => LucideIcons.settings,
                    'Mechanic' => LucideIcons.wrench,
                    _ => LucideIcons.eye,
                  },
                  size: 18,
                  color: roleInfo(r).fg,
                ),
              ),
              title: Text(
                r,
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Tone.ink,
                ),
              ),
              subtitle: Text(
                roleInfo(r).description,
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
              trailing: Text(
                '${staff.where((s) => s.role == r).length} staff',
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
              onTap: () => Navigator.of(sheet).pop(r),
            ),
        ],
      ),
    );
    if (picked != null) setState(() => _tab = picked);
  }
}

/// The role's coloured chip.
class RoleChip extends StatelessWidget {
  const RoleChip(this.role, {super.key});
  final String role;

  @override
  Widget build(BuildContext context) {
    final i = roleInfo(role);
    return Pill(role, fg: i.fg, bg: i.bg);
  }
}

/// Active (with open jobs) green, Inactive grey.
class StaffStatusChip extends ConsumerWidget {
  const StaffStatusChip(this.s, {super.key});
  final Staff s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = openJobs(ref.watch(jobBoardStore), s);
    return s.active
        ? Pill(
            busy > 0 ? 'Active · $busy job${busy > 1 ? 's' : ''}' : 'Active',
            fg: const Color(0xFF047857),
            bg: const Color(0xFFECFDF5),
          )
        : const Pill('Inactive', fg: Tone.muted, bg: Tone.wash);
  }
}

/// One person, as the web's phone card: name with role and status; the
/// contact; This Month and Last Login; then the phone number.
class StaffCard extends ConsumerWidget {
  const StaffCard({super.key, required this.staff});

  final Staff staff;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = staff;
    final h = headline(s);
    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => openStaffProfile(context, s.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 6, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            style: AppText.base.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Tone.ink,
                            ),
                          ),
                          if (s.email.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              s.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.xs.copyWith(color: Tone.muted),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [RoleChip(s.role), StaffStatusChip(s)],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Staff options',
                      icon: const Icon(
                        LucideIcons.ellipsisVertical,
                        size: 18,
                        color: Tone.muted,
                      ),
                      onPressed: () => staffMenu(context, ref, s),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FB),
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  children: [
                    CardStat(label: 'This Month', value: h.value),
                    const CardStatDivider(),
                    CardStat(label: 'Last Login', value: s.lastLogin),
                  ],
                ),
              ),
              Container(
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: InkWell(
                  onTap: () => callStaff(context, ref, s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.phone,
                          size: 14,
                          color: Tone.accent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          s.phone,
                          style: AppText.sm.copyWith(
                            fontWeight: FontWeight.w600,
                            color: Tone.accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Off on ${s.weeklyOff}',
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
