import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';
import '../data/garage_models.dart' show formatInr;
import '../data/job_board_store.dart';
import '../job_cards/job_card_form.dart' show openJobCardForm;
import '../services/services_data.dart' show labourProvider;
import '../../core/api/api_client.dart';
import 'staff_api.dart';
import 'staff_data.dart';
import 'staff_form.dart';
import 'staff_screen.dart';

/// A staff member's page (the dashboard's `/settings/users/:id`): their
/// sections as chips under the header (Overview, Experience & Documents,
/// Services for mechanics, Performance, Shift Plan, Attendance, Work
/// History, Permissions), Call and the Options menu. [section] opens one
/// straight away (Mark Leave opens Attendance).
void openStaffProfile(BuildContext context, int id, {String? section}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StaffProfileScreen(id: id, section: section),
      ),
    );

const _tileIcons = {
  'done': LucideIcons.circleCheck,
  'money': LucideIcons.badgeIndianRupee,
  'timer': LucideIcons.timer,
  'wrench': LucideIcons.wrench,
  'checkin': LucideIcons.clipboardList,
  'estimate': LucideIcons.fileText,
  'invoice': LucideIcons.receiptIndianRupee,
  'wallet': LucideIcons.wallet,
  'trend': LucideIcons.trendingUp,
  'approve': LucideIcons.clipboardCheck,
};

class StaffProfileScreen extends ConsumerStatefulWidget {
  const StaffProfileScreen({super.key, required this.id, this.section});

  final int id;
  final String? section;

  @override
  ConsumerState<StaffProfileScreen> createState() => _ProfileState();
}

class _ProfileState extends ConsumerState<StaffProfileScreen> {
  late String _section = widget.section ?? 'overview';

