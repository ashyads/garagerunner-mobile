import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../data/garage_data.dart';
import '../data/garage_models.dart' show formatInr;
import '../data/garage_api.dart';
import '../data/job_board_store.dart';
import 'staff_api.dart';

/// Staff, as the dashboard's `data/staff.ts`: the roster with each
/// person's role, shift, skills and this month's numbers. Staff
/// Management edits it in memory, like the web.

const staffRoles = ['Mechanic', 'Service Advisor', 'Manager', 'Owner'];
const staffShifts = [
  '9:00 AM – 6:00 PM',
  '9:00 AM – 7:00 PM',
  '8:00 AM – 5:00 PM',
  '10:00 AM – 8:00 PM',
  'Flexible',
];
const staffDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const weekDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Pending invites, until invites come from the API.
const pendingInvites = 2;

/// A role's chip colours (text, wash), its dot and what it can do.
({Color fg, Color bg, Color dot, String description}) roleInfo(String role) =>
    switch (role) {
      'Owner' => (
        fg: const Color(0xFF3244F9),
        bg: const Color(0x1A3244F9),
        dot: const Color(0xFF3244F9),
        description: 'Full access to all features',
      ),
      'Manager' => (
        fg: const Color(0xFF6D28D9),
        bg: const Color(0xFFF5F3FF),
        dot: const Color(0xFF8B5CF6),
        description: 'Runs the floor, approves estimates and discounts',
      ),
      'Mechanic' => (
        fg: const Color(0xFFB45309),
        bg: const Color(0xFFFFFBEB),
        dot: const Color(0xFFF59E0B),
        description: 'Works on job cards in the bay',
      ),
      _ => (
        fg: const Color(0xFF0369A1),
        bg: const Color(0xFFF0F9FF),
        dot: const Color(0xFF0EA5E9),
        description: 'Checks vehicles in, sends estimates, raises invoices',
      ),
    };

/// One staff record (`Staff` in `staff.ts`), read from its map.
extension type Staff(Map<String, dynamic> m) {
  int get id => (m['id'] as num).toInt();
  String get name => '${m['name'] ?? ''}';
  String? get shortName => m['shortName'] as String?;
  String get role => '${m['role'] ?? 'Mechanic'}';
  bool get active => m['status'] == 'Active';
  String get phone => '${m['phone'] ?? ''}';
  String get email => '${m['email'] ?? ''}';
  String get gender => '${m['gender'] ?? ''}';
  String get joinedOn => '${m['joinedOn'] ?? ''}';
  String get lastLogin => '${m['lastLogin'] ?? ''}';
  String get shift => '${m['shift'] ?? ''}';
  String get weeklyOff => '${m['weeklyOff'] ?? ''}';
  String get address => '${m['address'] ?? ''}';
  Map get emergency => m['emergency'] as Map? ?? const {};
  List<String> get skills => [for (final s in m['skills'] as List? ?? []) '$s'];
  int get experience => (m['experience'] as num?)?.toInt() ?? 0;
  String get about => '${m['about'] ?? ''}';
  List<String> get certifications => [
    for (final c in m['certifications'] as List? ?? []) '$c',
  ];
  String get note => '${m['note'] ?? ''}';
  List<num> get week => [for (final n in m['week'] as List? ?? []) n as num];
  num stat(String k) => ((m['stats'] as Map?)?[k] as num?) ?? 0;
  List<Map> get activity => [
    for (final a in m['activity'] as List? ?? []) a as Map,
  ];

  /// Ten digits, without +91.
  String get digits {
    final d = phone
        .replaceFirst(RegExp(r'^\+91'), '')
        .replaceAll(RegExp(r'\D'), '');
    return d.length > 10 ? d.substring(d.length - 10) : d;
  }

  String get initials => name
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .take(2)
      .map((w) => w[0].toUpperCase())
      .join();
}

String staffPhone(String digits) =>
    '+91 ${digits.substring(0, 5)} ${digits.substring(5)}';

