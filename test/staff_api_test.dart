import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/api/api_config.dart';
import 'package:garagerunner_mobile/core/location/location_fix.dart';
import 'package:garagerunner_mobile/features/settings/attendance_api.dart';
import 'package:garagerunner_mobile/garage/staff/staff_api.dart';
import 'package:garagerunner_mobile/garage/staff/staff_data.dart';

import 'support/fake_server.dart';
import 'support/garage_data.dart';

Map<String, Object?> person(int code, String name, String role) => {
  'id': 'u$code',
  'code': code,
  'name': name,
  'email': null,
  'phone': '+91981112233$code',
  'role': role,
  'is_active': true,
  'last_login_at': null,
  'short_name': null,
  'gender': null,
  'shift': '09:00 – 18:00',
  'weekly_off': 'Sunday',
  'joined_on': '2026-12-05',
  'skills': ['AC'],
  'experience': 6,
  'note': null,
};

void main() {
  test('staff, their work and attendance come from the server', () async {
    final sent = <String, Object?>{};
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET ${GarageEndpoints.staff}': (_) => ok([
        person(1, 'Bhupinder Singh', 'admin'),
        person(3, 'Manoj Kumar', 'mechanic'),
      ]),
      'GET ${GarageEndpoints.staffMember('3')}/work': (_) => ok({
        'days': [],
        'week': [0, 1, 0, 0, 2, 0, 1],
        'stats': {'completed': 4, 'labour': 3200},
        'activity': [
          {
            'title': 'JC-002 ready',
            'detail': 'Honda City',
            'at': '2026-12-18T10:00:00Z',
          },
        ],
      }),
      'PATCH ${GarageEndpoints.staffMember('3')}': (r) {
        sent['patch'] = r.data is String
            ? jsonDecode(r.data as String)
            : r.data;
        return ok(person(3, 'Manoj Kumar', 'mechanic'));
      },
      'POST ${GarageEndpoints.checkIn}': (r) {
        sent['in'] = r.data is String ? jsonDecode(r.data as String) : r.data;
        return ok({
          'day': '2026-12-18',
          'checked_in': true,
          'minutes': 0,
          'sessions': [
            {
              'user_id': 'u1',
              'day': '2026-12-18',
              'in_at': '2026-12-18T03:30:00Z',
              'out_at': null,
            },
          ],
        });
      },
    });
    final c = ProviderContainer(
      overrides: [
        garageDataOverride,
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    addTearDown(c.dispose);
    c.listen(staffStore, (_, _) {});
    await c.read(serverStaffProvider.future);

    final staff = c.read(staffStore);
    expect(
      [for (final s in staff) (s.id, s.role, s.shortName)],
      [(1, 'Owner', 'Bhupinder'), (3, 'Mechanic', 'Manoj')],
    );
    expect(staff[1].phone, '+91 98111 22333');
    expect(staff[1].joinedOn, '05 Dec 2026');

    final work = await c.read(staffWorkProvider(3).future);
    expect(work!['week'], [0, 1, 0, 0, 2, 0, 1]);
    expect((work['stats'] as Map)['completed'], 4);
    expect((work['stats'] as Map)['rating'], 0);

    await c.read(staffServer)!.save({'note': 'Good with AC'}, code: 3);
    expect(sent['patch'], {'note': 'Good with AC'});

    final day = await c
        .read(attendanceApiProvider)!
        .checkIn(const GeoFix(30.9, 75.85, 12));
    expect(day.checkIn, isNotNull);
    expect(day.checkOut, isNull);
    expect((sent['in'] as Map)['location'], {
      'lat': 30.9,
      'lng': 75.85,
      'accuracy': 12.0,
    });
  });

  test('a month marks days from minutes worked', () {
    final s = Staff(staffFromApi(person(3, 'Manoj Kumar', 'mechanic')));
    final marks = marksFromServer(s, 2026, 12, {
      '2026-12-05': 540,
      '2026-12-07': 100,
    }, DateTime(2026, 12, 9));
    expect(marks.take(10).toList(), [
      Mark.upcoming,
      Mark.upcoming,
      Mark.upcoming,
      Mark.upcoming, // before joining
      Mark.present, Mark.off, Mark.partial, Mark.leave, // 5–8 Dec
      Mark.upcoming, Mark.upcoming, // today and after
    ]);
  });
}
