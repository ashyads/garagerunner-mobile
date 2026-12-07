import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/app_info.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_refresh.dart';
import '../clients/clients_widgets.dart' show notConnected;
import '../session/session_store.dart';
import '../shell/nav_config.dart';
import '../shell/navigation.dart';
import 'attendance_screen.dart';
import 'profile_screen.dart';
import 'roles_screen.dart';
import 'settings_store.dart';
import 'settings_widgets.dart';
import 'subscription_screen.dart';
import 'tax_screen.dart';

/// Settings home (`/pr/settings`): profile banner with Attendance and My
/// Profile, then the settings cards.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void push(Widget page) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));

    final cards = <_Option>[
      _Option(
        LucideIcons.userCog,
        'Account Settings',
        'Manage your account and profile',
        soon: true,
        onTap: () => notConnected(context, 'Account settings'),
      ),
      _Option(
        LucideIcons.network,
        'Role Management',
        'Manage roles and staff access',
        onTap: () => push(const RolesScreen()),
      ),
      _Option(
        LucideIcons.receiptIndianRupee,
        'Tax Rate Management',
        'Configure billing entities and tax settings',
        onTap: () => push(const TaxAccountsScreen()),
      ),
      _Option(
        LucideIcons.pawPrint,
        'FurrCrew',
        'Manage your FurrCrew profile',
        soon: true,
        onTap: () => notConnected(context, 'FurrCrew settings'),
      ),
      _Option(
        LucideIcons.chartColumn,
        'Subscription',
        'Manage your plan and billing',
        onTap: () => push(const SubscriptionScreen()),
      ),
      _Option(
        LucideIcons.headphones,
        'Help & Support',
        'Get the help you need',
        onTap: () => openDestination(context, ref, AppDestination.helpCenter),
      ),
    ];

    return SettingsPage(
      title: 'Settings',
      body: AppRefresh(
        onRefresh: mockRefresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _ProfileBanner(
              onAttendance: () => push(const AttendanceScreen()),
              onProfile: () => push(const ProfileScreen()),
            ),
            const SizedBox(height: 20),
            const SectionLabel('Workspace settings'),
            for (final o in cards) ...[
              _OptionCard(option: o),
              const SizedBox(height: 10),
            ],
            const _VersionFooter(),
          ],
        ),
      ),
    );
  }
}

class _ProfileBanner extends ConsumerWidget {
  const _ProfileBanner({required this.onAttendance, required this.onProfile});

  final VoidCallback onAttendance;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionStore);
    final role = ref.watch(settingsStore.select((x) => x.userRole));
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Tone.navySoft, Tone.navy, Tone.navyDeep],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Tone.navy.withValues(alpha: 0.25),
            blurRadius: 24,
            spreadRadius: -6,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.18),
                  ),
                ),
                child: Text(
                  _initials(s.userName),
                  style: AppText.xl.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.lg.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.workspaceName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.xs.copyWith(
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        role,
                        style: AppText.xs.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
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
              Expanded(
                child: _GlassButton(
                  icon: LucideIcons.calendarCheck,
                  label: 'Attendance',
                  onTap: onAttendance,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _GlassButton(
                  icon: LucideIcons.user,
                  label: 'My Profile',
                  onTap: onProfile,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _initials(String name) => name
      .replaceAll(RegExp(r'^(Dr\.?)\s+'), '')
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .take(2)
      .map((p) => p[0].toUpperCase())
      .join();
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 42,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sm.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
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

class _Option {
  const _Option(
    this.icon,
    this.title,
    this.description, {
    required this.onTap,
    this.soon = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
  final bool soon;
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({required this.option});

  final _Option option;

  @override
  Widget build(BuildContext context) {
    final o = option;
    return DecoratedBox(
      decoration: surface(radius: 16),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: o.onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Tone.wash,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Tone.hairline),
                  ),
                  child: Icon(o.icon, size: 20, color: Tone.navy),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o.title,
                        style: AppText.sm.copyWith(
                          color: Tone.ink,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        o.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (o.soon)
                  const StatusPill('Soon', color: Tone.muted)
                else
                  rowChevron,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// App name and installed version under the last card.
class _VersionFooter extends ConsumerWidget {
  const _VersionFooter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(appVersionProvider);
    if (v == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        children: [
          Text(
            'FurrPartner',
            style: AppText.xs.copyWith(
              color: Tone.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            v.label,
            style: AppText.xs.copyWith(
              color: Tone.faint,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}