class StaffStore extends Notifier<List<Staff>> {
  @override
  List<Staff> build() {
    // A real session's roster is on the server (saves go through
    // `staffServer`, then it loads again).
    if (ref.watch(garageApiProvider) != null) {
      return ref.watch(serverStaffProvider).value ?? const [];
    }
    final raw = ref.watch(garageDataProvider).raw['staff'] as Map?;
    return [
      for (final s in raw?['STAFF'] as List? ?? const [])
        Staff(Map<String, dynamic>.from(s as Map)),
    ];
  }

  Staff? byId(int id) => state.where((s) => s.id == id).firstOrNull;

  /// Saves edited fields onto [id], or adds a new person; the saved record.
  Staff save(Map<String, dynamic> fields, {int? id}) {
    if (id != null) {
      final next = Staff({...byId(id)!.m, ...fields});
      state = [for (final s in state) s.id == id ? next : s];
      return next;
    }
    final role = '${fields['role']}';
    final like = state.where((x) => x.role == role).firstOrNull;
    final s = Staff({
      'id': state.fold(0, (a, s) => s.id > a ? s.id : a) + 1,
      'status': 'Active',
      'joinedOn': DateFormat('dd MMM yyyy').format(DateTime.now()),
      'lastLogin': fields.remove('invite') == true ? 'Invite sent' : 'Never',
      'address': '',
      'emergency': {'name': '', 'relation': '', 'phone': ''},
      'about': '',
      'certifications': <String>[],
      'week': [0, 0, 0, 0, 0, 0, 0],
      // Zeroed numbers with the same keys as others in the role, so the
      // profile has something to show.
      'stats': {
        for (final k in (like?.m['stats'] as Map? ?? const {}).keys) k: 0,
      },
      'activity': [
        {
          'title': 'Added to the team',
          'detail': 'Joined as $role',
          'when': 'Just now',
        },
      ],
      ...fields,
    });
    state = [...state, s];
    return s;
  }

  void toggle(int id) => state = [
    for (final s in state)
      s.id == id
          ? Staff({...s.m, 'status': s.active ? 'Inactive' : 'Active'})
          : s,
  ];

  /// Takes [id] off the roster; where it was, for Undo.
  int remove(int id) {
    final at = state.indexWhere((s) => s.id == id);
    state = [
      for (final s in state)
        if (s.id != id) s,
    ];
    return at;
  }

  void restore(Staff s, int at) =>
      state = [...state]..insert(at.clamp(0, state.length), s);

  void setNote(int id, String note) => state = [
    for (final s in state) s.id == id ? Staff({...s.m, 'note': note}) : s,
  ];
}

final staffStore = NotifierProvider<StaffStore, List<Staff>>(StaffStore.new);

typedef BoardJob = ({WorkshopJob job, JobStage stage});

/// Jobs on the Job Board assigned to this mechanic, with their stage.
List<BoardJob> jobsOf(Board board, Staff s) {
  final short = s.shortName;
  if (short == null) return const [];
  return [
    for (final st in JobStage.values)
      for (final j in board[st] ?? const <WorkshopJob>[])
        if (j.mechanic == short) (job: j, stage: st),
  ];
}

int openJobs(Board board, Staff s) =>
    jobsOf(board, s).where((j) => j.stage != JobStage.delivered).length;

/// Days this person works: every day but their weekly off.
List<String> workDays(Staff s) => [
  for (final d in weekDays)
    if (!s.weeklyOff.startsWith(d)) d,
];

enum Mark { present, leave, partial, off, upcoming }

/// Sample attendance for a month (the web's `attendanceFor`): weekly offs,
/// a few leaves and half days, picked the same way every time.
List<Mark> attendanceFor(Staff s, int year, int month, DateTime today) {
  final days = DateTime(year, month + 1, 0).day;
  final off = weekDays.indexWhere((d) => s.weeklyOff.startsWith(d));
  final day = DateTime(today.year, today.month, today.day);
  return [
    for (var i = 0; i < days; i++)
      () {
        final date = DateTime(year, month, i + 1);
        if (date.isAfter(day)) return Mark.upcoming;
        if (date.weekday - 1 == off) return Mark.off;
        if (!s.active && !date.isBefore(DateTime(2026, 11, 29))) {
          return Mark.leave;
        }
        // The web counts months from 0.
        final n = (s.id * 31 + (i + 1) * 17 + (month - 1) * 7) % 23;
        return n == 0
            ? Mark.leave
            : n == 5 || n == 11
            ? Mark.partial
            : Mark.present;
      }(),
  ];
}

