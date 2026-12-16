import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';

/// Help & Support (the dashboard's `/help`): search, quick actions, then
/// help articles by category with the FAQs, or Contact Support with the
/// ways to reach the team and a message form. Articles, chat, calls and
/// sending aren't connected yet, on the web either, so those say so.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  State<HelpScreen> createState() => _HelpState();
}

typedef _Article = ({String title, String readTime, bool popular});

const _categories = [
  ('getting-started', 'Getting Started', LucideIcons.book),
  ('features', 'Features', LucideIcons.star),
  ('troubleshooting', 'Troubleshooting', LucideIcons.circleAlert),
  ('contact', 'Contact Support', LucideIcons.messageCircle),
];

const _articles = <String, List<_Article>>{
  'getting-started': [
    (title: 'Setting Up Your Garage Profile', readTime: '3 min', popular: true),
    (title: 'Adding Your First Customer', readTime: '2 min', popular: false),
    (title: 'Creating Job Cards', readTime: '5 min', popular: true),
    (title: 'Managing Inventory', readTime: '4 min', popular: false),
    (title: 'Setting Up Billing', readTime: '6 min', popular: false),
  ],
  'features': [
    (title: 'Service scheduling', readTime: '3 min', popular: false),
    (title: 'Customer communication', readTime: '4 min', popular: true),
    (title: 'Reports and analytics', readTime: '5 min', popular: false),
    (title: 'Mobile app features', readTime: '3 min', popular: true),
    (title: 'Staff management', readTime: '4 min', popular: false),
  ],
  'troubleshooting': [
    (title: "Can't log in to your account", readTime: '2 min', popular: true),
    (title: 'Payment processing issues', readTime: '3 min', popular: false),
    (title: 'Sync problems with mobile app', readTime: '4 min', popular: true),
    (title: 'Printing issues', readTime: '2 min', popular: false),
    (title: 'Data backup and restore', readTime: '5 min', popular: false),
  ],
};

const _quickActions = [
  ('Video Tutorials', 'Watch step-by-step guides', LucideIcons.video),
  ('Live Chat', 'Chat with our support team', LucideIcons.messageCircle),
  ('Schedule Call', 'Book a support call with expert', LucideIcons.phone),
  ('Email Support', 'Send us your detailed query', LucideIcons.mail),
];

const _faqs = [
  (
    'How do I reset my password?',
    'Go to Settings > Security and tap Change Password. The app signs you '
        'in with a code sent to your mobile, so it needs no password. Forgot '
        'your dashboard password? Ask your garage owner to reset it: in Staff '
        'Management, Reset Password sends you a link by SMS.',
  ),
  (
    'Can I import existing customer data?',
    'Parts and products can be imported from a CSV file: go to Inventory '
        "and tap Import. Customer import isn't available yet, but our team "
        'imports your customers for you during setup.',
  ),
  (
    'How does billing work?',
    'We offer monthly and annual subscription plans. Billing is processed '
        'automatically at the start of each billing cycle.',
  ),
  (
    'Is my data secure?',
    'Absolutely! We use industry-standard encryption, regular backups, and '
        'comply with data protection regulations.',
  ),
  (
    'Can I customize invoices?',
    'Your logo and garage details come from Settings > Business Profile. '
        "Each billing entity's name, GSTIN, bank details and invoice number "
        'prefix are set in Settings > Billing Entities. Custom invoice '
        'layouts are coming soon.',
  ),
];

class _HelpState extends State<HelpScreen> {
  String _query = '';
  String _category = 'getting-started';

  void _soon(String what) => toast(context, '$what is coming soon');

