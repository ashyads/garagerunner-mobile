import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_refresh.dart';
import '../clients/clients_store.dart' show draftStore;
import 'settings_store.dart';
import 'settings_widgets.dart';

final _inr = NumberFormat.decimalPattern('en_IN');

/// Subscription (`/pr/settings/subscription`): current plan, what it
/// includes and the active add-ons.
class SubscriptionScreen extends ConsumerWidget {
  const SubscriptionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sub = ref.watch(settingsStore.select((s) => s.subscription));
    return SettingsPage(
      title: 'Subscription',
      body: AppRefresh(
        onRefresh: mockRefresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _PlanHero(sub: sub),
            const SizedBox(height: 20),
            const SectionLabel("What's included"),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: surface(radius: 16),
              child: Column(
                children: [
                  for (final (i, f) in sub.features.indexed) ...[
                    if (i > 0) const Divider(height: 1, color: Tone.hairline),
                    _FeatureRow(feature: f),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            SectionLabel(
              'Active Add-ons',
              trailing: Text(
                '${sub.addons.length}',
                style: AppText.xs.copyWith(
                  color: Tone.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (sub.addons.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: surface(radius: 16),
                child: Text(
                  'No add-ons on this plan.',
                  textAlign: TextAlign.center,
                  style: AppText.sm.copyWith(color: Tone.muted),
                ),
              ),
            for (final a in sub.addons) ...[
              _AddonCard(addon: a),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanHero extends StatelessWidget {
  const _PlanHero({required this.sub});

  final Subscription sub;

  @override
  Widget build(BuildContext context) {
    final active = sub.status.toUpperCase() == 'ACTIVE';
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
                  color: (active ? Tone.positive : Tone.negative).withValues(
                    alpha: 0.22,
                  ),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  active ? 'Active' : sub.status,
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
                meta('Start Date', fmtDay(sub.start)),
                meta('Expiry Date', fmtDay(sub.expiry)),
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
  const _FeatureRow({required this.feature});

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
          if (!yes)
            Text(
              feature.value,
              style: AppText.sm.copyWith(
                color: Tone.ink,
                fontWeight: FontWeight.w600,
                fontFeatures: tabular,
              ),
            ),
        ],
      ),
    );
  }
}

class _AddonCard extends ConsumerWidget {
  const _AddonCard({required this.addon});

  final Addon addon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = addon;
    const key = 'subscription-addons';
    final open = ref.watch(
      draftStore(key).select((d) => d['open-${a.id}'] == true),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: surface(radius: 16),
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
                child: const Icon(
                  LucideIcons.puzzle,
                  size: 18,
                  color: Tone.navy,
                ),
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
              StatusPill(a.type, color: Tone.navy),
              const Spacer(),
              if (a.features.isNotEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => ref
                      .read(draftStore(key).notifier)
                      .set('open-${a.id}', !open),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Text(
                          open ? 'Hide details' : 'Show details',
                          style: AppText.xs.copyWith(
                            color: Tone.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          open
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
            child: open
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      children: [
                        for (final f in a.features) _FeatureRow(feature: f),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