/// The 7 day labels ending today.
List<String> lastSevenDays(DateTime today) {
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return [
    for (var i = 6; i >= 0; i--)
      names[today.subtract(Duration(days: i)).weekday - 1],
  ];
}

/// "₹1.2L", "₹96.5K", "₹850".
String shortInr(num n) {
  String trim(double v) =>
      v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  if (n >= 100000) return '₹${trim(n / 100000)}L';
  if (n >= 1000) return '₹${trim(n / 1000)}K';
  return '₹${n.round()}';
}

/// The one number that sums up this month's work for the role.
({String value, String label}) headline(Staff s) => switch (s.role) {
  'Mechanic' => (
    value: '${s.stat('completed')} jobs',
    label: '${formatInr(s.stat('labour'))} labour',
  ),
  'Service Advisor' => (
    value: '${s.stat('checkIns')} check-ins',
    label: '${formatInr(s.stat('collected'))} collected',
  ),
  _ => (
    value: formatInr(s.stat('revenue')),
    label: '${s.stat('jobsDelivered')} jobs delivered',
  ),
};

typedef StatTileData = ({
  String title,
  String value,
  String hint,
  IconData icon,
  bool attention,
});

/// What a profile shows for the role (the web's `viewFor`): four tiles,
/// the side summary, the 7-day chart and the This Month bars.
({
  List<StatTileData> tiles,
  List<(String, String)> summary,
  String chartTitle,
  String Function(num) chartValue,
  List<({String label, String value, double pct})> breakdown,
})
viewFor(Staff s, Board board, Map<String, IconData> icons) {
  num x(String k) => s.stat(k);
  final rating = '${x('rating')} ★';
  int pct(num a, num b) => (a / (b == 0 ? 1 : b) * 100).round();
  StatTileData t(
    String title,
    String value,
    String hint,
    String icon, {
    bool attention = false,
  }) => (
    title: title,
    value: value,
    hint: hint,
    icon: icons[icon]!,
    attention: attention,
  );
  final ratingBar = (
    label: 'Customer Rating',
    value: '${x('rating')} / 5',
    pct: x('rating') / 5 * 100,
  );
  switch (s.role) {
    case 'Mechanic':
      final done = x('completed');
      final bay = (x('hours') / 208 * 100).round();
      final firstFix = (100 - x('comebacks') / (done == 0 ? 1 : done) * 100)
          .round();
      return (
        tiles: [
          t('Jobs Completed', '$done', 'This month', 'done'),
          t(
            'Labour Billed',
            shortInr(x('labour')),
            '${formatInr((x('labour') / (done == 0 ? 1 : done)).round())} per job',
            'money',
          ),
          t(
            'Avg. Turnaround',
            '${x('turnaround')} h',
            'Check-in to ready',
            'timer',
          ),
          t(
            'Comebacks',
            '${x('comebacks')}',
            x('comebacks') > 0 ? 'Repeat fault visits' : 'No repeat visits',
            'wrench',
            attention: x('comebacks') > 0,
          ),
        ],
        summary: [
          ('Active Jobs', '${openJobs(board, s)}'),
          ('Hours Logged', '${x('hours')} h'),
          ('On-Time Delivery', '${x('onTime')}%'),
          ('Customer Rating', rating),
          ('Shift', s.shift),
          ('Weekly Off', s.weeklyOff),
        ],
        chartTitle: 'Jobs Completed',
        chartValue: (n) => '$n',
        breakdown: [
          (
            label: 'On-Time Delivery',
            value: '${x('onTime')}%',
            pct: x('onTime').toDouble(),
          ),
          (label: 'Bay Utilisation', value: '$bay%', pct: bay.toDouble()),
          (
            label: 'First-Time Fix Rate',
            value: '$firstFix%',
            pct: firstFix.toDouble(),
          ),
          ratingBar,
        ],
      );
    case 'Service Advisor':
      final sameDay = pct(x('invoices'), x('checkIns'));
      return (
        tiles: [
          t('Check-Ins', '${x('checkIns')}', 'This month', 'checkin'),
          t(
            'Estimates Sent',
            '${x('estimates')}',
            '${x('approval')}% approved',
            'estimate',
          ),
          t('Invoices Raised', '${x('invoices')}', 'This month', 'invoice'),
          t(
            'Collected',
            shortInr(x('collected')),
            'Cash, UPI and card',
            'wallet',
          ),
        ],
        summary: [
          ('Job Cards Created', '${x('jobCards')}'),
          ('Approval Rate', '${x('approval')}%'),
          ('Follow-Ups Sent', '${x('followUps')}'),
          ('Customer Rating', rating),
          ('Shift', s.shift),
          ('Weekly Off', s.weeklyOff),
        ],
        chartTitle: 'Vehicles Checked In',
        chartValue: (n) => '$n',
        breakdown: [
          (
            label: 'Estimate Approval Rate',
            value: '${x('approval')}%',
            pct: x('approval').toDouble(),
          ),
          (
            label: 'Invoiced Same Day',
            value: '$sameDay%',
            pct: sameDay.toDouble(),
          ),
          ratingBar,
        ],
      );
    case 'Manager':
      return (
        tiles: [
          t(
            'Revenue',
            shortInr(x('revenue')),
            '+${x('growth')}% vs last month',
            'trend',
          ),
          t('Jobs Delivered', '${x('jobsDelivered')}', 'This month', 'done'),
          t(
            'Avg. Job Value',
            shortInr(x('avgJobValue')),
            'Per delivered job',
            'money',
          ),
          t(
            'Approvals',
            '${x('approvals')}',
            'Signed off this month',
            'approve',
          ),
        ],
        summary: [
          ('Team Size', '${x('teamSize')}'),
          ('On-Time Delivery', '${x('onTime')}%'),
          ('Customer Rating', rating),
          ('Revenue Growth', '+${x('growth')}%'),
          ('Shift', s.shift),
          ('Weekly Off', s.weeklyOff),
        ],
        chartTitle: 'Revenue Delivered',
        chartValue: shortInr,
        breakdown: [
          (
            label: 'On-Time Delivery',
            value: '${x('onTime')}%',
            pct: x('onTime').toDouble(),
          ),
          ratingBar,
        ],
      );
    default:
      final margin = pct(x('profit'), x('revenue'));
      return (
        tiles: [
          t(
            'Revenue',
            shortInr(x('revenue')),
            '+${x('growth')}% vs last month',
            'trend',
          ),
          t('Gross Profit', shortInr(x('profit')), '$margin% margin', 'money'),
          t(
            'Unpaid Invoices',
            shortInr(x('dues')),
            'To be collected',
            'invoice',
            attention: true,
          ),
          t('Jobs Delivered', '${x('jobsDelivered')}', 'This month', 'done'),
        ],
        summary: [
          ('Team Size', '${x('teamSize')}'),
          ('Avg. Job Value', formatInr(x('avgJobValue'))),
          ('Customer Rating', rating),
          ('Revenue Growth', '+${x('growth')}%'),
        ],
        chartTitle: 'Garage Revenue',
        chartValue: shortInr,
        breakdown: [
          (label: 'Profit Margin', value: '$margin%', pct: margin.toDouble()),
          ratingBar,
        ],
      );
  }
}

/// Permission groups (`PERMISSIONS`): which roles have each.
final staffPermissionsProvider =
    Provider<
      List<({String group, List<({String label, List<String> roles})> items})>
    >((ref) {
      final raw = ref.watch(garageDataProvider).raw['staff'] as Map?;
      return [
        for (final g in raw?['PERMISSIONS'] as List? ?? const [])
          (
            group: '${(g as Map)['group']}',
            items: [
              for (final p in g['items'] as List? ?? const [])
                (
                  label: '${(p as Map)['label']}',
                  roles: [for (final r in p['roles'] as List? ?? []) '$r'],
                ),
            ],
          ),
      ];
    });

/// Work History kind of an activity, from its title.
String historyKind(String title) {
  final t = title.toLowerCase();
  if (RegExp('invoice|payment|discount').hasMatch(t)) return 'Billing';
  if (t.contains('estimate')) return 'Estimates';
  if (RegExp('staff|settings|joined|inactive|reassigned|gst').hasMatch(t)) {
    return 'Admin';
  }
  return 'Job Cards';
}
