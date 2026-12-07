import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/pinned_bar.dart';
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart' show showFormSheet, toast, EmptyNote;
import 'settings_store.dart';
import 'settings_widgets.dart';

/// Role Management (`/pr/settings/roles`): search, Edit, Assigned Staff
/// and "Request Custom Role".
class RolesScreen extends ConsumerWidget {
  const RolesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsStore);
    final roles = s.visibleRoles;
    final total = s.permissions.length;

    return SettingsPage(
      title: 'Role Management',
      bottom: AppButton.positive(
        label: 'Request Custom Role',
        icon: LucideIcons.users,
        expand: true,
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const RoleEditorScreen()),
        ),
      ),
      body: Builder(
        builder: (context) => AppRefresh(
          onRefresh: mockRefresh,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(16, 16, 16, pinnedBarInset(context)),
            children: [
              _SearchBox(
                hint: 'Search roles',
                initial: s.roleQuery,
                onChanged: ref.read(settingsStore.notifier).setRoleQuery,
              ),
              const SizedBox(height: 8),
              SectionLabel('${roles.length} roles'),
              if (roles.isEmpty)
                const EmptyNote(
                  icon: LucideIcons.users,
                  text: 'No roles found.',
                )
              else
                for (final r in roles) ...[
                  _RoleCard(role: r, total: total),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.role, required this.total});

  final Role role;
  final int total;

  @override
  Widget build(BuildContext context) {
    final r = role;
    final count = r.permissionIds.length;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: surface(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: r.owner ? Tone.navy : Tone.wash,
                  borderRadius: BorderRadius.circular(12),
                  border: r.owner ? null : Border.all(color: Tone.hairline),
                ),
                child: Icon(
                  r.owner ? LucideIcons.crown : LucideIcons.shieldCheck,
                  size: 18,
                  color: r.owner ? Colors.white : Tone.navy,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.name,
                      style: AppText.base.copyWith(
                        color: Tone.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      r.owner
                          ? 'All Permissions Granted'
                          : '$count Permissions Granted',
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : count / total,
              minHeight: 4,
              color: Tone.navy,
              backgroundColor: Tone.wash,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppButton.negative(
                  label: r.owner ? 'Locked' : 'Edit',
                  icon: r.owner ? LucideIcons.lock : LucideIcons.pencil,
                  expand: true,
                  onPressed: r.owner
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => RoleEditorScreen(roleId: r.id),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton.negative(
                  label: 'Staff (${r.staff.length})',
                  icon: LucideIcons.users,
                  expand: true,
                  onPressed: () => _openStaff(context, r),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _openStaff(BuildContext context, Role r) => showFormSheet<void>(
    context,
    title: 'Assigned Staff',
    subtitle: r.name,
    icon: LucideIcons.users,
    tall: false,
    body: (_) => r.staff.isEmpty
        ? const EmptyNote(
            icon: LucideIcons.userX,
            text: 'No staff assigned to this role.',
          )
        : Column(
            children: [
              for (final name in r.staff)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Initials(name, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          name,
                          style: AppText.sm.copyWith(
                            color: Tone.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      StatusPill(r.name, color: Tone.navy),
                    ],
                  ),
                ),
            ],
          ),
  );
}

/// Edit a role's permissions (`/roles/[roleId]`) or create one
/// (`/roles/create`, with a name): groups with a select-all checkbox.
class RoleEditorScreen extends ConsumerStatefulWidget {
  const RoleEditorScreen({super.key, this.roleId});

  /// Null creates a new role.
  final int? roleId;

  @override
  ConsumerState<RoleEditorScreen> createState() => _RoleEditorState();
}

class _RoleEditorState extends ConsumerState<RoleEditorScreen> {
  int? get roleId => widget.roleId;

  /// A fresh draft per opening, so unsaved edits never linger.
  late final _key =
      'role-${roleId ?? 'new'}-${DateTime.now().microsecondsSinceEpoch}';

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsStore);
    final role = roleId == null ? null : s.roleById(roleId!);
    final draft = ref.read(draftStore(_key).notifier);
    final d = ref.watch(draftStore(_key));
    final perms = (d['perms'] as Set<int>?) ?? {...?role?.permissionIds};
    final open = (d['open'] as Set<String>?) ?? const <String>{};
    final groups = s.permissionGroups;
    final creating = roleId == null;

    void save() {
      if (creating) {
        final name = ((d['name'] as String?) ?? '').trim();
        if (name.isEmpty) {
          toast(context, 'Please enter a role name');
          return;
        }
        if (perms.isEmpty) {
          toast(context, 'Please select at least one permission');
          return;
        }
        ref.read(settingsStore.notifier).createRole(name, perms);
      } else {
        ref.read(settingsStore.notifier).saveRolePermissions(roleId!, perms);
      }
      Navigator.of(context).pop();
    }

    return SettingsPage(
      title: creating ? 'Request Custom Role' : 'Edit Role',
      bottom: Row(
        children: [
          Expanded(
            child: AppButton.negative(
              label: 'Cancel',
              expand: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: AppButton.positive(
              label: creating ? 'Create Role' : 'Save Changes',
              expand: true,
              onPressed: save,
            ),
          ),
        ],
      ),
      body: Builder(
        builder: (context) => ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(16, 16, 16, pinnedBarInset(context)),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: surface(radius: 16),
              child: creating
                  ? AppInput(
                      label: 'Role name',
                      required: true,
                      hint: 'Enter role name (e.g., Junior Vet)',
                      initialValue: (d['name'] as String?) ?? '',
                      onChanged: (v) => draft.set('name', v),
                    )
                  : Row(
                      children: [
                        const Icon(
                          LucideIcons.shieldCheck,
                          size: 20,
                          color: Tone.navy,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            role?.name ?? 'Role',
                            style: AppText.lg.copyWith(
                              color: Tone.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 8),
            SectionLabel(
              'Permissions',
              trailing: Text(
                '${perms.length} of ${s.permissions.length} selected',
                style: AppText.xs.copyWith(
                  color: Tone.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            for (final e in groups.entries) ...[
              PermissionGroupCard(
                name: e.key,
                items: e.value,
                selected: perms,
                open: open.contains(e.key),
                onToggleOpen: () => draft.set(
                  'open',
                  open.contains(e.key)
                      ? ({...open}..remove(e.key))
                      : {...open, e.key},
                ),
                onChanged: (next) => draft.set('perms', next),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

/// Collapsible permission group with a group tick and one tick per
/// permission; read-only when [onChanged] is null.
class PermissionGroupCard extends StatelessWidget {
  const PermissionGroupCard({
    super.key,
    required this.name,
    required this.items,
    required this.selected,
    required this.open,
    required this.onToggleOpen,
    this.onChanged,
  });

  final String name;
  final List<Permission> items;
  final Set<int> selected;
  final bool open;
  final VoidCallback onToggleOpen;
  final ValueChanged<Set<int>>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final on = items.where((p) => selected.contains(p.id)).length;
    final all = on == items.length;
    final groupValue = all ? true : (on == 0 ? false : null);
    return Container(
      decoration: surface(radius: 14),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onToggleOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: open ? 0.25 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: const Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: Tone.muted,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      style: AppText.sm.copyWith(
                        color: Tone.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '$on/${items.length}',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                  Checkbox(
                    tristate: true,
                    value: groupValue,
                    fillColor: _tick,
                    side: const BorderSide(color: Tone.faint, width: 1.4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                    onChanged: change == null
                        ? null
                        : (_) {
                            final next = {...selected};
                            if (all) {
                              next.removeAll(items.map((p) => p.id));
                            } else {
                              next.addAll(items.map((p) => p.id));
                            }
                            change(next);
                          },
                  ),
                ],
              ),
            ),
          ),
          if (open) ...[
            const Divider(height: 1, color: Tone.hairline),
            for (final p in items)
              InkWell(
                onTap: change == null
                    ? null
                    : () => change(
                        selected.contains(p.id)
                            ? ({...selected}..remove(p.id))
                            : {...selected, p.id},
                      ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(38, 2, 6, 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          p.name,
                          style: AppText.sm.copyWith(color: Tone.body),
                        ),
                      ),
                      Checkbox(
                        value: selected.contains(p.id),
                        fillColor: _tick,
                        side: const BorderSide(color: Tone.faint, width: 1.4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                        onChanged: change == null
                            ? null
                            : (v) => change(
                                v == true
                                    ? {...selected, p.id}
                                    : ({...selected}..remove(p.id)),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

/// Search field on the canvas (shared by roles and attendance).
class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.hint,
    required this.initial,
    required this.onChanged,
  });

  final String hint;
  final String initial;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) =>
      SettingsSearch(hint: hint, initial: initial, onChanged: onChanged);
}

/// White search box with a hairline border.
class SettingsSearch extends StatelessWidget {
  const SettingsSearch({
    super.key,
    required this.hint,
    required this.initial,
    required this.onChanged,
  });

  final String hint;
  final String initial;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: initial,
      onChanged: onChanged,
      style: AppText.sm.copyWith(color: Tone.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppText.sm.copyWith(color: Tone.faint),
        prefixIcon: const Icon(LucideIcons.search, size: 16, color: Tone.muted),
        filled: true,
        fillColor: Colors.white,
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
    );
  }
}

/// Navy when ticked, even read-only (the web shows them at full opacity).
final _tick = WidgetStateProperty.resolveWith<Color>(
  (s) => s.contains(WidgetState.selected) ? Tone.navy : Colors.transparent,
);
