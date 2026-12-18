import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';

/// Help & Support (the dashboard's `/help`): a navy card with the search,
/// ways to reach us, then help articles by category with the FAQs, or
/// Contact Support with our details and a message form (Send pinned at the
/// bottom). Articles, chat and sending aren't connected yet, on the web
/// either, so those say so; Call and Email copy the number and address.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  State<HelpScreen> createState() => _HelpState();
}

typedef _Article = ({String title, String readTime, bool popular});

const _phone = '+91 94582 01982';
const _supportEmail = 'hello@garagerunner.com';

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
    (title: 'Service Scheduling', readTime: '3 min', popular: false),
    (title: 'Customer Communication', readTime: '4 min', popular: true),
    (title: 'Reports and Analytics', readTime: '5 min', popular: false),
    (title: 'Print Templates', readTime: '3 min', popular: true),
    (title: 'Staff Management', readTime: '4 min', popular: false),
  ],
  'troubleshooting': [
    (title: "Can't Sign In to Your Account", readTime: '2 min', popular: true),
    (title: 'Payment Recording Issues', readTime: '3 min', popular: false),
    (
      title: 'Sync Problems with the Mobile App',
      readTime: '4 min',
      popular: true,
    ),
    (title: 'Printing Issues', readTime: '2 min', popular: false),
    (title: 'Data Backup and Restore', readTime: '5 min', popular: false),
  ],
};

const _faqs = [
  (
    'How do I sign in?',
    "Enter your mobile number or email and we'll send you a 4-digit code. "
        "Type it in and you're in. There are no passwords to remember or "
        'reset. Staff sign in the same way, with the mobile number or email '
        'the owner added them with.',
  ),
  (
    'Can I import existing customer data?',
    'Parts and products can be imported from a CSV file: go to Inventory '
        "and tap Import. Customer import isn't available yet, but our team "
        'imports your customers for you during setup.',
  ),
  (
    'How does billing work?',
    "You're on a monthly or yearly plan, billed at the start of each cycle. "
        'See your plan, what it includes and its add-ons in Settings > '
        'Subscription.',
  ),
  (
    'Is my data secure?',
    'Yes. Your data is encrypted, backed up regularly, and only people you '
        'add to your workshop can sign in to it.',
  ),
  (
    'Can I customise invoices?',
    'Yes. Your logo and garage details come from Settings > Business '
        "Profile, and each billing entity's GSTIN, bank details and number "
        "prefix from Settings > Billing Entities. Pick each document's "
        'layout, colour and what it prints in Settings > Print Templates.',
  ),
];

class _HelpState extends State<HelpScreen> {
  String _query = '';
  String _category = 'getting-started';
  String _email = '';
  String _message = '';

