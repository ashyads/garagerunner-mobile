import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/common.dart';
import '../auth/auth_store.dart';
import '../../garage/data/garage_data.dart';
import '../../garage/settings/business_data.dart' show garageProfileProvider;
import '../../garage/customers/customers_screen.dart';
import '../../garage/job_cards/job_card_form.dart';
import 'nav_access.dart';
import 'nav_config.dart';
import 'navigation.dart';
import 'shell_store.dart';
import '../../core/widgets/status_bar.dart';
import '../../core/widgets/action_menu.dart';
import '../settings/attendance_actions.dart';
import '../settings/settings_store.dart';
import '../settings/settings_widgets.dart' show fmtTime;

/// The full menu, in the desktop sidebar's navy (`AppSidebar.tsx` at `lg`)
/// laid out like the Garage dashboard's full-screen mobile menu: workspace
/// card, quick actions, icon-tile rows, and a pinned footer grid.
class AppMenuDrawer extends ConsumerWidget {
  const AppMenuDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shell = ref.watch(shellStore);
    final active = shell.activeDestination;
    final nav = ref.watch(mainNavProvider);

    return StatusBarStyle(
      light: true,
      lightNav: true,
      child: Drawer(
        width: MediaQuery.sizeOf(context).width,
        backgroundColor: AppColors.sidebar,
        shape: const RoundedRectangleBorder(),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(-1, -1),
              radius: 1.3,
              colors: [Color(0x593244F9), Color(0x003244F9)],
            ),
          ),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _DrawerHeader(),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    children: [
                      const _WorkspaceCard(),
                      const SizedBox(height: 12),
                      const _CheckIn(),
                      const SizedBox(height: 12),
                      const _QuickActions(),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'MENU',
                          style: AppText.xs.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.9,
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                      ),
                      for (final entry in nav)
                        _NavItem(
                          entry: entry,
                          active:
                              entry.destination == active ||
                              entry.children.contains(active),
                          expanded: shell.expanded.contains(entry.title),
                          activeChild: active,
                        ),
                    ],
                  ),
                ),
                _Footer(active: active),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Square icon tile: #3244F9 with a glow when active, faint white otherwise.
class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon, required this.active});

  final NavIcon icon;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : Colors.white.withValues(alpha: 0.8);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active
            ? AppColors.primary
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        boxShadow: active
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.6),
                  blurRadius: 12,
                  spreadRadius: -2,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: icon.icon != null
          ? Icon(icon.icon, size: 18, color: fg)
          : SvgIcon(icon.asset!, size: 18, color: fg),
    );
  }
}

