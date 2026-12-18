import 'package:dio/dio.dart' show RequestOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/api/api_config.dart';
import 'package:garagerunner_mobile/garage/invoices/bills_api.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_invoices.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/fake_server.dart';
import 'support/garage_data.dart';

Map<String, Object?> apiBill(
  String no, {
  bool draft = false,
  List<Map<String, Object?>> payments = const [],
}) => {
  'id': 'b$no',
  'number': no,
  'draft': draft,
  'status': draft ? 'draft' : 'paid',
  'channel': 'Walk-in',
  'job_card_number': 'JC-004',
  'customer_code': 1001,
  'customer_name': 'Rajesh Kumar',
  'customer_phone': '+91 98765 43210',
  'vehicle_code': 'V-2001',
  'vehicle_label': 'Hyundai Creta',
  'vehicle_plate': 'HR26DQ5551',
  'lines': [
    {
      'id': 'ln-1',
      'item_id': 'item1',
      'name': 'General Service Labour',
      'kind': 'labour',
      'ledger': 'gst',
      'mechanic': 'Manoj Kumar',
      'qty': 1,
      'rate': 1500,
      'mrp': 1500,
      'discount': 0,
      'discount_type': 'pct',
      'gst': 18,
      'hsn_sac': '998714',
    },
  ],
  'overall_discount': 0,
  'overall_discount_type': 'fixed',
  'payments': payments,
  'totals': {'overall_discount': 0, 'due': 0, 'paid': 1770, 'balance': 0},
  'edits': [],
  'created_at': '2026-12-18T13:34:00Z',
};

Map<String, Object?> upi(double amount, String receipt) => {
  'mode': 'UPI',
  'amount': amount,
  'ledger': 'gst',
  'reference': null,
  'note': null,
  'at': '2026-12-18T13:34:00Z',
  'receipt_no': receipt,
  'advance_allocations': null,
};

/// A garage with no advances, refunds or returns yet.
final noMoney = <String, Reply Function(RequestOptions)>{
  'GET ${GarageEndpoints.advances}': (_) => ok(page([])),
  'GET ${GarageEndpoints.refunds}': (_) => ok(page([])),
  'GET ${GarageEndpoints.returns}': (_) => ok(page([])),
};

Map<String, Object?> page(List<Object?> items) => {
  'items': items,
  'total': items.length,
  'skip': 0,
  'limit': 200,
};

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('reads a server bill with GST in, and sends it back without', () {
    final b = billFromApi(apiBill('CO-1007', payments: [upi(1770, 'RC-1002')]));
    expect(
      (b.id, b.customerId, b.vehicleId, b.vehiclePlate),
      (1007, 1001, 2001, 'HR 26 DQ 5551'),
    );
    final l = b.lines.single;
    expect(
      (l.rate, l.total, l.itemId, l.mechanic),
      (1770.0, 1770.0, 'item1', 'Manoj Kumar'),
    );
    expect((b.grand, b.paid, b.status), (1770.0, 1770.0, 'Paid'));
    expect(b.payments.single.receiptNo, 'RC-1002');

    final body = billToApi(
      b,
      mechanics: {'Manoj Kumar': 'u7'},
      jobCard: 'JC-004',
    );
    final line = (body['lines'] as List).single as Map;
    expect(
      (body['customer_id'], body['vehicle_id'], body['job_card_id']),
      ('1001', '2001', 'JC-004'),
    );
    expect(
      (line['rate'], line['ledger'], line['mechanic_id'], line['item_id']),
      (1500.0, 'gst', 'u7', 'item1'),
    );
    // What the bill already had isn't taken again
    expect(
      newPaymentsToApi([
        ...b.payments,
        const BillPayment('Cash', 200, ledger: 2),
      ]),
      [
        {
          'mode': 'Cash',
          'amount': 200.0,
          'ledger': 'exempt',
          'reference': null,
          'note': null,
        },
      ],
    );
    expect(billIdOf('CO-1048'), 1048);
  });

  test(
    'a real session lists bills from the server and collects on them',
    () async {
      final bills = <Map<String, Object?>>[
        apiBill('CO-1001', payments: [upi(1000, 'RC-1001')])
          ..['totals'] = {
            'overall_discount': 0,
            'due': 770,
            'paid': 1000,
            'balance': 0,
          },
        {...apiBill('CO-1002'), 'channel': workshopUse},
      ];
      final server = FakeServer({
        'GET /api/auth/csrf': csrf,
        'GET ${GarageEndpoints.checkoutOptions}': (_) => ok({
          'ledgers': [
            {
              'id': 'gst',
              'name': 'Auto Procure',
              'title': 'GST Ledger',
              'gst': true,
              'active': true,
            },
          ],
          'payment_modes': ['UPI', 'Cash'],
          'channels': ['Walk-in', 'Workshop Use'],
          'mechanics': [
            {'id': 'u7', 'name': 'Manoj Kumar', 'role': 'mechanic'},
          ],
        }),
        'GET ${GarageEndpoints.catalog}': (_) => ok(
          page([
            {
              'id': 'item1',
              'code': 'L-01',
              'kind': 'labour',
              'name': 'General Service Labour',
              'mrp': 1500,
              'rate': 1500,
              'gst': 18,
              'ledger': 'gst',
              'active': true,
            },
          ]),
        ),
        'GET ${GarageEndpoints.invoices}': (o) {
          expect(o.queryParameters['full'], true);
          return ok(page(bills));
        },
        'GET ${GarageEndpoints.customers}': (_) => ok(page([])),
        'GET ${GarageEndpoints.vehicles}': (_) => ok(page([])),
        ...noMoney,
        'POST ${GarageEndpoints.invoicePayments('CO-1001')}': (o) {
          final p = ((o.data as Map)['payments'] as List).single as Map;
          expect((p['mode'], p['amount']), ('Cash', 770.0));
          final paid = apiBill(
            'CO-1001',
            payments: [
              upi(1000, 'RC-1001'),
              {...upi(770, 'RC-1003'), 'mode': 'Cash'},
            ],
          );
          bills[0] = paid;
          return ok(paid);
        },
      });
      final c = ProviderContainer(
        overrides: [
          garageDataOverride,
          apiClientProvider.overrideWithValue(client(server)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(garageBillsProvider, (_, _) {});
      final billing = await c.read(serverBillingProvider.future);
      expect(billing!.channels, ['Walk-in']);
      expect(billing.mechanics, {'Manoj Kumar': 'u7'});
      expect(billing.itemIdOf('item1'), serverItemBase);
      expect(billing.catalogIdOf(serverItemBase), 'item1');
      // Workshop use stays off the list
      expect([for (final b in c.read(garageBillsProvider)) b.no], ['CO-1001']);
      expect(c.read(garageBillsProvider).single.status, 'Partially Paid');

      final receipts = await c.read(billsServer).collect({
        'CO-1001': 770,
      }, mode: 'Cash');
      expect(receipts, ['RC-1003']);
      expect(c.read(garageBillsProvider).single.status, 'Paid');
    },
  );
}