  void _soon(String what) => toast(context, '$what is coming soon');

  Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) toast(context, '$what copied');
  }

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
    final contact = !searching && _category == 'contact';
    final canSend = _email.trim().isNotEmpty && _message.trim().isNotEmpty;

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Help & Support',
            subtitle: 'Find answers, tutorials and help when you need it',
            showBack: widget.pushed,
          ),
          Expanded(
            child: PinnedBarLayout(
              background: Tone.canvas,
              bar: contact
                  ? AppButton.positive(
                      label: 'Send Message',
                      icon: LucideIcons.send,
                      expand: true,
                      onPressed: canSend
                          ? () => _soon('Sending messages')
                          : null,
                    )
                  : null,
              body: Builder(
                builder: (inner) => AppRefresh(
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
                              _Hero(
                                onChanged: (v) => setState(() => _query = v),
                              ),
                              if (!searching) ...[
                                const SizedBox(height: 14),
                                _quick(),
                              ],
                            ],
                          ),
                        ),
                      ),
                      // The categories stay pinned under the header once
                      // they reach the top, so they're one tap away further
                      // down.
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
                          searching ? 16 : 2,
                          16,
                          contact
                              ? pinnedBarInset(inner)
                              : 32 +
                                    (widget.pushed
                                        ? MediaQuery.paddingOf(context).bottom
                                        : 0),
                        ),
                        sliver: SliverList.list(
                          children: contact
                              ? _contact()
                              : [
                                  FormCard(
                                    title: searching
                                        ? 'Articles'
                                        : _categories
                                              .firstWhere(
                                                (c) => c.$1 == _category,
                                              )
                                              .$2,
                                    icon: LucideIcons.fileText,
                                    children: [
                                      if (articles.isEmpty)
                                        _Empty(
                                          icon: LucideIcons.fileText,
                                          text:
                                              'No articles match "${_query.trim()}"',
                                        ),
                                      for (final (i, a)
                                          in articles.indexed) ...[
                                        if (i > 0) const SizedBox(height: 10),
                                        _articleRow(a),
                                      ],
                                    ],
                                  ),
                                  FormCard(
                                    title: 'Frequently Asked Questions',
                                    icon: LucideIcons.circleHelp,
                                    children: [
                                      if (faqs.isEmpty)
                                        _Empty(
                                          icon: LucideIcons.circleHelp,
                                          text:
                                              'No questions match "${_query.trim()}"',
                                        ),
                                      for (final (i, (question, answer))
                                          in faqs.indexed) ...[
                                        if (i > 0)
                                          const Divider(
                                            height: 1,
                                            color: Tone.hairline,
                                          ),
                                        _Faq(
                                          key: ValueKey('$question-$searching'),
                                          question: question,
                                          answer: answer,
                                          open: searching,
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return widget.pushed ? Scaffold(body: body) : body;
  }

  Widget _quick() {
    Widget card(IconData icon, String title, String hint, VoidCallback onTap) =>
        DecoratedBox(
          decoration: raisedSurface(radius: 16),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _IconTile(icon),
                    const SizedBox(height: 12),
                    Text(
                      title,
                      style: AppText.sm.copyWith(
                        color: Tone.ink,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hint,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    final cards = [
      card(
        LucideIcons.video,
        'Video Tutorials',
        'Step-by-step guides',
        () => _soon('Video tutorials'),
      ),
      card(
        LucideIcons.messageCircle,
        'Live Chat',
        'Chat with our team',
        () => _soon('Live chat'),
      ),
      card(
        LucideIcons.phone,
        'Call Us',
        'Mon–Sat, 9 AM–6 PM',
        () => _copy(_phone, 'Phone number'),
      ),
      card(
        LucideIcons.mail,
        'Email Us',
        'Reply within 24 hours',
        () => _copy(_supportEmail, 'Email address'),
      ),
    ];
    return Column(
      children: [
        for (var i = 0; i < cards.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[i]),
                const SizedBox(width: 12),
                Expanded(child: cards[i + 1]),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _articleRow(_Article a) => Material(
    color: Tone.wash,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: Tone.hairline),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _soon('Help articles'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                LucideIcons.fileText,
                size: 16,
                color: Tone.navy,
              ),
            ),
            const SizedBox(width: 12),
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
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.clock,
                        size: 12,
                        color: Tone.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${a.readTime} read',
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                      if (a.popular) ...[
                        const SizedBox(width: 8),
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
    final ways = <(IconData, String, String, String, VoidCallback?)>[
      (
        LucideIcons.phone,
        'Phone',
        _phone,
        'Mon–Sat, 9 AM–6 PM',
        () => _copy(_phone, 'Phone number'),
      ),
      (
        LucideIcons.mail,
        'Email',
        _supportEmail,
        'Reply within 24 hours',
        () => _copy(_supportEmail, 'Email address'),
      ),
      (
        LucideIcons.messageCircle,
        'Live Chat',
        'Chat with our team',
        'Coming soon',
        () => _soon('Live chat'),
      ),
      (
        LucideIcons.video,
        'Video Call',
        'Book a call with an expert',
        'Coming soon',
        () => _soon('Video calls'),
      ),
      (LucideIcons.mapPin, 'Office', 'Gurugram, Haryana', 'India', null),
    ];
    return [
      FormCard(
        title: 'Talk to Us',
        icon: LucideIcons.messageCircle,
        children: [
          for (final (i, (icon, title, line, note, onTap)) in ways.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Tone.hairline),
            InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    _IconTile(icon),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                          Text(
                            line,
                            style: AppText.sm.copyWith(
                              color: Tone.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            note,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    if (onTap != null)
                      const Icon(
                        LucideIcons.chevronRight,
                        size: 16,
                        color: Tone.muted,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      FormCard(
        title: 'Send Us a Message',
        icon: LucideIcons.send,
        children: [
          const AppInput(label: 'Name', hint: 'Your name'),
          const SizedBox(height: 14),
          AppInput(
            label: 'Email *',
            hint: 'you@example.com',
            keyboardType: TextInputType.emailAddress,
            initialValue: _email,
            onChanged: (v) => setState(() => _email = v),
          ),
          const SizedBox(height: 14),
          const AppInput(label: 'Subject', hint: 'How can we help?'),
          const SizedBox(height: 14),
          AppInput(
            label: 'Message',
            hint: "Tell us what happened, or what you'd like to know",
            maxLines: 5,
            initialValue: _message,
            onChanged: (v) => setState(() => _message = v),
          ),
        ],
      ),
    ];
  }
}

/// The navy card with the search.
class _Hero extends StatelessWidget {
  const _Hero({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final none = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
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
          Text(
            'HELP CENTER',
            style: AppText.xs.copyWith(
              color: Colors.white.withValues(alpha: 0.6),
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'How can we help?',
            style: AppText.xl.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Search guides and answers, or talk to our team.',
            style: AppText.sm.copyWith(
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: TextField(
              onChanged: onChanged,
              style: AppText.input,
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration(
                hintText: 'Search articles and questions',
                filled: true,
                fillColor: Colors.white,
                prefixIcon: const Icon(
                  LucideIcons.search,
                  size: 18,
                  color: Tone.muted,
                ),
                contentPadding: const EdgeInsets.only(right: 14),
                border: none,
                enabledBorder: none,
                focusedBorder: none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: Tone.wash,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Tone.hairline),
    ),
    child: Icon(icon, size: 18, color: Tone.navy),
  );
}

/// A question that opens to its answer.
class _Faq extends StatefulWidget {
  const _Faq({
    super.key,
    required this.question,
    required this.answer,
    this.open = false,
  });

  final String question;
  final String answer;
  final bool open;

  @override
  State<_Faq> createState() => _FaqState();
}

class _FaqState extends State<_Faq> {
  late bool _open = widget.open;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => setState(() => _open = !_open),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.question,
                  style: AppText.sm.copyWith(
                    color: Tone.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(
                  LucideIcons.chevronDown,
                  size: 16,
                  color: Tone.muted,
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
                    child: Text(
                      widget.answer,
                      style: AppText.sm.copyWith(color: Tone.body, height: 1.5),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Column(
      children: [
        Icon(icon, size: 24, color: Tone.faint),
        const SizedBox(height: 8),
        Text(
          text,
          textAlign: TextAlign.center,
          style: AppText.sm.copyWith(color: Tone.muted),
        ),
      ],
    ),
  );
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
