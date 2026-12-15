import 'package:garagerunner_mobile/features/clients/client_money.dart';
import 'package:flutter_test/flutter_test.dart';

DueComponent _part(int id, double due, {int? entity, int parent = 1}) =>
    DueComponent(
      parentInvoiceId: parent,
      invoiceId: id,
      billingEntityId: entity,
      displayName: entity == null ? 'Legacy Invoice' : 'Entity $entity',
      balanceDue: due,
      invoiceNumber: 'INV-$id',
    );

void main() {
  group('moneyPaise', () {
    test('takes up to two decimals', () {
      expect(moneyPaise('12'), 1200);
      expect(moneyPaise('12.5'), 1250);
      expect(moneyPaise('.75'), 75);
      expect(moneyPaise('12.345'), isNull);
      expect(moneyPaise('abc'), isNull);
      expect(moneyPaise(''), isNull);
    });
  });

  group('advance → dues', () {
    final bill = DueBill(
      id: 1,
      balanceDue: 700,
      invoiceNumber: 'P-1',
      createdAt: null,
      components: [_part(11, 500, entity: 5), _part(12, 300, entity: 6)],
    );

    test('options cap parts at what the invoice still owes', () {
      final o = advanceDueOptions([bill]);
      expect(o.map((x) => (x.key, x.balanceDue)), [
        ('1:11', 500.0),
        ('1:12', 200.0),
      ]);
      expect(o.first.label, '#INV-11 · Entity 5');
    });

    test('a bill without parts is cleared as itself', () {
      final legacy = DueBill(
        id: 2,
        balanceDue: 150,
        invoiceNumber: 'OLD-2',
        createdAt: null,
        components: [
          const DueComponent(
            parentInvoiceId: 2,
            invoiceId: 2,
            displayName: 'Legacy Invoice',
            balanceDue: 150,
            legacy: true,
          ),
        ],
      );
      expect(advanceDueOptions([legacy]).single.key, '2:2');
    });

    test('allocations are checked like the web', () {
      final o = advanceDueOptions([bill]);
      expect(advanceAllocations({'1:11': '400'}, o, '500'), [
        {'parentInvoiceId': 1, 'invoiceId': 11, 'amount': 400.0},
      ]);
      expect(
        () => advanceAllocations({'1:11': '400', '1:12': '200'}, o, '500'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'Due allocations cannot exceed the advance amount',
          ),
        ),
      );
      expect(
        () => advanceAllocations({'1:12': '250'}, o, '500'),
        throwsFormatException,
      );
      expect(() => advanceAllocations({}, o, '500'), throwsFormatException);
    });

    test('bill numbers prefer the child invoices', () {
      expect(bill.numbers, '#INV-11, #INV-12');
    });
  });

  group('past dues', () {
    final parts = [_part(11, 500, entity: 5), _part(12, 300, entity: 6)];

    test('one entity needs no target; advance fills the biggest due', () {
      final a = pastDueAdvance(
        [_part(11, 500, entity: 5), _part(13, 100, entity: 5)],
        550,
        enabled: true,
        requested: null,
        target: null,
      );
      expect(a.target, '5');
      expect(a.maximum, 550);
      expect(a.byInvoice, {11: 500.0, 13: 50.0});
      expect(a.error, isNull);
    });

    test('two entities need a target, and cap to it', () {
      expect(
        pastDueAdvance(
          parts,
          1000,
          enabled: true,
          requested: null,
          target: null,
        ).error,
        'Select where to apply the advance.',
      );
      final a = pastDueAdvance(
        parts,
        1000,
        enabled: true,
        requested: null,
        target: '6',
      );
      expect(a.maximum, 300);
      expect(a.byInvoice, {11: 0.0, 12: 300.0});
      expect(
        pastDueAdvance(
          parts,
          1000,
          enabled: true,
          requested: 400,
          target: '6',
        ).error,
        startsWith('Enter an advance amount greater than zero'),
      );
    });

    test('new money defaults to the rest of each due and needs a source', () {
      final c = pastDueClearance(
        parts,
        const {},
        const {},
        hasConfiguredSources: true,
        sourceIds: {7},
        modeIds: const {},
      );
      expect(c.externalTotal, 800);
      expect(c.error, 'Select a payment source.');
      expect(c.items, isEmpty);

      final paid = pastDueClearance(
        parts,
        {
          11: const DuePayment(sourceId: 7),
          12: const DuePayment(sourceId: 7, amount: '100'),
        },
        const {},
        hasConfiguredSources: true,
        sourceIds: {7},
        modeIds: const {},
      );
      expect(paid.error, isNull);
      expect(paid.totalClearing, 600);
      expect(paid.remainingDue, 200);
      expect(paid.items.last, {
        'parentInvoiceId': 1,
        'invoiceId': 12,
        'billingEntityId': 6,
        'amount': 100.0,
        'expectedBalanceDue': 300.0,
        'advanceAmount': 0.0,
        'paymentSourceId': 7,
      });
    });

    test('advance alone can settle a part without a source', () {
      final c = pastDueClearance(
        [_part(12, 300, entity: 6)],
        const {},
        {12: 300},
        hasConfiguredSources: false,
        sourceIds: const {},
        modeIds: {1},
      );
      expect(c.error, isNull);
      expect(c.externalTotal, 0);
      expect(c.items.single, {
        'parentInvoiceId': 1,
        'invoiceId': 12,
        'billingEntityId': 6,
        'amount': 300.0,
        'expectedBalanceDue': 300.0,
        'advanceAmount': 300.0,
      });
    });

    test('more than the due is refused', () {
      final c = pastDueClearance(
        [_part(12, 300, entity: 6)],
        {12: const DuePayment(modeId: 1, amount: '301')},
        const {},
        hasConfiguredSources: false,
        sourceIds: const {},
        modeIds: {1},
      );
      expect(c.error, startsWith('Enter a payment from ₹0.00 to ₹300.00'));
    });
  });
}