  @override
  Widget build(BuildContext context) {
    final person = ref
        .watch(staffStore)
        .where((x) => x.id == widget.id)
        .firstOrNull;
    // A real session's numbers come from the server when the profile opens.
    final work = ref.watch(staffWorkProvider(widget.id)).value;
    final s = person == null || work == null
        ? person
        : Staff({...person.m, ...work});
    if (s == null) {
      return const Scaffold(
        body: Column(
          children: [
            PageHeader(showBack: true, title: 'Staff'),
            Expanded(
              child: EmptyNote(
                icon: LucideIcons.users,
                text: 'This staff member was removed.',
              ),
            ),
          ],
        ),
      );
    }
    final board = ref.watch(jobBoardStore);
    final view = viewFor(s, board, _tileIcons);
    final sections = [
      ('overview', 'Overview'),
      ('experience', 'Experience & Documents'),
      if (s.role == 'Mechanic') ('services', 'Services'),
      ('performance', 'Performance'),
      ('shift', 'Shift Plan'),
      ('attendance', 'Attendance'),
      ('history', 'Work History'),
      ('permissions', 'Permissions'),
    ];
    final current = sections.any((x) => x.$1 == _section)
        ? _section
        : 'overview';
    void go(String id) => setState(() => _section = id);

    final content = switch (current) {
      'experience' => _Experience(s),
      'services' => _Services(s),
      'performance' => _Performance(s, view),
      'shift' => _Shift(s),
      'attendance' => _Attendance(s),
      'history' => _History(s),
      'permissions' => _Permissions(s),
      _ => _Overview(s, view),
    };

    return Scaffold(
      backgroundColor: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: s.name,
            subtitle: s.role,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.phone,
                tooltip: 'Call',
                onTap: () => callStaff(context, ref, s),
              ),
              const SizedBox(width: 8),
              HeaderIconButton(
                icon: LucideIcons.ellipsis,
                tooltip: 'Options',
                onTap: () => showActionMenu(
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
                      'Edit Permissions',
                      LucideIcons.shieldCheck,
                      () => go('permissions'),
                    ),
                    MenuAction(
                      'Mark Leave',
                      LucideIcons.calendarCheck2,
                      () => go('attendance'),
                    ),
                    if (s.role != 'Owner') ...[
                      MenuAction(
                        s.active ? 'Mark As Inactive' : 'Mark As Active',
                        s.active ? LucideIcons.userX : LucideIcons.users,
                        () => toggleStaff(context, ref, s),
                      ),
                      MenuAction('Remove Staff', LucideIcons.trash2, () {
                        removeStaff(context, ref, s);
                        Navigator.of(context).pop();
                      }, danger: true),
                    ],
                  ],
                ),
              ),
            ],
          ),
          SizedBox(
            height: 54,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              itemCount: sections.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ChoiceChipX(
                label: sections[i].$2,
                selected: sections[i].$1 == current,
                onTap: () => go(sections[i].$1),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              key: PageStorageKey(current),
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                if (current == 'overview' &&
                    s.active &&
                    (s.role == 'Mechanic' || s.role == 'Service Advisor')) ...[
                  AppButton.positive(
                    label: s.role == 'Mechanic'
                        ? 'Assign Job Card'
                        : 'New Job Card',
                    icon: s.role == 'Mechanic'
                        ? LucideIcons.wrench
                        : LucideIcons.plus,
                    expand: true,
                    onPressed: () => openJobCardForm(context),
                  ),
                  const SizedBox(height: 14),
                ],
                content,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _gap = SizedBox(height: 14);

Widget _label(String t) =>
    Text(t, style: AppText.xs.copyWith(color: Tone.muted));

Widget _value(String t, {bool strong = false}) => Text(
  t,
  style: AppText.sm.copyWith(
    color: Tone.ink,
    fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
  ),
);

/// A light boxed fact: label over value.
class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value, {this.icon});
  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Tone.wash,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        if (icon != null) ...[
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: Tone.muted),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(label),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.sm.copyWith(
                  color: Tone.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _pairs(List<Widget> items) => Column(
  children: [
    for (var i = 0; i < items.length; i += 2) ...[
      if (i > 0) const SizedBox(height: 10),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: items[i]),
          const SizedBox(width: 10),
          Expanded(
            child: i + 1 < items.length ? items[i + 1] : const SizedBox(),
          ),
        ],
      ),
    ],
  ],
);

/* ───────────── overview ───────────── */

class _Overview extends ConsumerWidget {
  const _Overview(this.s, this.view);
  final Staff s;
  final ({
    List<StatTileData> tiles,
    List<(String, String)> summary,
    String chartTitle,
    String Function(num) chartValue,
    List<({String label, String value, double pct})> breakdown,
  })
  view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = roleInfo(s.role);
    final board = ref.watch(jobBoardStore);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'Staff #${'${s.id}'.padLeft(3, '0')}',
          action: StaffStatusChip(s),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 88,
                  height: 88,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: info.bg,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    s.initials,
                    style: AppText.xxl.copyWith(
                      color: info.fg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _pairs([
                _field('Name', _value(s.name, strong: true)),
                _field(
                  'Role',
                  Align(
                    alignment: Alignment.centerLeft,
                    child: RoleChip(s.role),
                  ),
                ),
                _field('Email ID', _value(s.email.isEmpty ? '—' : s.email)),
                _field('Gender', _value(s.gender)),
                _field('Mobile Number', _value(s.phone)),
                _field('Address', _value(s.address.isEmpty ? '—' : s.address)),
              ]),
              const Divider(height: 28, color: Tone.hairline),
              _label(
                s.role == 'Mechanic'
                    ? 'Expertise / Specialisations'
                    : 'Responsibilities',
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final k in s.skills)
                    Pill(
                      k,
                      fg: const Color(0xFF1D4ED8),
                      bg: const Color(0xFFEFF6FF),
                    ),
                  if (s.skills.isEmpty) _value('—'),
                ],
              ),
              _gap,
              _pairs([
                _Fact('Joined On', s.joinedOn, icon: LucideIcons.calendarDays),
                _Fact(
                  'Experience',
                  '${s.experience} years',
                  icon: LucideIcons.award,
                ),
                _Fact('Shift', s.shift, icon: LucideIcons.clock),
                _Fact('Last Login', s.lastLogin, icon: LucideIcons.logIn),
              ]),
            ],
          ),
        ),
        _gap,
        _pairs([
          for (final t in view.tiles)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: raisedSurface(radius: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(t.icon, size: 18, color: Tone.accent),
                  const SizedBox(height: 8),
                  Text(
                    t.value,
                    style: AppText.xl.copyWith(
                      color: Tone.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    t.title,
                    style: AppText.xs.copyWith(
                      color: Tone.body,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    t.hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(
                      color: t.attention ? const Color(0xFFB54708) : Tone.muted,
                    ),
                  ),
                ],
              ),
            ),
        ]),
        _gap,
        if (s.role == 'Mechanic')
          _TodaysJobs(jobsOf(board, s))
        else if (s.role != 'Service Advisor')
          const _TeamOnFloor(),
        _gap,
        SectionCard(
          title: 'Role & Access',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: info.dot,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _value(s.role, strong: true),
                    const SizedBox(height: 2),
                    Text(
                      info.description,
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _gap,
        SectionCard(
          title: 'Summary',
          child: _pairs([for (final (l, v) in view.summary) _Fact(l, v)]),
        ),
      ],
    );
  }
}

