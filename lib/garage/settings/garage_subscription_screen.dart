import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';
import 'settings_api.dart' show subscriptionProvider;

/// The garage's GarageRunner plan (the dashboard's `src/data/subscription.ts`):
/// sample data until billing is wired up; buying add-ons is Coming Soon.
typedef PlanFeature = ({String label, String value});

class PlanAddon {
  const PlanAddon({
    required this.id,
    required this.name,
    required this.description,
    required this.cost,
    required this.cycle,
    required this.type,
    required this.icon,
    this.features = const [],
  });

  final String id;
  final String name;
  final String description;
  final int cost;
  final String cycle;

  /// A short tag: SEATS, PRINT, MESSAGING.
  final String type;
  final IconData icon;
  final List<PlanFeature> features;
}

class GarageSubscription {
  const GarageSubscription({
    required this.plan,
    required this.cost,
    required this.cycle,
    required this.active,
    required this.start,
    required this.expiry,
    required this.features,
    required this.addons,
  });

  final String plan;
  final int cost;
  final String cycle;
  final bool active;
  final DateTime start;
  final DateTime expiry;
  final List<PlanFeature> features;
  final List<PlanAddon> addons;

  int get daysLeft => expiry.difference(DateTime.now()).inHours ~/ 24;
}

/// The icon for an add-on's tag (SEATS, PRINT, MESSAGING).
IconData addonIcon(String type) => switch (type) {
  'SEATS' => LucideIcons.users,
  'PRINT' => LucideIcons.printer,
  'MESSAGING' => LucideIcons.messageCircle,
  _ => LucideIcons.package,
};

GarageSubscription get garageSubscription {
  final now = DateTime.now();
  return GarageSubscription(
    plan: 'Growth Plan',
    cost: 2999,
    cycle: '/ month',
    active: true,
    start: DateTime(now.year, now.month - 3, 12),
    expiry: DateTime(now.year, now.month + 9, 12),
    features: const [
      (label: 'Billing entities', value: '2'),
      (label: 'Staff logins', value: '10'),
      (label: 'Job cards and invoices', value: 'Unlimited'),
      (label: 'Inventory, purchase orders and GRN', value: 'Yes'),
      (label: 'GST invoicing', value: 'Yes'),
      (label: 'Reports', value: 'Yes'),
      (label: 'SMS credits', value: '500 / month'),
      (label: 'Print layouts', value: 'Classic'),
    ],
    addons: const [
      PlanAddon(
        id: 'seats',
        name: 'Extra Staff Seats',
        description: '5 more staff logins for your workshop.',
        cost: 499,
        cycle: '/ month',
        type: 'SEATS',
        icon: LucideIcons.users,
        features: [(label: 'Staff logins', value: '+5')],
      ),
    ],
  );
}

/// Add-ons the garage can buy.
const moreAddons = [
  PlanAddon(
    id: 'print',
    name: 'Premium Print Templates',
    description:
        'Modern, Minimal, Bold, Compact and Elegant layouts for every document.',
    cost: 199,
    cycle: '/ month',
    type: 'PRINT',
    icon: LucideIcons.crown,
    features: [
      (label: 'Layouts per document', value: '+5'),
      (
        label: 'Documents',
        value: 'Job card, estimate, invoice, receipt, GRN, PO',
      ),
      (label: 'New layouts as we add them', value: 'Yes'),
    ],
  ),
  PlanAddon(
    id: 'whatsapp',
    name: 'WhatsApp Updates',
    description:
        'Job card, estimate and invoice messages to customers on WhatsApp.',
    cost: 299,
    cycle: '/ month',
    type: 'MESSAGING',
    icon: LucideIcons.messageCircle,
    features: [
      (label: 'WhatsApp messages', value: '1,000 / month'),
      (label: 'Ready-made message templates', value: 'Yes'),
    ],
  ),
];

final _inr = NumberFormat.decimalPattern('en_IN');
final _day = DateFormat('dd MMM yyyy');

