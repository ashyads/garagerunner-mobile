import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_config.dart';
import '../../core/api/api_time.dart';
import '../data/garage_api.dart';
import 'staff_data.dart';

// Staff and attendance from the server in a real session, shaped like the
// samples (`Staff` reads the web's keys), so the screens don't change.

const roleOfApi = {
  'admin': 'Owner',
  'manager': 'Manager',
  'mechanic': 'Mechanic',
  'receptionist': 'Service Advisor',
};
final apiRoleOf = {for (final e in roleOfApi.entries) e.value: e.key};

/// +919811122334 → +91 98111 22334.
String _phone(Object? p) {
  final d = '${p ?? ''}'.replaceAll(RegExp(r'\D'), '');
  return d.length >= 10 ? staffPhone(d.substring(d.length - 10)) : '${p ?? ''}';
}

/// "2 hours ago", "Never".
String agoLabel(DateTime? at, [DateTime? now]) {
  if (at == null) return 'Never';
  final m = (now ?? DateTime.now()).difference(at).inMinutes;
  if (m < 1) return 'Just now';
  if (m < 60) return '$m min ago';
  final h = (m / 60).round();
  if (h < 24) return '$h hour${h == 1 ? '' : 's'} ago';
  final d = (h / 24).round();
  if (d < 30) return '$d day${d == 1 ? '' : 's'} ago';
  final mo = (d / 30).round();
  return '$mo month${mo == 1 ? '' : 's'} ago';
}

// Every number the profile shows, so ones not recorded yet read 0.
const _statKeys = [
  'completed',
  'hours',
  'labour',
  'turnaround',
  'comebacks',
  'onTime',
  'rating',
  'checkIns',
  'estimates',
  'approval',
  'invoices',
  'collected',
  'jobCards',
  'followUps',
  'revenue',
  'growth',
  'jobsDelivered',
  'avgJobValue',
  'approvals',
  'teamSize',
  'profit',
  'dues',
];
Map<String, num> _zeroStats() => {for (final k in _statKeys) k: 0};

/// A person from `/staff`, keyed like the samples.
Map<String, dynamic> staffFromApi(Map j, [int i = 0]) {
  final joined = DateTime.tryParse('${j['joined_on'] ?? ''}');
  final name = '${j['name'] ?? ''}';
  return {
    'id': (j['code'] as num?)?.toInt() ?? 900 + i,
    'serverId': j['id'],
    'name': name,
    'shortName': j['short_name'] ?? name.trim().split(RegExp(r'\s+')).first,
    'role': roleOfApi[j['role']] ?? 'Mechanic',
    'status': j['is_active'] == false ? 'Inactive' : 'Active',
    'phone': _phone(j['phone']),
    'email': j['email'] ?? '',
    'gender': j['gender'] ?? 'Male',
    'joinedOn': joined == null ? '' : DateFormat('dd MMM yyyy').format(joined),
    'joinedDay': j['joined_on'],
    'lastLogin': agoLabel(parseApiTime(j['last_login_at'])?.toLocal()),
    'shift': j['shift'] ?? 'Flexible',
    'weeklyOff': j['weekly_off'] ?? 'Sunday',
    'address': j['address'] ?? '',
    'emergency': j['emergency'] ?? {'name': '', 'relation': '', 'phone': ''},
    'skills': j['skills'] ?? <String>[],
    'experience': j['experience'] ?? 0,
    'about': j['about'] ?? '',
    'certifications': j['certifications'] ?? <String>[],
    'note': j['note'] ?? '',
    'week': [0, 0, 0, 0, 0, 0, 0],
    'stats': _zeroStats(),
    'activity': const [],
  };
}

/// The roster; null in a sample session. People who can't see it get the
/// pickers' list.
final serverStaffProvider = FutureProvider<List<Staff>?>((ref) async {
  final api = ref.watch(garageApiProvider);
  if (api == null) return null;
  List rows;
  try {
    rows = await api.get(
      GarageEndpoints.staff,
      (j) => j as List? ?? const [],
      query: {'include_inactive': true},
    );
  } catch (_) {
    rows = await api.get(
      GarageEndpoints.staffOptions,
      (j) => j as List? ?? const [],
    );
  }
  return [
    for (final (i, r) in rows.whereType<Map>().indexed)
      Staff(staffFromApi(r, i)),
  ];
});

/// The profile's numbers from the server: the last 7 days, this month's
/// stats and recent work; null in a sample session.
final staffWorkProvider = FutureProvider.family<Map<String, dynamic>?, int>((
  ref,
  code,
) async {
  final api = ref.watch(garageApiProvider);
  if (api == null) return null;
  return api.get('${GarageEndpoints.staffMember('$code')}/work', (j) {
    final m = j is Map ? j : const {};
    final now = DateTime.now();
    return {
      'week': [for (final n in m['week'] as List? ?? const []) n as num],
      'stats': {..._zeroStats(), ...?(m['stats'] as Map?)?.cast<String, num>()},
      'activity': [
        for (final a in (m['activity'] as List? ?? const []).whereType<Map>())
          {
            'title': a['title'],
            'detail': a['detail'],
            'when': agoLabel(parseApiTime(a['at'])?.toLocal(), now),
          },
      ],
    };
  });
});