  final _scroll = ScrollController();
  final _topKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Picking a category while scrolled down (say, in the FAQs) takes you to
  /// the top of that category, just under the pinned strip.
  void _pick(String id) {
    setState(() => _category = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final top = _topKey.currentContext?.size?.height;
      if (top == null || !_scroll.hasClients) return;
      // The strip pins once the search and quick actions have scrolled away.
      final pinsAt = 14 + top;
      if (_scroll.offset <= pinsAt) return;
      _scroll.animateTo(
        pinsAt.clamp(0, _scroll.position.maxScrollExtent),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final searching = q.isNotEmpty;
    // Searching looks through every category's articles and the FAQs.
    final articles = searching
        ? [
            for (final list in _articles.values)
              for (final a in list)
                if (a.title.toLowerCase().contains(q)) a,
          ]
        : _articles[_category] ?? const <_Article>[];
    final faqs = [
      for (final f in _faqs)
        if (!searching || '${f.$1} ${f.$2}'.toLowerCase().contains(q)) f,
    ];
    const gap = SizedBox(height: 16);

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Help & Support',
            subtitle: 'Find answers, tutorials, and get help when you need it',
            showBack: widget.pushed,
          ),
          Expanded(
            child: AppRefresh(
              onRefresh: mockRefresh,
              child: CustomScrollView(
                controller: _scroll,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        key: _topKey,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppSearchField(
                            hint:
                                'Search for help articles, tutorials, and more...',
                            onChanged: (v) => setState(() => _query = v),
                          ),
                          gap,
                          if (!searching) _quick(),
                        ],
                      ),
                    ),
                  ),
                  // The categories stay pinned under the header once they
                  // reach the top, so they're one tap away further down.
                  if (!searching)
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _CategoryBar(
                        selected: _category,
                        onSelect: _pick,
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      searching ? 0 : 4,
                      16,
                      32 +
                          (widget.pushed
                              ? MediaQuery.paddingOf(context).bottom
                              : 0),
                    ),
                    sliver: SliverList.list(
                      children: [
                        if (!searching && _category == 'contact')
                          ..._contact()
                        else ...[
                          SectionCard(
                            title: searching
                                ? 'Articles'
                                : _categories
                                      .firstWhere((c) => c.$1 == _category)
                                      .$2,
                            child: articles.isEmpty
                                ? EmptyNote(
                                    icon: LucideIcons.fileText,
                                    text:
                                        'No articles match "${_query.trim()}"',
                                  )
                                : Column(
                                    children: [
                                      for (final (i, a)
                                          in articles.indexed) ...[
                                        if (i > 0) const SizedBox(height: 10),
                                        _articleRow(a),
                                      ],
                                    ],
                                  ),
                          ),
                          gap,
                          SectionCard(
                            title: 'Frequently Asked Questions',
                            child: faqs.isEmpty
                                ? EmptyNote(
                                    icon: LucideIcons.circleHelp,
                                    text:
                                        'No questions match "${_query.trim()}"',
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (final (i, (question, answer))
                                          in faqs.indexed) ...[
                                        if (i > 0)
                                          const Divider(
                                            height: 28,
                                            color: Tone.hairline,
                                          ),
                                        Text(
                                          question,
                                          style: AppText.sm.copyWith(
                                            color: Tone.ink,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          answer,
                                          style: AppText.sm.copyWith(
                                            color: Tone.muted,
                                            height: 1.45,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                          ),
                        ],
                      ],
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

  Widget _quick() {
    Widget card((String, String, IconData) a) => Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Tone.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _soon(a.$1),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(a.$3, size: 28, color: const Color(0xFF3244F9)),
              const SizedBox(height: 10),
              Text(
                a.$1,
                style: AppText.sm.copyWith(
                  color: Tone.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                a.$2,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      children: [
        for (var i = 0; i < _quickActions.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: card(_quickActions[i])),
                const SizedBox(width: 12),
                Expanded(child: card(_quickActions[i + 1])),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _articleRow(_Article a) => Material(
    color: Tone.wash,
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _soon('This article'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(LucideIcons.fileText, size: 20, color: Tone.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.title,
                    style: AppText.sm.copyWith(
                      color: Tone.ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.clock,
                        size: 12,
                        color: Tone.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        a.readTime,
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                      if (a.popular) ...[
                        const SizedBox(width: 10),
                        const Pill(
                          'Popular',
                          fg: Color(0xFFC2410C),
                          bg: Color(0xFFFFEDD5),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const Icon(LucideIcons.chevronRight, size: 16, color: Tone.muted),
          ],
        ),
      ),
    ),
  );

  List<Widget> _contact() {
    final ways = [
      (
        LucideIcons.phone,
        'Phone Support',
        '+91 94582 01982',
        'Mon-Fri, 9AM-6PM',
      ),
      (
        LucideIcons.mail,
        'Email Support',
        'hello@garagerunner.com',
        'Response within 24 hours',
      ),
      (
        LucideIcons.messageCircle,
        'Live Chat',
        'Chat with our team',
        'Available 24/7',
      ),
      (
        LucideIcons.video,
        'Schedule Call',
        'Book a video call',
        'Expert consultation',
      ),
      (LucideIcons.mapPin, 'Office', 'Jaipur, Rajasthan', 'India'),
    ];
    return [
      SectionCard(
        child: Column(
          children: [
            const Icon(
              LucideIcons.messageCircle,
              size: 56,
              color: Color(0xFF3244F9),
            ),
            const SizedBox(height: 12),
            Text(
              'How can we help you?',
              style: AppText.lg.copyWith(
                color: Tone.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Our support team is here to assist you with any questions or '
              'issues.',
              textAlign: TextAlign.center,
              style: AppText.sm.copyWith(color: Tone.muted),
            ),
            const SizedBox(height: 16),
            for (final (i, (icon, title, line, note)) in ways.indexed) ...[
              if (i > 0) const SizedBox(height: 10),
              Material(
                color: Tone.wash,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: title == 'Office' ? null : () => _soon(title),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(icon, size: 24, color: const Color(0xFF3244F9)),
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
                              Text(
                                line,
                                style: AppText.sm.copyWith(color: Tone.muted),
                              ),
                              Text(
                                note,
                                style: AppText.xs.copyWith(color: Tone.muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      FormCard(
        title: 'Send us a message',
        icon: LucideIcons.send,
        children: [
          const AppInput(label: 'Name', hint: 'Your name'),
          const SizedBox(height: 14),
          const AppInput(
            label: 'Email',
            hint: 'your@email.com',
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 14),
          const AppInput(label: 'Subject', hint: 'How can we help?'),
          const SizedBox(height: 14),
          const AppInput(
            label: 'Message',
            hint: 'Describe your issue or question...',
            maxLines: 4,
          ),
          const SizedBox(height: 16),
          AppButton.positive(
            label: 'Send Message',
            icon: LucideIcons.send,
            expand: true,
            onPressed: () => _soon('Sending messages'),
          ),
        ],
      ),
    ];
  }
}

/// The category chips, pinned below the header while the page scrolls.
class _CategoryBar extends SliverPersistentHeaderDelegate {
  const _CategoryBar({required this.selected, required this.onSelect});

  final String selected;
  final ValueChanged<String> onSelect;

  static const _height = 64.0;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: Tone.canvas,
          boxShadow: overlaps
              ? const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              for (final (id, label, icon) in _categories)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChipX(
                    label: label,
                    icon: icon,
                    selected: selected == id,
                    onTap: () => onSelect(id),
                  ),
                ),
            ],
          ),
        ),
      );

  @override
  bool shouldRebuild(_CategoryBar old) => old.selected != selected;
}
