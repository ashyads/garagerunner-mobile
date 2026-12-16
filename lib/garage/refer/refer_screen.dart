import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/documents/pdf_store.dart' show pdfToolsProvider;
import '../data/garage_data.dart';
import '../settings/business_data.dart' show garageProfileProvider;

/// Refer & Earn (the dashboard's `/refer`): invite other garage owners with
/// a personal link; both sides get free days when they go live. Shows the
/// link and code with WhatsApp, SMS and email, your numbers, how it works,
/// the milestone rewards, what your friend gets, the ready message, your
/// referrals and questions.

typedef Referral = ({
  int id,
  String garage,
  String owner,
  String city,
  String phone,
  String status,
  String invitedOn,
});

typedef Milestone = ({int at, String title, String detail});

final referralsProvider =
    Provider<
      ({int rewardDays, List<Milestone> milestones, List<Referral> list})
    >((ref) {
      final raw = ref.watch(garageDataProvider).raw['referrals'] as Map? ?? {};
      return (
        rewardDays: (raw['REWARD_DAYS'] as num?)?.toInt() ?? 15,
        milestones: [
          for (final m in raw['MILESTONES'] as List? ?? const [])
            (
              at: ((m as Map)['at'] as num).toInt(),
              title: '${m['title']}',
              detail: '${m['detail']}',
            ),
        ],
        list: [
          for (final r in raw['REFERRALS'] as List? ?? const [])
            (
              id: ((r as Map)['id'] as num).toInt(),
              garage: '${r['garage']}',
              owner: '${r['owner']}',
              city: '${r['city']}',
              phone: '${r['phone']}',
              status: '${r['status']}',
              invitedOn: '${r['invitedOn']}',
            ),
        ],
      );
    });

/// This garage's code, e.g. "AUTOPROCURE15".
String referralCode(String garage, int days) {
  final s = garage.replaceAll(RegExp('[^a-zA-Z0-9]'), '').toUpperCase();
  return '${s.length > 12 ? s.substring(0, 12) : s}$days';
}

String referralLink(String code) => 'https://garagerunner.com/join?ref=$code';

String shareMessage(String garage, String link, int days) =>
    'Hey! I run $garage on GarageRunner: Job Cards, Billing, GST, Inventory, '
    'Staff Management and WhatsApp updates to customers, all in one place. '
    'Sign up with my link and get $days days free on top of your trial: '
    '$link';

const _navy = Color(0xFF020A50);
const _blue = Color(0xFF3244F9);

String _statusLabel(String s) => s == 'Onboarded' ? 'Gone Live' : s;

(Color, Color) _statusStyle(String s) => switch (s) {
  'Onboarded' => (const Color(0xFFECFDF5), const Color(0xFF047857)),
  'Signed Up' => (const Color(0xFFFFFBEB), const Color(0xFFB45309)),
  _ => (const Color(0xFFF3F4F6), const Color(0xFF4B5563)),
};

class ReferScreen extends ConsumerStatefulWidget {
  const ReferScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<ReferScreen> createState() => _ReferState();
}