/// Minutes worked on each day of a month ('2026-12-03' → 480); null in a
/// sample session.
final staffMonthProvider =
    FutureProvider.family<Map<String, int>?, (int, int, int)>((ref, key) async {
      final api = ref.watch(garageApiProvider);
      if (api == null) return null;
      final (code, year, month) = key;
      return api.get(
        '${GarageEndpoints.attendance}/month',
        (j) => {
          for (final d
              in ((j as Map?)?['days'] as List? ?? const []).whereType<Map>())
            '${d['day']}': (d['minutes'] as num).toInt(),
        },
        query: {
          'month': '$year-${'$month'.padLeft(2, '0')}',
          'user_id': '$code',
        },
      );
    });

/// Names of who is checked in right now; empty in a sample session.
final onDutyProvider = FutureProvider<Set<String>>((ref) async {
  final api = ref.watch(garageApiProvider);
  if (api == null) return const {};
  try {
    return api.get(GarageEndpoints.attendance, (j) {
      return {
        for (final s in (j as List? ?? const []).whereType<Map>())
          if (s['out_at'] == null) '${s['user_name']}',
      };
    });
  } catch (_) {
    return const {};
  }
});

/// "09:00 – 18:00" → 9 hours; anything else 8.
double shiftHours(String shift) {
  final m = RegExp(r'(\d{1,2}):(\d{2})\D+(\d{1,2}):(\d{2})').firstMatch(shift);
  if (m == null) return 8;
  int n(int i) => int.parse(m.group(i)!);
  final h = (n(3) * 60 + n(4) - n(1) * 60 - n(2)) / 60;
  return h > 0 ? h : 8;
}

/// A month's marks from the days checked in: present for (nearly) a full
/// shift, partial for less, off on the weekly off, leave for a missed
/// working day, upcoming for days to come or before they joined.
List<Mark> marksFromServer(
  Staff s,
  int year,
  int month,
  Map<String, int> minutes,
  DateTime today,
) {
  final days = DateTime(year, month + 1, 0).day;
  final off = weekDays.indexWhere((d) => s.weeklyOff.startsWith(d));
  final full = shiftHours(s.shift) * 60 * 0.9;
  final fmt = DateFormat('yyyy-MM-dd');
  final todayKey = fmt.format(today);
  final joined = '${s.m['joinedDay'] ?? ''}';
  return [
    for (var i = 0; i < days; i++)
      () {
        final date = DateTime(year, month, i + 1);
        final key = fmt.format(date);
        final mins = minutes[key];
        if (mins != null) {
          return mins >= full || (key == todayKey && mins > 0)
              ? Mark.present
              : Mark.partial;
        }
        if (key.compareTo(todayKey) >= 0 || key.compareTo(joined) < 0) {
          return Mark.upcoming;
        }
        if (date.weekday - 1 == off) return Mark.off;
        return Mark.leave;
      }(),
  ];
}

/// Saves to the server, then loads the roster again.
class StaffServer {
  const StaffServer(this._api, this._ref);

  final GarageApi _api;
  final Ref _ref;

  static Map<String, dynamic> _body(Map<String, dynamic> f) => {
    for (final (k, api) in const [
      ('name', 'name'),
      ('shortName', 'short_name'),
      ('email', 'email'),
      ('gender', 'gender'),
      ('shift', 'shift'),
      ('weeklyOff', 'weekly_off'),
      ('experience', 'experience'),
      ('skills', 'skills'),
      ('note', 'note'),
    ])
      if (f.containsKey(k))
        api: k == 'email' && '${f[k]}'.isEmpty ? null : f[k],
    if (f['phone'] != null)
      'phone': '${f['phone']}'.replaceAll(RegExp(r'\D'), '').substring(2),
    if (f['role'] != null) 'role': apiRoleOf[f['role']],
  };

  Future<void> _reload() async {
    _ref.invalidate(serverStaffProvider);
    await _ref.read(serverStaffProvider.future);
  }

  /// Adds someone (no [code]) or saves changes to staff number [code];
  /// the saved person.
  Future<Staff> save(Map<String, dynamic> fields, {int? code}) async {
    final body = _body(fields);
    final out = code == null
        ? await _api.post(GarageEndpoints.staff, body, (j) => j as Map)
        : await _api.patch(
            GarageEndpoints.staffMember('$code'),
            body,
            (j) => j as Map,
          );
    await _reload();
    _ref.invalidate(staffWorkProvider);
    return Staff(staffFromApi(out));
  }

  Future<void> setActive(int code, bool active) async {
    await _api.patch(GarageEndpoints.staffMember('$code'), {
      'is_active': active,
    }, (j) => j);
    await _reload();
  }

  Future<void> remove(int code) async {
    await _api.delete(GarageEndpoints.staffMember('$code'));
    await _reload();
  }
}

/// Null in a sample session.
final staffServer = Provider<StaffServer?>((ref) {
  final api = ref.watch(garageApiProvider);
  return api == null ? null : StaffServer(api, ref);
});