/// Logo + round close button, with a hairline below.
class _DrawerHeader extends StatelessWidget {
  const _DrawerHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
      ),
      child: Row(
        children: [
          const BrandLogo(size: 32),
          const Spacer(),
          Tooltip(
            message: 'Close menu',
            child: Material(
              color: Colors.white.withValues(alpha: 0.1),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => Navigator.of(context).pop(),
                child: const SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(LucideIcons.x, size: 20, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Workspace card: brand gradient with initials, name, user and phone.
class _WorkspaceCard extends ConsumerWidget {
  const _WorkspaceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final garage = ref.watch(garageProfileProvider);
    final user = ref.watch(garageUserProvider);
    final white70 = Colors.white.withValues(alpha: 0.72);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2433E0), Color(0xFF0A1597)],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  InitialsAvatar.initials(garage.name),
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      garage.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sm.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '${user.name} · ${user.role.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.xs.copyWith(color: white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(vertical: 12),
            color: Colors.white.withValues(alpha: 0.15),
          ),
          Row(
            children: [
              Icon(LucideIcons.phone, size: 14, color: white70),
              const SizedBox(width: 6),
              Text(garage.phone, style: AppText.xs.copyWith(color: white70)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Today's attendance in the menu: tap the pill to check in / out (with
/// location), or the row for the attendance sheet with the timer.
class _CheckIn extends ConsumerWidget {
  const _CheckIn();

  static const _checkInGreen = Color(0xFF007A33);
  static const _checkOutRed = Color(0xFF7F0C1B);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(settingsStore.select((s) => s.today()));
    final busy = ref.watch(attendanceBusy);
    final state = todayState(day);
    final white80 = Colors.white.withValues(alpha: 0.8);

    final Widget status = switch (state) {
      TodayState.notIn => Text(
        'Not checked in',
        style: AppText.sm.copyWith(color: white80),
      ),
      TodayState.checkedIn => Row(
        children: [
          Flexible(
            child: Text(
              'Checked in · ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.sm.copyWith(color: white80),
            ),
          ),
          ElapsedClock(
            from: day!.checkIn!,
            style: AppText.sm.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
      TodayState.checkedOut => Text(
        'Checked out at ${fmtTime(day!.checkOut!)}',
        style: AppText.sm.copyWith(color: white80),
      ),
    };

    return Material(
      color: Colors.white.withValues(alpha: 0.06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => openAttendanceSheet(context, ref),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: state == TodayState.notIn
                      ? Colors.white.withValues(alpha: 0.35)
                      : AppColors.emerald500,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: status),
              if (state != TodayState.checkedOut)
                Material(
                  color:
                      (state == TodayState.notIn ? _checkInGreen : _checkOutRed)
                          .withValues(alpha: busy ? 0.55 : 1),
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: busy ? null : () => markAttendance(context, ref),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            busy
                                ? LucideIcons.locateFixed
                                : state == TodayState.notIn
                                ? LucideIcons.logIn
                                : LucideIcons.logOut,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            busy
                                ? 'Locating…'
                                : state == TodayState.notIn
                                ? 'Check in'
                                : 'Check out',
                            style: AppText.xs.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                const Icon(
                  LucideIcons.circleCheck,
                  size: 18,
                  color: AppColors.emerald500,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// New Job Card (solid white) and New Customer (glass) shortcuts.
class _QuickActions extends ConsumerWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget button({
      required IconData icon,
      required String label,
      required bool solid,
      required VoidCallback onTap,
    }) {
      final fg = solid ? const Color(0xFF0A1597) : Colors.white;
      return Expanded(
        child: Material(
          color: solid ? Colors.white : Colors.white.withValues(alpha: 0.1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: solid
                ? BorderSide.none
                : BorderSide(color: Colors.white.withValues(alpha: 0.15)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox(
              height: 44,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        button(
          icon: LucideIcons.plus,
          label: 'New Job Card',
          solid: true,
          onTap: () {
            shellScaffoldKey.currentState?.closeDrawer();
            openJobCardForm(context);
          },
        ),
        const SizedBox(width: 8),
        button(
          icon: LucideIcons.userPlus,
          label: 'New Customer',
          solid: false,
          onTap: () {
            shellScaffoldKey.currentState?.closeDrawer();
            createCustomer(context, ref);
          },
        ),
      ],
    );
  }
}

class _NavItem extends ConsumerWidget {
  const _NavItem({
    required this.entry,
    required this.active,
    required this.expanded,
    required this.activeChild,
  });

  final NavEntry entry;
  final bool active;
  final bool expanded;
  final AppDestination activeChild;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: active && !entry.hasDropdown
                ? Colors.white.withValues(alpha: 0.09)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              highlightColor: Colors.white.withValues(alpha: 0.06),
              splashColor: Colors.white.withValues(alpha: 0.06),
              onTap: () {
                if (entry.hasDropdown) {
                  final opening = !expanded;
                  ref.read(shellStore.notifier).toggleGroup(entry.title);
                  // Bring the whole opened group into view, clear of the
                  // pinned footer below the list.
                  if (opening) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!context.mounted) return;
                      Scrollable.ensureVisible(
                        context,
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        alignmentPolicy:
                            ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
                      );
                    });
                  }
                } else {
                  openDestination(context, ref, entry.destination!);
                }
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    _IconTile(icon: entry.icon, active: active),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        entry.title,
                        style: AppText.sm.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: active
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                    if (entry.hasDropdown)
                      AnimatedRotation(
                        turns: expanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          LucideIcons.chevronDown,
                          size: 16,
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (entry.hasDropdown && expanded)
            Container(
              margin: const EdgeInsets.only(left: 26, top: 2, bottom: 4),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final child in entry.children)
                    _SubItem(destination: child, active: child == activeChild),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Dropdown child: 44px row; active gets a tinted fill and a bright bar
/// on the guide line.
class _SubItem extends ConsumerWidget {
  const _SubItem({required this.destination, required this.active});

  final AppDestination destination;
  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Material(
            color: active
                ? AppColors.primary.withValues(alpha: 0.3)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              highlightColor: Colors.white.withValues(alpha: 0.06),
              onTap: () => openDestination(context, ref, destination),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        destination.title,
                        style: AppText.sm.copyWith(
                          fontWeight: active
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: active
                              ? Colors.white
                              : Colors.white.withValues(
                                  alpha: destination.comingSoon ? 0.4 : 0.7,
                                ),
                        ),
                      ),
                    ),
                    if (destination.comingSoon) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Soon',
                          style: AppText.xs.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (active)
          Positioned(
            left: -13,
            top: 8,
            bottom: 10,
            child: Container(
              width: 2,
              decoration: BoxDecoration(
                color: const Color(0xFF6C7BFF),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
      ],
    );
  }
}

/// Pinned footer: the web sidebar's "Others" plus Logout, as a tile grid.
class _Footer extends ConsumerWidget {
  const _Footer({required this.active});

  final AppDestination active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget tile({
      required NavIcon icon,
      required String label,
      required VoidCallback onTap,
      bool selected = false,
      bool danger = false,
    }) {
      final fg = danger
          ? const Color(0xFFFDA4AF)
          : selected
          ? Colors.white
          : Colors.white.withValues(alpha: 0.8);
      final bg = danger
          ? const Color(0xFFF43F5E).withValues(alpha: 0.1)
          : selected
          ? AppColors.primary.withValues(alpha: 0.3)
          : Colors.white.withValues(alpha: 0.06);
      return Expanded(
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox(
              height: 64,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  icon.icon != null
                      ? Icon(icon.icon, size: 18, color: fg)
                      : SvgIcon(icon.asset!, size: 18, color: fg),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
      ),
      child: Row(
        children: [
          for (final e in ref.watch(othersNavProvider)) ...[
            tile(
              icon: e.icon,
              label: switch (e.title) {
                'Help Center' => 'Help',
                'Refer & Earn' => 'Refer',
                _ => e.title,
              },
              selected: e.destination == active,
              onTap: () => openDestination(context, ref, e.destination!),
            ),
            const SizedBox(width: 8),
          ],
          tile(
            icon: const NavIcon.lucide(LucideIcons.logOut),
            label: 'Logout',
            danger: true,
            onTap: () async {
              // Confirm first: Logout is one tap away in the menu.
              final yes = await showConfirmSheet(
                context,
                title: 'Log out?',
                message:
                    'You will need to sign in again to use GarageRunner '
                    'on this device.',
                icon: LucideIcons.logOut,
              );
              if (!yes || !context.mounted) return;
              Navigator.of(context).pop();
              ref.read(authStore.notifier).signOut();
            },
          ),
        ],
      ),
    );
  }
}
