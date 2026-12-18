import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/settings/settings_widgets.dart'
    show StatusPill, rowChevron;
import '../help/help_screen.dart';
import '../services/services_data.dart';
import '../services/services_screen.dart';
import '../staff/staff_data.dart';
import '../staff/staff_profile_screen.dart';
import '../staff/staff_screen.dart';
import 'business_data.dart';
import 'garage_settings_screen.dart';
import 'security_screen.dart';
import 'print_templates_screen.dart';
import 'garage_subscription_screen.dart';

/// Settings home (the dashboard's `/settings`, phone view): the garage
/// banner with Edit Profile and My Profile, then the settings in groups.
/// Each card says what is set up today; ones not built yet are marked
/// Soon and can't be opened, as on the web.
class GarageSettingsHome extends ConsumerStatefulWidget {
  const GarageSettingsHome({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<GarageSettingsHome> createState() => _HomeState();
}

typedef _Item = ({
  IconData icon,
  String title,
  String desc,
  String? meta,
  String keywords,
  VoidCallback? open,
});

class _HomeState extends ConsumerState<GarageSettingsHome> {
  String _query = '';

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(businessStore);
    final garage = (biz['GARAGE'] as Map?) ?? const {};
    final address = (garage['address'] as Map?) ?? const {};
    final entities = activeEntities(biz);
    final staff = ref.watch(staffStore);
    final services = ref
        .watch(labourProvider)
        .where((c) => c['active'] != false)
        .length;
    final owner = staff.where((s) => s.role == 'Owner').firstOrNull;
    final city = '${address['city'] ?? ''}, ${address['state'] ?? ''}';

    final groups = <(String, String, List<_Item>)>[
      (
        'Garage',
        'Your business, how you bill and what you offer',
        [
          (
            icon: LucideIcons.building2,
            title: 'Business Profile',
            desc: 'Garage name, address, contact and logo',
            meta: city,
            keywords: 'name address phone email maps logo branding',
            open: () => openGarageSettings(context, GarageTab.business),
          ),
          (
            icon: LucideIcons.receiptText,
            title: 'Billing Entities',
            desc: 'GST and non-GST businesses you bill from',
            meta:
                '${entities.length} ${entities.length == 1 ? 'entity' : 'entities'} · '
                '${entities.map((e) => e.gst ? 'GST' : 'No GST').join(' + ')}',
            keywords: 'gst gstin pan bank upi invoice prefix ledger tax',
            open: () => openGarageSettings(context, GarageTab.entities),
          ),
          (
            icon: LucideIcons.wrench,
            title: 'Services & Pricing',
            desc: 'Labour rates, GST and the entity each is billed from',
            meta: '$services active ${services == 1 ? 'service' : 'services'}',
            keywords: 'labour rate price catalogue sac',
            open: () => _push(const ServicesScreen(pushed: true)),
          ),
          (
            icon: LucideIcons.car,
            title: 'Vehicle Types',
            desc: 'Body types you service',
            meta: '${vehicleTypesOf(biz).length} types',
            keywords: 'sedan suv hatchback',
            open: () => openGarageSettings(context, GarageTab.vehicles),
          ),
          (
            icon: LucideIcons.clock,
            title: 'Working Hours',
            desc: 'When customers can drop off and collect',
            meta: hoursSummary(hoursOf(biz)),
            keywords: 'timings open closed holidays',
            open: () => openGarageSettings(context, GarageTab.hours),
          ),
        ],
      ),
      (
        'Team & Access',
        'Who works here and what they can do',
        [
          (
            icon: LucideIcons.users,
            title: 'Staff & Roles',
            desc: 'Mechanics, advisors, managers and their access',
            meta: '${staff.where((s) => s.active).length} active staff',
            keywords: 'users team mechanic advisor manager permissions invite',
            open: () => _push(const StaffScreen(pushed: true)),
          ),
          (
            icon: LucideIcons.shieldCheck,
            title: 'Security',
            desc: 'Sign-in codes, new-device alerts and signed-in devices',
            meta: 'OTP Sign-In · Devices',
            keywords: 'otp code sign in sessions devices login alerts',
            open: () => _push(const SecurityScreen()),
          ),
        ],
      ),
      (
        'More',
        "Help, and what's on the way",
        [
          (
            icon: LucideIcons.printer,
            title: 'Print Templates',
            desc: 'Job card, estimate, invoice, receipt, GRN and PO layouts',
            meta: null,
            keywords:
                'print pdf invoice estimate receipt grn purchase order layout template',
            open: () => _push(const PrintTemplatesScreen()),
          ),
          (
            icon: LucideIcons.bell,
            title: 'Notifications',
            desc: 'WhatsApp, SMS and email updates to customers',
            meta: null,
            keywords: 'sms whatsapp email reminders',
            open: null,
          ),
          (
            icon: LucideIcons.plug,
            title: 'Integrations',
            desc: 'Tally, payment gateways and parts suppliers',
            meta: null,
            keywords: 'tally razorpay api',
            open: null,
          ),
          (
            icon: LucideIcons.creditCard,
            title: 'Subscription',
            desc: 'Your plan and add-ons',
            meta: '${garageSubscription.plan} · Active',
            keywords: 'plan billing addon premium upgrade',
            open: () => _push(const GarageSubscriptionScreen()),
          ),
          (
            icon: LucideIcons.headphones,
            title: 'Help & Support',
            desc: 'Guides and talking to our team',
            meta: 'FAQs · Contact support',
            keywords: 'help contact faq support',
            open: () => _push(const HelpScreen(pushed: true)),
          ),
        ],
      ),
    ];

    final q = _query.trim().toLowerCase();
    final shown = [
      for (final (t, sub, items) in groups)
        (
          t,
          sub,
          [
            for (final i in items)
              if (q.isEmpty ||
                  '${i.title} ${i.desc} ${i.keywords}'.toLowerCase().contains(
                    q,
                  ))
                i,
          ],
        ),
    ].where((g) => g.$3.isNotEmpty).toList();

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Settings',
            subtitle: 'Set up your garage, billing and team',
            showBack: widget.pushed,
          ),
          Expanded(
            child: AppRefresh(
              onRefresh: mockRefresh,
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  16,
                  14,
                  16,
                  32 +
                      (widget.pushed
                          ? MediaQuery.paddingOf(context).bottom
                          : 0),
                ),
                children: [
                  AppSearchField(
                    hint: 'Search settings',
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  if (q.isEmpty) ...[
                    const SizedBox(height: 16),
                    _Banner(
                      name: '${garage['name'] ?? ''}',
                      logo: '${garage['logo'] ?? ''}',
                      line:
                          '$city · ${entities.length} billing '
                          '${entities.length == 1 ? 'entity' : 'entities'}',
                      onEdit: () =>
                          openGarageSettings(context, GarageTab.business),
                      onProfile: owner == null
                          ? null
                          : () => openStaffProfile(context, owner.id),
                    ),
                  ],
                  for (final (title, sub, items) in shown) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            title,
                            style: AppText.base.copyWith(
                              color: Tone.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.xs.copyWith(color: Tone.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (final (i, it) in items.indexed) ...[
                      if (i > 0) const SizedBox(height: 10),
                      _SettingCard(item: it),
                    ],
                  ],
                  if (shown.isEmpty) ...[
                    const SizedBox(height: 18),
                    SectionCard(
                      child: Column(
                        children: [
                          Text(
                            'No settings match "${_query.trim()}"',
                            style: AppText.sm.copyWith(
                              color: Tone.ink,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Try GST, hours, staff or devices',
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return widget.pushed ? Scaffold(body: body) : body;
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.name,
    required this.logo,
    required this.line,
    required this.onEdit,
    required this.onProfile,
  });

  final String name;
  final String logo;
  final String line;
  final VoidCallback onEdit;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) {
    final hasLogo = logo.isNotEmpty && File(logo).existsSync();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: raisedSurface(radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 76,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color(0xFF1B2559),
                  Color(0xFF3244F9),
                  Color(0xFF6B78FF),
                ],
                stops: [0, 0.6, 1],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Transform.translate(
                      offset: const Offset(0, -36),
                      child: Container(
                        width: 76,
                        height: 76,
                        alignment: Alignment.center,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD0DDE8),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                        child: hasLogo
                            ? Image.file(File(logo), fit: BoxFit.cover)
                            : Text(
                                garageInitials(name),
                                style: AppText.xl.copyWith(
                                  fontSize: 24,
                                  color: const Color(0xFF1B2559),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  name,
                                  style: AppText.lg.copyWith(
                                    color: Tone.ink,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Pill(
                                  'Owner',
                                  fg: Tone.body,
                                  bg: Tone.wash,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              line,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.xs.copyWith(color: Tone.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                Transform.translate(
                  offset: const Offset(0, -20),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onEdit,
                          icon: const Icon(LucideIcons.pencil, size: 16),
                          label: const Text('Edit Profile'),
                        ),
                      ),
                      if (onProfile != null) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: onProfile,
                            icon: const Icon(LucideIcons.user, size: 16),
                            label: const Text('My Profile'),
                          ),
                        ),
                      ],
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

class _SettingCard extends StatelessWidget {
  const _SettingCard({required this.item});

  final _Item item;

  @override
  Widget build(BuildContext context) {
    final it = item;
    final soon = it.open == null;
    return DecoratedBox(
      decoration: soon
          ? BoxDecoration(
              color: Tone.wash,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Tone.hairline),
            )
          : surface(radius: 16),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: it.open,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: soon ? Colors.transparent : Tone.wash,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Tone.hairline),
                  ),
                  child: Icon(
                    it.icon,
                    size: 20,
                    color: soon ? Tone.faint : Tone.navy,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        it.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sm.copyWith(
                          color: soon ? Tone.muted : Tone.ink,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        it.desc,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                      if (it.meta != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          it.meta!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xs.copyWith(
                            color: const Color(0xFF3244F9),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (soon)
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
