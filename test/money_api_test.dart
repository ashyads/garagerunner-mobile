import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/api/api_config.dart';
import 'package:garagerunner_mobile/garage/invoices/bills_api.dart';
import 'package:garagerunner_mobile/garage/payments/garage_payments.dart';
import 'package:garagerunner_mobile/garage/returns/garage_returns.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'bills_api_test.dart' show apiBill, page, upi;
import 'support/fake_server.dart';
import 'support/garage_data.dart';

const at = '2026-12-18T13:34:00Z';

Map<String, Object?> advance(String no, {String source = 'advance'}) => {
  'number': no,
  'source': source,
  'customer_code': 1001,
  'mode': source == 'advance' ? 'UPI' : 'Credit Note',
  'ledger': 'gst',
  'amount': 1000,
  'used': 200,
  'refunded': 0,
  'reference': null,
  'note': null,
  'void': false,
  'at': at,
};

Map<String, Object?> refund(String no, String against) => {
  'number': no,
  'customer_code': 1001,
  'mode': 'Cash',
  'ledger': 'gst',
  'amount': 500,
  'reason': 'x',
  'against': against,
  'reference': null,
  'at': at,
};

final saleReturn = {
  'number': 'SR-1001',
  'invoice_number': 'CO-1007',
  'action': 'CASH_REFUND',
  'status': 'COMPLETED',
  'reason': 'Defective part',
  'notes': null,
  'restock': true,
  'value': 500,
  'refund_number': 'RF-1001',
  'created_at': at,
  'items': [
    {
      'line_id': 'ln-1',
      'item_id': 'item1',
      'name': 'General Service Labour',
      'kind': 'labour',
      'qty': 1,
      'unit_refund': 500,
    },
  ],
};

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('reads advances, credit notes, refunds and returns', () {
    final cn = advanceFromApi(advance('CN-1001', source: 'credit_note'));
    final adv = advanceFromApi(advance('ADV-1001'));
    expect((cn.mode, adv.mode, cn.left), ('Credit Note', 'UPI', 800.0));
    expect(cn.id == adv.id, isFalse);
    final r = returnFromApi(saleReturn, {
      'RF-1001': refund('RF-1001', 'CO-1007'),
    }, const []);
    expect((r['id'], r['invoiceId'], r['date']), (1001, 1007, '2026-12-18'));
    expect(r['receipts'], [
      {'no': 'RF-1001', 'sourceId': 'cash', 'amount': 500.0},
    ]);
    final b = billFromApi({
      ...apiBill('CO-1008', payments: [upi(1770, 'RC-1009')]),
      'nullified': {
        'reason': 'Wrong car',
        'at': at,
        'refund_number': 'RF-1002',
      },
    });
    expect(
      (b.status, b.balance, b.nullified?.refundNo),
      ('Nullified', 0.0, 'RF-1002'),
    );
  });

  test(
    'a real session reads the money from the server and saves to it',
    () async {
      final posted = <String, Object?>{};
      final server = FakeServer({
        'GET /api/auth/csrf': csrf,
        'GET ${GarageEndpoints.checkoutOptions}': (_) => ok({
          'ledgers': [
            {'id': 'gst', 'name': 'Auto Procure', 'gst': true, 'active': true},
          ],
          'payment_modes': ['UPI', 'Cash'],
          'channels': ['Walk-in'],
          'mechanics': [],
        }),
        'GET ${GarageEndpoints.catalog}': (_) => ok(page([])),
        'GET ${GarageEndpoints.invoices}': (_) =>
            ok(page([apiBill('CO-1007')])),
        'GET ${GarageEndpoints.customers}': (_) => ok(page([])),
        'GET ${GarageEndpoints.vehicles}': (_) => ok(page([])),
        'GET ${GarageEndpoints.advances}': (_) => ok(
          page([
            advance('ADV-1001'),
            {...advance('CN-1002', source: 'credit_note'), 'void': true},
          ]),
        ),
        'GET ${GarageEndpoints.refunds}': (_) => ok(
          page([refund('RF-1001', 'CO-1007'), refund('RF-1002', 'ADV-1001')]),
        ),
        'GET ${GarageEndpoints.returns}': (_) => ok(page([saleReturn])),
        'POST ${GarageEndpoints.invoiceNullify('CO-1007')}': (o) {
          posted['nullify'] = o.data;
          return ok(apiBill('CO-1007'));
        },
        'POST ${GarageEndpoints.returnCancel('SR-1001')}': (o) {
          posted['cancel'] = true;
          return ok(saleReturn);
        },
      });
      final c = ProviderContainer(
        overrides: [
          garageDataOverride,
          apiClientProvider.overrideWithValue(client(server)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(paymentsStore, (_, _) {});
      c.listen(garageReturnsStore, (_, _) {});
      await c.read(serverBillingProvider.future);

      final book = c.read(paymentsStore);
      // The voided credit note is gone; the return's refund is on the return
      expect([for (final a in book.advances) a.no], ['ADV-1001']);
      expect([for (final f in book.refunds) f.no], ['RF-1002']);
      expect(
        [for (final r in c.read(garageReturnsStore).client) r['no']],
        ['SR-1001'],
      );

      await c
          .read(billsServer)
          .nullify('CO-1007', reason: 'Wrong car', refundMode: 'Cash');
      expect(posted['nullify'], {
        'reason': 'Wrong car',
        'settle': 'refund',
        'refund_mode': 'Cash',
        'refund_reference': null,
      });
      await c.read(billsServer).cancelReturn('SR-1001');
      expect(posted['cancel'], isTrue);
    },
  );
}