Widget _field(String label, Widget value) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [_label(label), const SizedBox(height: 3), value],
);

class _TodaysJobs extends StatelessWidget {
  const _TodaysJobs(this.jobs);
  final List<BoardJob> jobs;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: "Today's Jobs · ${jobs.length}",
    child: jobs.isEmpty
        ? const EmptyNote(
            icon: LucideIcons.wrench,
            text: 'No jobs assigned today',
          )
        : Column(
            children: [
              for (final (i, j) in jobs.indexed) ...[
                if (i > 0) const Divider(height: 20, color: Tone.hairline),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: j.job.vehicle),
                                TextSpan(
                                  text: ' · ${j.job.jobNo}',
                                  style: const TextStyle(color: Tone.muted),
                                ),
                              ],
                            ),
                            style: AppText.sm.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Tone.ink,
                            ),
                          ),
                          Text(
                            '${j.job.service} · ${j.job.customer}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Wrap(
                          spacing: 4,
                          children: [
                            if (j.job.urgent)
                              const Pill(
                                'Urgent',
                                fg: Tone.negative,
                                bg: Tone.negativeWash,
                              ),
                            Pill(j.stage.title, fg: Tone.body, bg: Tone.wash),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          j.job.inStage,
                          style: AppText.xs.copyWith(color: Tone.muted),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ],
          ),
  );
}

