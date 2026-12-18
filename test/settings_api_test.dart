import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/api/api_config.dart';
import 'package:garagerunner_mobile/garage/settings/business_data.dart';
import 'package:garagerunner_mobile/garage/settings/print_templates.dart';
import 'package:garagerunner_mobile/garage/settings/settings_api.dart';

import 'support/fake_server.dart';
import 'support/garage_data.dart';

Object? body(dynamic r) =>
    r.data is String ? jsonDecode(r.data as String) : r.data;

void main() {
  test('settings load from the server and save back to it', () async {
    final sent = <String, Object?>{};
    final garage = {
      'name': 'Singh Motors',
      'phone': '+919123456789',
      'email': 'desk@singh.test',
      'address': {
        'line1': '12 GT Road',
        'line2': '',
        'city': 'Ludhiana',
        'state': 'Punjab',
        'pin': '141001',
      },
      'maps_url': null,
      'logo': null,
      'hours': [
        for (final d in ['Monday', 'Sunday'])
          {
            'day': d,
            'is_open': d != 'Sunday',
            'open': d == 'Sunday' ? '' : '09:00',
            'close': d == 'Sunday' ? '' : '19:00',
          },
      ],
      'vehicle_types': ['Car', 'Bike'],
      'billing_entities': [
        {
          'slot': 'gst',
          'legal_name': 'Singh Motors Pvt Ltd',
          'display_name': 'Singh Motors',
          'gst_registered': true,
          'gstin': '03ABCDE1234F1Z5',
          'invoice_prefix': 'SM',
          'same_address': true,
          'active': true,
        },
      ],
    };
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET ${GarageEndpoints.garage}': (_) => ok(garage),
      'GET ${GarageEndpoints.garage}/print-templates': (_) => ok({
        'templates': {
          'invoice': {
            'layout': 'modern',
            'accent': '#155DFC',
            'paper': 'A5',
            'show': {'logo': false},
            'fields': [],
            'terms': 'Pay in 7 days',
            'footer': '',
          },
        },
      }),
      'GET ${GarageEndpoints.garage}/subscription': (_) => ok({
        'plan': 'Growth Plan',
        'cost': 2999,
        'cycle': '/ month',
        'status': 'ACTIVE',
        'start': '2026-12-01',
        'expiry': '2027-12-01',
        'premium_layouts': false,
        'features': [
          {'label': 'Staff', 'value': '10'},
        ],
        'addons': [],
      }),
      'PATCH ${GarageEndpoints.garage}': (r) {
        sent['patch'] = body(r);
        return ok(garage);
      },
      'PUT ${GarageEndpoints.garage}/print-templates': (r) {
        sent['templates'] = body(r);
        return ok({});
      },
    });
    final c = ProviderContainer(
      overrides: [
        garageDataOverride,
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    addTearDown(c.dispose);
    c.listen(businessStore, (_, _) {});
    c.listen(printTemplatesStore, (_, _) {});
    await c.read(serverSettingsProvider.future);

    final b = c.read(businessStore);
    expect((b['GARAGE'] as Map)['phone'], '+91 91234 56789');
    expect(((b['GARAGE'] as Map)['address'] as Map)['city'], 'Ludhiana');
    expect(b['VEHICLE_TYPES'], ['Car', 'Bike']);
    expect((b['ENTITIES'] as List).single['legalName'], 'Singh Motors Pvt Ltd');

    final invoice = c.read(printTemplatesStore)[DocKind.invoice]!;
    expect(invoice.layout, PrintLayout.modern);
    expect(invoice.a5, isTrue);
    expect(invoice.terms, 'Pay in 7 days');

    final plan = c.read(subscriptionProvider);
    expect((plan.plan, plan.cost, plan.active), ('Growth Plan', 2999, true));

    final store = c.read(businessStore.notifier);
    expect(await store.setVehicleTypes(['Car', 'Bike', 'Truck']), isNull);
    expect(sent['patch'], {
      'vehicle_types': ['Car', 'Bike', 'Truck'],
    });

    expect(
      await store.saveHours([
        for (final h in c.read(businessStore)['HOURS'] as List)
          Map<String, dynamic>.from(h as Map),
      ]),
      isNull,
    );
    expect((sent['patch'] as Map)['hours'], [
      {'day': 'Monday', 'is_open': true, 'open': '09:00', 'close': '19:00'},
      {'day': 'Sunday', 'is_open': false, 'open': '', 'close': ''},
    ]);

    final next = {...c.read(printTemplatesStore)};
    expect(await c.read(printTemplatesStore.notifier).saveAll(next), isNull);
    final saved = (sent['templates'] as Map)['templates'] as Map;
    expect(saved['invoice']['layout'], 'modern');
    expect(saved['invoice']['paper'], 'A5');
    expect(saved['invoice']['accent'], '#155DFC');
    expect((saved['invoice']['show'] as Map)['logo'], isFalse);
  });
}