class _ReferState extends ConsumerState<ReferScreen> {
  bool _copied = false;
  String _tab = 'all';

  Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) toast(context, '$what copied');
  }

  Future<void> _open(String url) async {
    final ok = await ref.read(pdfToolsProvider).openLink(url);
    if (!ok && mounted) toast(context, "Couldn't open that app");
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(referralsProvider);
    final days = data.rewardDays;
    final garage = ref.watch(garageProfileProvider).name;
    final code = referralCode(garage, days);
    final link = referralLink(code);
    final message = shareMessage(garage, link, days);
    final list = data.list;
    final onboarded = list.where((r) => r.status == 'Onboarded').length;
    final signedUp = list.where((r) => r.status != 'Invited').length;
    final next = data.milestones.where((m) => m.at > onboarded).firstOrNull;
    final prevAt =
        data.milestones.reversed
            .where((m) => m.at <= onboarded)
            .firstOrNull
            ?.at ??
        0;
    final progress = next == null
        ? 1.0
        : (onboarded - prevAt) / (next.at - prevAt);
    final shown = _tab == 'all'
        ? list
        : list.where((r) => r.status == _tab).toList();
    const gap = SizedBox(height: 16);

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(title: 'Refer & Earn', showBack: widget.pushed),
          Expanded(
            child: AppRefresh(
              onRefresh: mockRefresh,
              child: ListView(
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
                  _hero(days, link, code, message),
                  gap,
                  _numbers(list.length, signedUp, onboarded, onboarded * days),
                  gap,
                  _howItWorks(days),
                  gap,
                  _rewards(data.milestones, onboarded, next, progress),
                  gap,
                  _friendGets(days),
                  gap,
                  _message(message),
                  gap,
                  _referrals(shown, days, link),
                  gap,
                  _faq(days),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return widget.pushed ? Scaffold(body: body) : body;
  }

  Widget _hero(int days, String link, String code, String message) {
    final shares = [
      (
        'WhatsApp',
        LucideIcons.messageCircle,
        const Color(0xFF25D366),
        () => _open('https://wa.me/?text=${Uri.encodeComponent(message)}'),
      ),
      (
        'SMS',
        LucideIcons.messageSquare,
        Colors.white.withValues(alpha: 0.15),
        () => _open('sms:?body=${Uri.encodeComponent(message)}'),
      ),
      (
        'Email',
        LucideIcons.mail,
        Colors.white.withValues(alpha: 0.15),
        () => _open(
          'mailto:?subject=${Uri.encodeComponent('Try GarageRunner: $days days free')}'
          '&body=${Uri.encodeComponent(message)}',
        ),
      ),
      (
        'More',
        LucideIcons.share2,
        Colors.white.withValues(alpha: 0.15),
        () => _copy(message, 'Message'),
      ),
    ];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _navy,
        borderRadius: BorderRadius.circular(24),
        gradient: const RadialGradient(
          center: Alignment(-0.7, -0.6),
          radius: 1.4,
          colors: [Color(0xFF2A35B8), _navy, Color(0xFF063B4A)],
          stops: [0, 0.55, 1],
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.sparkles,
                  size: 14,
                  color: Color(0xFFFCD34D),
                ),
                const SizedBox(width: 6),
                Text(
                  'Refer & Earn',
                  style: AppText.xs.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Give $days days.',
            style: AppText.xl.copyWith(
              fontSize: 28,
              height: 1.15,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          ShaderMask(
            shaderCallback: (r) => const LinearGradient(
              colors: [Color(0xFFFDE68A), Color(0xFFFDE047), Color(0xFF6EE7B7)],
            ).createShader(r),
            child: Text(
              'Get $days days free.',
              style: AppText.xl.copyWith(
                fontSize: 28,
                height: 1.15,
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text:
                      'Know a garage owner still running on paper and '
                      'WhatsApp? Invite them to GarageRunner. When they go '
                      'live, you both get ',
                ),
                TextSpan(
                  text: '$days days free',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const TextSpan(text: '. No limit on how many you can earn.'),
              ],
            ),
            style: AppText.sm.copyWith(
              color: Colors.white.withValues(alpha: 0.75),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.link2,
                        size: 16,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          link.replaceFirst(RegExp(r'^https?://'), ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.sm.copyWith(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _copied
                          ? const Color(0xFF34D399)
                          : Colors.white,
                      foregroundColor: _copied
                          ? const Color(0xFF022C22)
                          : const Color(0xFF0A1597),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      await _copy(link, 'Link');
                      if (!mounted) return;
                      setState(() => _copied = true);
                      Future<void>.delayed(
                        const Duration(milliseconds: 1800),
                        () {
                          if (mounted) setState(() => _copied = false);
                        },
                      );
                    },
                    icon: Icon(
                      _copied ? LucideIcons.check : LucideIcons.copy,
                      size: 16,
                    ),
                    label: Text(_copied ? 'Copied' : 'Copy Link'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, icon, bg, onTap) in shares)
                Material(
                  color: bg,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 16, color: Colors.white),
                          const SizedBox(width: 8),
                          Text(
                            label,
                            style: AppText.sm.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Or share your code',
                style: AppText.xs.copyWith(
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
              InkWell(
                onTap: () => _copy(code, 'Code'),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        code,
                        style: AppText.sm.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1,
                          fontFamily: 'monospace',
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        LucideIcons.copy,
                        size: 12,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _numbers(int invited, int signedUp, int live, int daysEarned) {
    final tiles = [
      (
        'Friends Invited',
        invited,
        LucideIcons.send,
        const [Color(0xFF6366F1), Color(0xFF3B82F6)],
      ),
      (
        'Signed Up',
        signedUp,
        LucideIcons.userPlus,
        const [Color(0xFFF59E0B), Color(0xFFFB923C)],
      ),
      (
        'Gone Live',
        live,
        LucideIcons.rocket,
        const [Color(0xFF10B981), Color(0xFF2DD4BF)],
      ),
      (
        'Free Days Earned',
        daysEarned,
        LucideIcons.calendarPlus,
        const [Color(0xFF8B5CF6), Color(0xFFD946EF)],
      ),
    ];
    Widget tile((String, int, IconData, List<Color>) t) => Container(
      padding: const EdgeInsets.all(16),
      decoration: raisedSurface(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: t.$4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(t.$3, size: 20, color: Colors.white),
          ),
          const SizedBox(height: 12),
          Text(
            '${t.$2}',
            style: AppText.xl.copyWith(
              fontSize: 24,
              color: Tone.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            t.$1,
            style: AppText.xs.copyWith(
              color: Tone.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: tile(tiles[i])),
              const SizedBox(width: 12),
              Expanded(child: tile(tiles[i + 1])),
            ],
          ),
        ],
      ],
    );
  }

  Widget _howItWorks(int days) {
    final steps = [
      (
        LucideIcons.share2,
        'Share Your Link',
        'Send it on WhatsApp, SMS or email to garage owners you know.',
        const Color(0xFFEEF2FF),
        const Color(0xFF4F46E5),
      ),
      (
        LucideIcons.userPlus,
        'They Sign Up',
        'They get a $days-day bonus on top of the free trial when they use '
            'your link.',
        const Color(0xFFFFFBEB),
        const Color(0xFFD97706),
      ),
      (
        LucideIcons.gift,
        'You Both Get Rewarded',
        'Once their garage goes live, $days free days land on both your '
            'plans.',
        const Color(0xFFECFDF5),
        const Color(0xFF059669),
      ),
    ];
    return SectionCard(
      title: 'How It Works',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Three steps, and the free days are added on their own.',
            style: AppText.xs.copyWith(color: Tone.muted),
          ),
          const SizedBox(height: 16),
          for (final (i, (icon, title, text, bg, fg)) in steps.indexed) ...[
            if (i > 0) const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 60,
                  height: 60,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: bg, width: 4),
                        ),
                        child: Icon(icon, size: 24, color: fg),
                      ),
                      Positioned(
                        right: -2,
                        top: -6,
                        child: Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: _navy,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${i + 1}',
                            style: AppText.xs.copyWith(
                              fontSize: 11,
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppText.sm.copyWith(
                          color: Tone.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(text, style: AppText.sm.copyWith(color: Tone.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _rewards(
    List<Milestone> milestones,
    int onboarded,
    Milestone? next,
    double progress,
  ) {
    const icons = [
      LucideIcons.gift,
      LucideIcons.crown,
      LucideIcons.headphones,
      LucideIcons.trophy,
    ];
    return SectionCard(
      title: 'Rewards That Grow',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'The more garages you bring, the bigger it gets.',
            style: AppText.xs.copyWith(color: Tone.muted),
          ),
          if (next != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Pill(
                '${next.at - onboarded} more to ${next.title}',
                fg: _blue,
                bg: const Color(0xFFF3F4FF),
              ),
            ),
          ],
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 10,
              child: Stack(
                children: [
                  const Positioned.fill(child: ColoredBox(color: Tone.wash)),
                  FractionallySizedBox(
                    widthFactor: progress.clamp(0.06, 1),
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [_blue, Color(0xFF8B5CF6), Color(0xFF34D399)],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          for (final (i, m) in milestones.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            () {
              final done = onboarded >= m.at;
              final isNext = next?.at == m.at;
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: done
                      ? const Color(0x80ECFDF5)
                      : isNext
                      ? const Color(0xFFF5F6FF)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: done
                        ? const Color(0xFFD1FAE5)
                        : isNext
                        ? const Color(0x4D3244F9)
                        : Tone.hairline,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: done
                            ? const Color(0xFF10B981)
                            : isNext
                            ? _blue
                            : Tone.wash,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        done ? LucideIcons.check : icons[i % icons.length],
                        size: 20,
                        color: done || isNext ? Colors.white : Tone.faint,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.title,
                            style: AppText.sm.copyWith(
                              color: Tone.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            m.detail,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    done
                        ? const Pill(
                            'Unlocked',
                            fg: Color(0xFF047857),
                            bg: Color(0xFFD1FAE5),
                          )
                        : Pill(
                            '${m.at} ${m.at == 1 ? 'Garage' : 'Garages'}',
                            fg: Tone.body,
                            bg: Tone.wash,
                          ),
                  ],
                ),
              );
            }(),
          ],
        ],
      ),
    );
  }

  Widget _friendGets(int days) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF10B981), Color(0xFF0D9488)],
      ),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(LucideIcons.gift, size: 30, color: Colors.white),
        const SizedBox(height: 10),
        Text(
          'What Your Friend Gets',
          style: AppText.lg.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        for (final t in [
          '$days extra free days on top of the trial',
          'Free setup: we import their customers and price list',
          'A one-on-one onboarding call for their team',
          'WhatsApp job updates and GST bills from day one',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(LucideIcons.check, size: 16, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t,
                    style: AppText.sm.copyWith(
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _message(String message) => SectionCard(
    title: 'Message Ready To Send',
    icon: LucideIcons.wrench,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: const BoxDecoration(
            color: Color(0xFFE7FFDB),
            borderRadius: BorderRadius.only(
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
              topLeft: Radius.circular(4),
            ),
          ),
          child: Text(
            message,
            style: AppText.sm.copyWith(color: Tone.ink, height: 1.5),
          ),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => _copy(message, 'Message'),
          icon: const Icon(LucideIcons.copy, size: 16),
          label: const Text('Copy Message'),
        ),
      ],
    ),
  );

  Widget _referrals(List<Referral> shown, int days, String link) {
    final fmt = DateFormat('dd MMM yyyy');
    return SectionCard(
      title: 'Your Referrals',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "Garages you've invited and where they are.",
            style: AppText.xs.copyWith(color: Tone.muted),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in ['all', 'Invited', 'Signed Up', 'Onboarded'])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChipX(
                      label: t == 'all' ? 'All' : _statusLabel(t),
                      selected: _tab == t,
                      onTap: () => setState(() => _tab = t),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  const Icon(LucideIcons.users, size: 30, color: Tone.faint),
                  const SizedBox(height: 8),
                  Text(
                    'Nobody here yet',
                    style: AppText.sm.copyWith(
                      color: Tone.body,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    'Share your link to get the first one in.',
                    style: AppText.xs.copyWith(color: Tone.faint),
                  ),
                ],
              ),
            ),
          for (final (i, r) in shown.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Tone.hairline),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [_blue, Color(0xFF8B5CF6)],
                      ),
                    ),
                    child: Text(
                      r.garage
                          .split(' ')
                          .where((w) => w.isNotEmpty)
                          .take(2)
                          .map((w) => w[0])
                          .join(),
                      style: AppText.sm.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.garage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.sm.copyWith(
                            color: Tone.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${r.owner} · ${r.city} · invited '
                          '${fmt.format(DateTime.parse(r.invitedOn))}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xs.copyWith(color: Tone.muted),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Pill(
                              _statusLabel(r.status),
                              fg: _statusStyle(r.status).$2,
                              bg: _statusStyle(r.status).$1,
                            ),
                            const Spacer(),
                            if (r.status == 'Onboarded')
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.calendarPlus,
                                    size: 14,
                                    color: Color(0xFF059669),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '+$days days',
                                    style: AppText.sm.copyWith(
                                      color: const Color(0xFF059669),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              )
                            else
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () => _open(
                                  'https://wa.me/91${r.phone}?text='
                                  '${Uri.encodeComponent('Hi ${r.owner.split(' ').first}, just checking if you got a chance to try GarageRunner? $link')}',
                                ),
                                icon: const Icon(
                                  LucideIcons.messageCircle,
                                  size: 14,
                                ),
                                label: const Text('Remind'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _faq(int days) {
    final qs = [
      (
        'When does a garage count as gone live?',
        'When they finish setup and bill their first job card on '
            "GarageRunner. Signing up alone doesn't count, so the reward goes "
            'to garages that actually use it.',
      ),
      (
        'When do I get my free days?',
        'Within a day of your friend going live. $days days are added to the '
            "end of your current plan, and you'll see them in Settings.",
      ),
      (
        'Is there a limit?',
        'No. Every garage you bring in adds another $days days, and the '
            'milestone rewards come on top.',
      ),
      (
        'Who can I refer?',
        "Any workshop, service centre or detailing studio that isn't on "
            "GarageRunner yet. Branches of your own garage don't count.",
      ),
    ];
    return SectionCard(
      title: 'Questions',
      child: Column(
        children: [
          for (final (i, (q, a)) in qs.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Tone.hairline),
            Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 12),
                expandedAlignment: Alignment.centerLeft,
                title: Text(
                  q,
                  style: AppText.sm.copyWith(
                    color: Tone.ink,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                children: [
                  Text(
                    a,
                    style: AppText.sm.copyWith(color: Tone.muted, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
