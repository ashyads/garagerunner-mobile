import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/features/auth/auth_store.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_api.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'appointment_detail_layout_test.dart' show detailJson;
import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

void main() {
  test('appointment checkout data becomes a bill', () {
    final bill = appointmentBillFromJson({
      'channel': 'WalkIn',
      'startDate': '2026-12-07 10:30:00',
      'notes': 'Limping on left leg',
      'userPaymentAmt': 0,
      'teamMember': {'id': 7, 'name': 'Dr. Rao'},
      'customer': {
        'id': 42,
        'name': 'Rohan Mehta',
        'phone': '9876501234',
        'email': 'r@x.com',
      },
      'pet': {
        'id': 9,
        'name': 'Bruno',
        'breed': {'name': 'Labrador'},
      },
      'details': [
        {
          'id': 1,
          'price': 600,
          'quantity': 2,
          'appliedDiscountScale': 50,
          'taxGroup': {'rate': 18},
          'billingEntity': {'id': 3},
          'teamMember': {'id': 8, 'name': 'Sana'},
          'service': {'id': 11, 'name': 'Consultation', 'price': 500},
        },
        {
          'id': 2,
          'quantity': 1,
          'product': {'id': 5, 'name': 'Drontal', 'price': 45, 'mrp': 50},
        },
      ],
      'products': [
        {
          'id': 3,
          'quantity': 3,
          'product': {'id': 6, 'name': 'Shampoo', 'price': 295},
        },
      ],
    });

    expect(bill.customer!.id, '42');
    expect(bill.customer!.pets.single.name, 'Bruno');
    expect(bill.petId, 9);
    expect(bill.channel, 'Walk In');
    expect(bill.notes, 'Limping on left leg');
    expect(bill.visitDate!.toUtc(), DateTime.utc(2026, 12, 7, 10, 30));
    expect(
      {for (final s in bill.staff) s.id: s.name},
      {7: 'Dr. Rao', 8: 'Sana'},
    );

    final [service, product, extra] = bill.lines;
    expect(service.type, ItemType.service);
    expect(service.rate, 600);
    expect(service.qty, 2);
    expect(service.discount, 50);
    expect(service.gst, 18);
    expect(service.ledgerId, 3);
    expect(service.staffId, 8);
    expect(product.type, ItemType.product);
    expect(product.mrp, 50);
    expect(extra.name, 'Shampoo');
    expect(extra.qty, 3);
  });

  test('prepaid in the FurrCrew app drops service discounts', () {
    final bill = appointmentBillFromJson({
      'userPaymentAmt': 300,
      'details': [
        {
          'price': 600,
          'appliedDiscountScale': 50,
          'service': {'name': 'Consultation'},
        },
      ],
    });
    expect(bill.customer, isNull);
    expect(bill.lines.single.discount, 0);
  });

  test('Checkout on an appointment fills the checkout store', () async {
    final booking = detailJson(DateTime(2026, 12, 7, 10));
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
      'GET /api/workspaces/3/events/1': (_) =>
          ok({'success': true, 'data': booking}),
      'GET /api/workspaces/3/appointments/55/checkout': (_) => ok({
        'success': true,
        'data': {
          ...booking['booking'] as Map<String, dynamic>,
          'startDate': booking['startDate'],
        },
      }),
      'GET /api/workspaces/3/tax-accounts': (_) => ok({
        'success': true,
        'data': {
          'accounts': [
            {'id': 30, 'tradeName': 'Paws Pharmacy', 'isGst': true},
            {'id': 31, 'tradeName': 'Paws Clinic', 'isGst': false},
          ],
        },
      }),
      'GET /api/v1/workspaces/3/customers/2/advances/balance': (_) => ok({
        'success': true,
        'data': {'balance': 250},
      }),
      'POST /api/public/masters': (_) => ok({
        'success': true,
        'data': [
          {'id': 1, 'name': 'Cash'},
          {'id': 2, 'name': 'UPI'},
          {'id': 9, 'name': 'FurrCrew App'},
        ],
      }),
      'POST /api/workspaces/3/invoices': (_) =>
          ok({'success': true, 'data': 901}),
      'GET /api/workspaces/3/customers/2/due-invoices': (_) => ok({
        'success': true,
        'data': [
          {
            'id': 77,
            'invoiceNumber': 'INV-9',
            'balanceDue': 300,
            'createdAt': '2026-11-01 10:00:00',
          },
        ],
      }),
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await LocalSession(prefs).save('9876543210', user: userJson());
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(authStore).user?.workspaceId, isNotNull);

    await container.read(checkoutStore.notifier).loadAppointment(1);
    final s = container.read(checkoutStore);

    expect(s.appointment!.bookingCode, 'AP-1042');
    expect(s.appointment!.loading, isFalse);
    expect(s.appointment!.error, isNull);
    expect(s.customer!.name, 'Meera Iyer');
    expect(s.customer!.advance, 250);
    expect(s.customer!.due, 300);
    expect(s.petId, 1);
    expect(s.channel, 'Walk In');
    expect(
      [for (final l in s.ledgers) l.name],
      ['Paws Pharmacy', 'Paws Clinic'],
    );
    expect(s.items.map((i) => i.name), [
      for (var i = 0; i < 4; i++) 'Service $i',
    ]);
    // Untaxed services go to the exempt ledger.
    expect(s.items.every((i) => i.ledgerId == 31), isTrue);
    expect(s.itemsTotal, 2000);
    expect([for (final m in s.paymentModes) m.label], ['Cash', 'UPI']);
    expect(s.furrcrewModeId, 9);

    // No payment mode yet: the web's message.
    final store = container.read(checkoutStore.notifier);
    var res = await store.generate();
    expect(res.error, contains('Please select a payment mode for'));

    store.selectPaymentMode(31, 1);
    res = await store.generate();
    expect(res.error, isNull);
    expect(res.invoiceId, 901);
    expect(container.read(checkoutStore).appointment, isNull);

    final sent =
        server.calls
                .where(
                  (r) =>
                      r.path == '/api/workspaces/3/invoices' &&
                      r.method == 'POST',
                )
                .single
                .data
            as Map;
    expect(sent['appointmentId'], 55);
    expect(sent['channel'], 'WalkIn');
    expect(sent['paymentModeId'], 1);
    expect(sent['total'], 2000);
    final child = (sent['childInvoices'] as List).single as Map;
    expect(child['billingEntityId'], 31);
    expect((child['services'] as List).length, 4);
    expect((child['invoice'] as Map)['paymentModeId'], 1);
  });
}