/// Owner and manager: how loaded each mechanic is.
class _TeamOnFloor extends ConsumerWidget {
  const _TeamOnFloor();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(jobBoardStore);
    final real = ref.watch(staffServer) != null;
    final onDuty = ref.watch(onDutyProvider).value ?? const {};
    final mechanics = [
      for (final m in ref.watch(staffStore))
        if (m.role == 'Mechanic' && m.active) m,
    ];
    final tone = roleInfo('Mechanic');
    return SectionCard(
      title: 'Team on the Floor',
      child: Column(
        children: [
          for (final (i, m) in mechanics.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Tone.hairline),
            InkWell(
              onTap: () => openStaffProfile(context, m.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tone.bg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        m.initials,
                        style: AppText.xs.copyWith(
                          color: tone.fg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _value(m.name, strong: true),
                          Text(
                            real
                                ? onDuty.contains(m.name)
                                      ? 'Checked in'
                                      : 'Not checked in'
                                : jobsOf(
                                    board,
                                    m,
                                  ).map((j) => j.job.vehicle).join(', ').isEmpty
                                ? 'Free'
                                : jobsOf(
                                    board,
                                    m,
                                  ).map((j) => j.job.vehicle).join(', '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    if (!real)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _value('${openJobs(board, m)} active', strong: true),
                          Text(
                            '${m.stat('completed')} done this month',
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/* ───────────── experience & documents ───────────── */

class _Experience extends ConsumerStatefulWidget {
  const _Experience(this.s);
  final Staff s;

  @override
  ConsumerState<_Experience> createState() => _ExperienceState();
}

class _ExperienceState extends ConsumerState<_Experience> {
  late final _note = TextEditingController(text: widget.s.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final e = s.emergency;
    final docs = [
      ('Aadhaar Card', LucideIcons.idCard, true),
      ('PAN Card', LucideIcons.creditCard, true),
      s.role == 'Service Advisor'
          ? ('Offer Letter', LucideIcons.fileText, true)
          : ('Driving Licence', LucideIcons.fileText, s.active),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'Experience',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  border: Border.all(color: Tone.hairline),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Total Experience'),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '${s.experience}',
                          style: AppText.xxl.copyWith(
                            color: Tone.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'years',
                          style: AppText.sm.copyWith(color: Tone.body),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: s.joinedOn.length >= 4
                              ? Text(
                                  'With us since '
                                  '${s.joinedOn.substring(s.joinedOn.length - 4)}',
                                  textAlign: TextAlign.end,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.xs.copyWith(color: Tone.muted),
                                )
                              : const SizedBox(),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _gap,
              _label('Certifications'),
              const SizedBox(height: 8),
              if (s.certifications.isEmpty) _value('—'),
              for (final c in s.certifications)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Tone.wash,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.award,
                        size: 16,
                        color: Color(0xFFF59E0B),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: _value(c)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        _gap,
        SectionCard(
          title: 'About',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  border: Border.all(color: Tone.hairline),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  s.about.isEmpty ? '—' : s.about,
                  style: AppText.sm.copyWith(color: Tone.body, height: 1.5),
                ),
              ),
              _gap,
              _pairs([
                _field(
                  'Emergency Contact',
                  Text(
                    '${e['name'] ?? ''}'.isEmpty
                        ? '—'
                        : '${e['name']} (${e['relation']})\n${e['phone']}',
                    style: AppText.sm.copyWith(color: Tone.ink),
                  ),
                ),
                _field('Weekly Off', _value(s.weeklyOff)),
              ]),
              _gap,
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                decoration: BoxDecoration(
                  border: Border.all(color: Tone.hairline),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Internal Note',
                            style: AppText.xs.copyWith(
                              color: Tone.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            FocusScope.of(context).unfocus();
                            final server = ref.read(staffServer);
                            if (server != null) {
                              try {
                                await server.save({
                                  'note': _note.text.trim(),
                                }, code: s.id);
                              } on ApiException catch (e) {
                                if (context.mounted) toast(context, e.message);
                                return;
                              }
                            } else {
                              ref
                                  .read(staffStore.notifier)
                                  .setNote(s.id, _note.text.trim());
                            }
                            if (context.mounted) toast(context, 'Note saved');
                          },
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                    TextField(
                      controller: _note,
                      minLines: 2,
                      maxLines: 4,
                      style: AppText.base.copyWith(color: Tone.ink),
                      decoration: const InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: 'Write a note...',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _gap,
        SectionCard(
          title: 'Verification Documents',
          child: Column(
            children: [
              for (final (i, (title, icon, ok)) in docs.indexed) ...[
                if (i > 0) const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  decoration: BoxDecoration(
                    border: Border.all(color: Tone.hairline),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          icon,
                          size: 18,
                          color: const Color(0xFF1D4ED8),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _value(title, strong: true),
                            Text(
                              ok ? 'Verified' : 'Pending Verification',
                              style: AppText.xs.copyWith(
                                fontWeight: FontWeight.w600,
                                color: ok
                                    ? const Color(0xFF059669)
                                    : const Color(0xFFD97706),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            toast(context, '$title preview is coming soon'),
                        icon: const Icon(LucideIcons.eye, size: 16),
                        label: const Text('View'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/* ───────────── services (mechanics) ───────────── */

class _Services extends ConsumerStatefulWidget {
  const _Services(this.s);
  final Staff s;

  @override
  ConsumerState<_Services> createState() => _ServicesState();
}

class _ServicesState extends ConsumerState<_Services> {
  late final Set<String> _on = () {
    final labour = ref.read(labourProvider);
    final words = widget.s.skills.join(' ').toLowerCase();
    return {
      for (final (i, c) in labour.indexed)
        if (i < 2 ||
            '${c['name']}'
                .toLowerCase()
                .split(' ')
                .any((w) => w.length > 3 && words.contains(w)))
          '${c['id']}',
    };
  }();

  @override
  Widget build(BuildContext context) {
    final labour = ref.watch(labourProvider);
    final s = widget.s;
    return SectionCard(
      title: 'Services · ${_on.length} of ${labour.length}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Work ${s.shortName ?? s.name} can be assigned on a job card',
            style: AppText.xs.copyWith(color: Tone.muted),
          ),
          const SizedBox(height: 6),
          for (final c in labour)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _on.contains('${c['id']}'),
              onChanged: (v) => setState(
                () => v ? _on.add('${c['id']}') : _on.remove('${c['id']}'),
              ),
              title: Text(
                '${c['name']}'
                    .replaceFirst(RegExp(r' labour$', caseSensitive: false), '')
                    .replaceAllMapped(
                      RegExp(r'\b\w'),
                      (m) => m[0]!.toUpperCase(),
                    ),
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Tone.ink,
                ),
              ),
              subtitle: Text(
                '${formatInr((c['rate'] as num?) ?? 0)} labour',
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
            ),
        ],
      ),
    );
  }
}

/* ───────────── performance ───────────── */

class _Performance extends StatelessWidget {
  const _Performance(this.s, this.view);
  final Staff s;
  final ({
    List<StatTileData> tiles,
    List<(String, String)> summary,
    String chartTitle,
    String Function(num) chartValue,
    List<({String label, String value, double pct})> breakdown,
  })
  view;

  @override
  Widget build(BuildContext context) {
    final days = lastSevenDays(DateTime.now());
    final week = s.week.isEmpty ? List<num>.filled(7, 0) : s.week;
    final max = week.fold<num>(1, (a, b) => b > a ? b : a);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: view.chartTitle,
          action: _label('Last 7 days'),
          child: SizedBox(
            height: 180,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, n) in week.indexed)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          FittedBox(
                            child: Text(
                              view.chartValue(n),
                              style: AppText.xs.copyWith(
                                color: Tone.body,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: 120 * (n / max).clamp(0.02, 1),
                            decoration: BoxDecoration(
                              color: i == 6
                                  ? const Color(0xFF3244F9)
                                  : const Color(0x403244F9),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(6),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            i < days.length ? days[i] : '',
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        _gap,
        SectionCard(
          title: 'This Month',
          child: Column(
            children: [
              for (final b in view.breakdown) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        b.label,
                        style: AppText.sm.copyWith(color: Tone.body),
                      ),
                    ),
                    _value(b.value, strong: true),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: (b.pct / 100).clamp(0, 1),
                    minHeight: 8,
                    backgroundColor: Tone.wash,
                    color: const Color(0xFF3244F9),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/* ───────────── shift plan ───────────── */

class _Shift extends StatelessWidget {
  const _Shift(this.s);
  final Staff s;

  @override
  Widget build(BuildContext context) {
    final days = workDays(s);
    final parts = s.shift.contains('–')
        ? s.shift.split('–').map((t) => t.trim()).toList()
        : [s.shift, '-'];
    return SectionCard(
      title: 'Shift Plan',
      action: Pill(
        '${days.length} days a week',
        fg: const Color(0xFF047857),
        bg: const Color(0xFFECFDF5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final d in weekDays)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: days.contains(d)
                          ? const Color(0xFF3244F9)
                          : const Color(0xFFFAFAFA),
                      border: days.contains(d)
                          ? null
                          : Border.all(color: Tone.hairline),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      children: [
                        Text(
                          d,
                          style: AppText.xs.copyWith(
                            fontWeight: FontWeight.w600,
                            color: days.contains(d) ? Colors.white : Tone.muted,
                          ),
                        ),
                        if (!days.contains(d))
                          Text(
                            'Off',
                            style: AppText.xs.copyWith(
                              fontSize: 10,
                              color: Tone.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          _gap,
          _Fact('Shift Start Time', parts.first),
          const SizedBox(height: 10),
          _Fact('Shift End Time', parts.length > 1 ? parts[1] : '-'),
          const SizedBox(height: 10),
          _Fact('Weekly Off', s.weeklyOff),
        ],
      ),
    );
  }
}

/* ───────────── attendance ───────────── */

const _markStyle = {
  Mark.present: (Color(0xFFDCFCE7), Color(0xFF166534)),
  Mark.leave: (Color(0xFFFCE7F3), Color(0xFFBE185D)),
  Mark.partial: (Color(0xFFFEF9C3), Color(0xFF854D0E)),
  Mark.off: (Color(0xFFF3F4F6), Color(0xFF9CA3AF)),
  Mark.upcoming: (Colors.white, Color(0xFFD1D5DB)),
};

class _Attendance extends ConsumerStatefulWidget {
  const _Attendance(this.s);
  final Staff s;

  @override
  ConsumerState<_Attendance> createState() => _AttendanceState();
}

class _AttendanceState extends ConsumerState<_Attendance> {
  int _back = 0;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month - _back, 1);
    final real = ref.watch(staffServer) != null;
    final minutes = real
        ? ref
              .watch(staffMonthProvider((widget.s.id, first.year, first.month)))
              .value
        : null;
    final marks = real
        ? marksFromServer(widget.s, first.year, first.month, minutes ?? {}, now)
        : attendanceFor(widget.s, first.year, first.month, now);
    final lead = first.weekday - 1;
    int count(Mark m) => marks.where((x) => x == m).length;
    final worked =
        count(Mark.present) + count(Mark.partial) + count(Mark.leave);
    final pct = worked == 0
        ? 0
        : ((count(Mark.present) + count(Mark.partial) / 2) / worked * 100)
              .round();
    return SectionCard(
      title: 'Attendance',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: () => setState(() => _back++),
                icon: const Icon(LucideIcons.chevronLeft, size: 18),
              ),
              Expanded(
                child: Text(
                  DateFormat('MMMM yyyy').format(first),
                  textAlign: TextAlign.center,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.ink,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: _back == 0 ? null : () => setState(() => _back--),
                icon: const Icon(LucideIcons.chevronRight, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _pairs([
            _Fact('Present', '${count(Mark.present)}'),
            _Fact('On Leave', '${count(Mark.leave)}'),
            _Fact('Half Day', '${count(Mark.partial)}'),
            _Fact('Attendance', '$pct%'),
          ]),
          _gap,
          Row(
            children: [
              for (final d in weekDays)
                Expanded(
                  child: Text(
                    d,
                    textAlign: TextAlign.center,
                    style: AppText.xs.copyWith(
                      color: Tone.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              for (var i = 0; i < lead; i++) const SizedBox(),
              for (final (i, m) in marks.indexed)
                Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _markStyle[m]!.$1,
                    borderRadius: BorderRadius.circular(6),
                    border: _back == 0 && i + 1 == now.day
                        ? Border.all(color: const Color(0xFF3244F9), width: 2)
                        : null,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w600,
                      color: _markStyle[m]!.$2,
                    ),
                  ),
                ),
            ],
          ),
          _gap,
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              for (final (m, l) in [
                (Mark.present, 'Present'),
                (Mark.leave, 'On Leave'),
                (Mark.partial, 'Half Day'),
                (Mark.off, 'Weekly Off'),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: _markStyle[m]!.$1,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(l, style: AppText.xs.copyWith(color: Tone.body)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/* ───────────── work history ───────────── */

const _kindDot = {
  'Job Cards': Color(0xFF3244F9),
  'Estimates': Color(0xFF8B5CF6),
  'Billing': Color(0xFF10B981),
  'Admin': Color(0xFF9CA3AF),
};

class _History extends StatefulWidget {
  const _History(this.s);
  final Staff s;

  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  String _tab = 'All';

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final items = [
      for (final a in [
        ...s.activity,
        {
          'title': 'Joined the garage',
          'detail': 'As ${s.role}',
          'when': s.joinedOn,
        },
      ])
        () {
          final when = '${a['when'] ?? ''}';
          final parts = when.contains(',')
              ? when.split(',').map((x) => x.trim()).toList()
              : [when, ''];
          return (
            title: '${a['title']}',
            detail: '${a['detail']}',
            date: parts[0],
            time: parts[1],
            kind: historyKind('${a['title']}'),
          );
        }(),
    ];
    final kinds = {for (final i in items) i.kind}.toList();
    final shown = [
      for (final i in items)
        if (_tab == 'All' || i.kind == _tab) i,
    ];
    return SectionCard(
      title: 'Work History',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final k in ['All', ...kinds]) ...[
                  ChoiceChipX(
                    label: k,
                    selected: _tab == k,
                    onTap: () => setState(() => _tab = k),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          _gap,
          for (final (i, it) in shown.indexed)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 22,
                    child: Column(
                      children: [
                        const SizedBox(height: 5),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _kindDot[it.kind],
                            shape: BoxShape.circle,
                          ),
                        ),
                        if (i < shown.length - 1)
                          const Expanded(
                            child: VerticalDivider(
                              width: 1,
                              color: Tone.hairline,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (it.time.isNotEmpty) ...[
                                _value(it.time, strong: true),
                                _label('•'),
                              ],
                              _label(it.date),
                              Pill(it.kind, fg: Tone.body, bg: Tone.wash),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: it.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Tone.ink,
                                  ),
                                ),
                                TextSpan(text: ' · ${it.detail}'),
                              ],
                            ),
                            style: AppText.sm.copyWith(color: Tone.body),
                          ),
                        ],
                      ),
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

/* ───────────── permissions ───────────── */

class _Permissions extends ConsumerWidget {
  const _Permissions(this.s);
  final Staff s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(staffPermissionsProvider);
    final all = [for (final g in groups) ...g.items];
    final allowed = all.where((p) => p.roles.contains(s.role)).length;
    return SectionCard(
      title: 'Permissions · $allowed of ${all.length} allowed',
      child: Column(
        children: [
          for (final (i, g) in groups.indexed)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                border: Border.all(color: Tone.hairline),
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                initiallyExpanded: i == 0,
                backgroundColor: Colors.white,
                collapsedBackgroundColor: Tone.wash,
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(
                  g.group,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.ink,
                  ),
                ),
                trailing: Text(
                  '${g.items.where((p) => p.roles.contains(s.role)).length}'
                  '/${g.items.length}',
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
                children: [
                  for (final p in g.items)
                    CheckboxListTile(
                      dense: true,
                      value: p.roles.contains(s.role),
                      onChanged: null,
                      title: Text(
                        p.label,
                        style: AppText.sm.copyWith(color: Tone.body),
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