/// Settings > Subscription (the dashboard's `/settings/subscription`): the
/// current plan on a navy card, what it includes, the add-ons it has, and
/// the add-ons the garage can buy (Coming Soon).
class GarageSubscriptionScreen extends ConsumerWidget {
  const GarageSubscriptionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sub = ref.watch(subscriptionProvider);
    return Scaffold(
      backgroundColor: Tone.canvas,
      body: Column(
        children: [
          const PageHeader(
            showBack: true,
            title: 'Subscription',
            subtitle: 'Your plan and add-ons',
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                _PlanHero(sub: sub),
                const SizedBox(height: 16),
                FormCard(
                  title: "What's Included",
                  icon: LucideIcons.listChecks,
                  children: [
                    for (final (i, f) in sub.features.indexed) ...[
                      if (i > 0) const Divider(height: 1, color: Tone.hairline),
                      _FeatureRow(f),
                    ],
                  ],
                ),
                FormCard(
                  title: 'Active Add-ons',
                  icon: LucideIcons.puzzle,
                  trailing: Text(
                    '${sub.addons.length}',
                    style: AppText.xs.copyWith(
                      color: Tone.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  children: [
                    if (sub.addons.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'No add-ons on this plan.',
                          textAlign: TextAlign.center,
                          style: AppText.sm.copyWith(color: Tone.muted),
                        ),
                      ),
                    for (final (i, a) in sub.addons.indexed) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _AddonCard(addon: a),
                    ],
                  ],
                ),
                FormCard(
                  title: 'More Add-ons',
                  icon: LucideIcons.sparkles,
                  children: [
                    Text(
                      'Buying add-ons is coming soon.',
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                    for (final a in moreAddons) ...[
                      const SizedBox(height: 12),
                      _AddonCard(addon: a, buy: true),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanHero extends StatelessWidget {
  const _PlanHero({required this.sub});

  final GarageSubscription sub;

  @override
  Widget build(BuildContext context) {
    final days = sub.daysLeft;
    final white60 = Colors.white.withValues(alpha: 0.6);
    Widget meta(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.xs.copyWith(color: white60)),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppText.sm.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: Tone.navyGradient,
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'CURRENT SUBSCRIPTION',
                  style: AppText.xs.copyWith(
                    color: white60,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (sub.active ? Tone.positive : Tone.negative)
                      .withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  sub.active ? 'Active' : 'Expired',
                  style: AppText.xs.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            sub.plan,
            style: AppText.xxl.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '₹${_inr.format(sub.cost)}',
                  style: AppText.xl.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontFeatures: tabular,
                  ),
                ),
                TextSpan(
                  text: ' ${sub.cycle}',
                  style: AppText.sm.copyWith(color: white60),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Row(
              children: [
                meta('Start Date', _day.format(sub.start)),
                meta('Expiry Date', _day.format(sub.expiry)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(LucideIcons.clock, size: 13, color: white60),
              const SizedBox(width: 6),
              Text(
                days < 0
                    ? 'Expired ${-days} days ago'
                    : days == 0
                    ? 'Expires today'
                    : '$days days left',
                style: AppText.xs.copyWith(color: white60),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow(this.feature);

  final PlanFeature feature;

  @override
  Widget build(BuildContext context) {
    final yes = feature.value.toLowerCase() == 'yes';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          const Icon(LucideIcons.circleCheck, size: 16, color: Tone.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              feature.label,
              style: AppText.sm.copyWith(color: Tone.body),
            ),
          ),
          if (!yes) ...[
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                feature.value,
                textAlign: TextAlign.right,
                style: AppText.sm.copyWith(
                  color: Tone.ink,
                  fontWeight: FontWeight.w600,
                  fontFeatures: tabular,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// An add-on: icon, name, description and price, its type, and its details
/// on demand; ones to buy get Add (Coming Soon).
class _AddonCard extends StatefulWidget {
  const _AddonCard({required this.addon, this.buy = false});

  final PlanAddon addon;
  final bool buy;

  @override
  State<_AddonCard> createState() => _AddonCardState();
}

class _AddonCardState extends State<_AddonCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.addon;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: raisedSurface(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Tone.wash,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Tone.hairline),
                ),
                child: Icon(a.icon, size: 18, color: Tone.navy),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.name,
                      style: AppText.sm.copyWith(
                        color: Tone.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      a.description,
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${_inr.format(a.cost)}',
                    style: AppText.sm.copyWith(
                      color: Tone.ink,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabular,
                    ),
                  ),
                  Text(a.cycle, style: AppText.xs.copyWith(color: Tone.muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Tone.navy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    a.type,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(
                      color: Tone.navy,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Spacer(),
              if (a.features.isNotEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _open = !_open),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Text(
                          _open ? 'Hide details' : 'Show details',
                          style: AppText.xs.copyWith(
                            color: Tone.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _open
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 14,
                          color: Tone.accent,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      children: [
                        for (final (i, f) in a.features.indexed) ...[
                          if (i > 0)
                            const Divider(height: 1, color: Tone.hairline),
                          _FeatureRow(f),
                        ],
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          if (widget.buy) ...[
            const SizedBox(height: 12),
            const AppButton.positive(
              label: 'Add (Coming Soon)',
              expand: true,
              onPressed: null,
            ),
          ],
        ],
      ),
    );
  }
}
