import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/api/api_config.dart';
import 'package:garagerunner_mobile/garage/data/customers_api.dart';
import 'package:garagerunner_mobile/garage/data/garage_stores.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/fake_server.dart';
import 'support/garage_data.dart';

Map<String, Object?> apiCustomer(int code, String name) => {
  'id': 'c$code',
  'code': code,
  'name': name,
  'phone': '+91 98765 43210',
  'gender': 'Male',
  'groups': ['Fleet'],
  'addresses': [
    {'line': '14, Sector 21, Gurugram', 'primary': true},
  ],
  'created_at': '2026-12-18T09:00:00Z',
  'stats': {
    'total_visits': 2,
    'last_visit': '2026-12-18T09:20:00Z',
    'open_jobs': 1,
    'completed_jobs': 1,
    'revenue': 4500,
    'due': 500,
    'min_revenue': 0,
    'max_revenue': 4500,
    'advance': 0,
  },
};

Map<String, Object?> apiVehicle(String code, int owner) => {
  'id': 'v$code',
  'code': code,
  'customer_id': 'c$owner',
  'customer_code': owner,
  'plate': 'HR26DQ5551',
  'make': 'Hyundai',
  'model': 'Creta',
  'body_type': 'SUV',
  'fuel': 'Diesel',
  'year': 2022,
  'odometer': 48210,
  'insurance_expiry': '2027-03-14',
  'total_visits': 1,
};

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('maps customers and vehicles the way the screens show them', () {
    final c = customerFromApi(apiCustomer(1001, 'Rajesh Kumar'));
    expect((c.id, c.totalVisits, c.createdOn), (1001, 2, '18 Dec 2026'));
    expect((c.stats.upcoming, c.stats.due), (1, 500));
    expect(c.addresses.single.primary, isTrue);
    final v = vehicleFromApi(apiVehicle('V-2001', 1001));
    expect(
      (v.id, v.customerId, v.type, v.odometer),
      (2001, 1001, 'SUV', 48210),
    );
    expect(
      (v.customId, v.insuranceExpiry, v.year),
      ('V-2001', '14 Mar 2027', '2022'),
    );
    expect(isoDay('14 Mar 2027'), '2027-03-14');
    final body = vehicleToApi(
      type: 'Sedan',
      plate: 'dl 01 tt 4321',
      make: 'Honda',
      model: 'City',
      details: const {'insuranceExpiry': '5 Jan 2028', 'year': '2024'},
    );
    expect(
      (
        body['plate'],
        body['body_type'],
        body['insurance_expiry'],
        body['year'],
      ),
      ('DL01TT4321', 'Sedan', '2028-01-05', 2024),
    );
  });

  test('reads records with most fields empty, as the server sends them', () {
    final c = customerFromApi({
      'id': 'c1004',
      'code': 1004,
      'name': 'Test Customer',
      'phone': '+91 90000 11111',
      'secondary_phone': null,
      'email': null,
      'gender': 'Male',
      'high_paying': false,
      'groups': [],
      'addresses': [],
      'note': null,
      'created_at': '2026-12-18T12:19:13.635000Z',
      'stats': {'total_visits': 1, 'last_visit': null, 'open_jobs': 1},
      'vehicle_count': 1,
    });
    expect((c.id, c.email, c.note, c.lastVisit), (1004, '', '', null));
    final v = vehicleFromApi({
      'id': 'v2004',
      'code': 'V-2004',
      'customer_id': 'c1004',
      'customer_code': 1004,
      'plate': 'DL01TT4321',
      'make': 'Honda',
      'model': 'City',
      'variant': null,
      'body_type': 'Sedan',
      'fuel': null,
      'transmission': null,
      'year': null,
      'colour': null,
      'vin': null,
      'engine_no': null,
      'odometer': 12000,
      'insurer': null,
      'insurance_expiry': null,
      'puc_expiry': null,
      'co_owner': null,
      'total_visits': 1,
      'last_visit': '2026-12-18T12:19:33.026000Z',
    });
    expect(
      (v.id, v.type, v.year, v.fuel, v.odometer),
      (2004, 'Car', '', '', 12000),
    );
    expect(v.lastVisit?.date, '18 Dec 2026');
  });

  test('a real session lists and saves customers on the server', () async {
    final customers = [apiCustomer(1001, 'Rajesh Kumar')];
    final vehicles = [apiVehicle('V-2001', 1001)];
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET ${GarageEndpoints.customers}': (_) => ok({
        'items': customers,
        'total': customers.length,
        'skip': 0,
        'limit': 200,
      }),
      'GET ${GarageEndpoints.vehicles}': (_) => ok({
        'items': vehicles,
        'total': vehicles.length,
        'skip': 0,
        'limit': 200,
      }),
      'POST ${GarageEndpoints.customers}': (o) {
        final c = apiCustomer(1002, (o.data as Map)['name'] as String);
        customers.insert(0, c);
        return ok(c);
      },
      'POST ${GarageEndpoints.vehicles}': (o) {
        expect((o.data as Map)['customer_id'], '1002');
        final v = apiVehicle('V-2002', 1002);
        vehicles.add(v);
        return ok(v);
      },
    });
    final c = ProviderContainer(
      overrides: [
        garageDataOverride,
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    addTearDown(c.dispose);
    c.listen(customersStore, (_, _) {});
    await pumpEventQueue();
    expect(c.read(customersStore).customers.single.name, 'Rajesh Kumar');
    expect(c.read(customersStore).vehiclesOf(1001).single.id, 2001);

    final store = c.read(customersStore.notifier);
    final made = await store.addCustomer(
      name: 'Asha Rao',
      phone: '+91 90000 11111',
    );
    expect(made.id, 1002);
    final v = await store.addVehicle(
      customerId: made.id,
      plate: 'HR26DQ5552',
      make: 'Hyundai',
      model: 'Creta',
      type: 'SUV',
    );
    expect(v.id, 2002);
    expect(c.read(customersStore).customers.first.name, 'Asha Rao');
    expect(c.read(customersStore).vehiclesOf(1002).single.id, 2002);
  });
}
