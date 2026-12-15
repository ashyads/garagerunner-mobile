import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_store.dart';
import 'package:garagerunner_mobile/features/returns/returns_api.dart';
import 'package:garagerunner_mobile/garage/checkout/garage_checkout.dart';
import 'package:garagerunner_mobile/garage/data/garage_stores.dart';
import 'package:garagerunner_mobile/garage/inventory/inventory_data.dart';
import 'package:garagerunner_mobile/garage/inventory/procurement_data.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_invoices.dart';
import 'package:garagerunner_mobile/garage/returns/garage_returns.dart';
import 'package:garagerunner_mobile/garage/today/estimate_data.dart';

import 'support/garage_data.dart';

// Master Inventory is the one source of parts: checkout sells what it
// lists, bills take stock, and returns move it both ways.

ProviderContainer _container() => ProviderContainer(
  overrides: [
    garageDataOverride,
    checkoutSeedProvider.overrideWith((ref) => ref.watch(garageCheckoutSeed)),
    returnsApiProvider.overrideWith((ref) => ref.watch(garageReturnsApi)),
  ],
);

double _onHand(ProviderContainer c, String batchId) =>
    c.read(inventoryStore).batches.firstWhere((b) => b.id == batchId).current;

void main() {
  test('checkout lists the parts on sale in Master Inventory', () {
    final c = _container();
    addTearDown(c.dispose);
    final parts = {
      for (final i in c.read(checkoutStore).catalog)
        if (i.type == ItemType.product) i.name: i,
    };
    // P-10 is only in inventory; P-14 is Sale OFF; P-15 is archived.
    expect(parts.keys, contains('Spark plug iridium (set of 4)'));
    expect(parts.keys, isNot(contains('Headlamp bulb H4 12V')));
    expect(parts.keys.where((n) => n.startsWith('Coolant green')), isEmpty);
    // Stock on hand across batches (38 + 2), pieces, with the box size.
    final filter = parts['Oil Filter']!;
    expect(filter.stock, 40);
    expect(filter.unit, 'Piece');
    expect(filter.unitsPerPack, 10);
    expect(filter.packUnit, 'Box');
    // Labour stays.
    expect(
      c.read(checkoutStore).catalog.where((i) => i.type == ItemType.service),
      isNotEmpty,
    );

    // Archiving a part takes it out of the open form's search.
    c.read(inventoryStore.notifier).setArchived({'P-10'}, true);
    expect(
      c.read(checkoutStore).catalog.any((i) => i.name.startsWith('Spark')),
      isFalse,
    );
    // Estimates quote the same parts.
    expect(
      c.read(workshopCatalogProvider).where((x) => x.kind == 'part').length,
      c.read(inventoryStore).sellable.length,
    );
  });

  test(
    'a bill takes stock, earliest expiry first; a return puts it back',
    () async {
      final c = _container();
      addTearDown(c.dispose);
      final store = c.read(checkoutStore.notifier);
      final v = c.read(customersStore).vehicles.first;
      store.startFor(customerId: '${v.customerId}', vehicleId: v.id);

      final coolant = c
          .read(checkoutStore)
          .catalog
          .firstWhere((i) => i.name == 'Coolant (1 L)');
      expect(coolant.stock, 22);

      // A draft takes nothing.
      store.addItem(coolant, ledgerId: 1);
      final line = c.read(checkoutStore).items.single;
      store.updateItem(line.id, (i) => i.copyWith(qty: 3));
      expect((await store.generate(draft: true)).error, isNull);
      expect(_onHand(c, 'O-P-08'), 2);
      expect(_onHand(c, 'B-5'), 20);

      // Generated: 3 bottles, 2 off the batch expiring first, 1 off the next.
      store.startFor(customerId: '${v.customerId}', vehicleId: v.id);
      store.addItem(coolant, ledgerId: 1);
      final again = c.read(checkoutStore).items.single;
      store.updateItem(again.id, (i) => i.copyWith(qty: 3));
      store.selectPaymentMode(1, 1);
      final res = await store.generate();
      expect(res.error, isNull);
      expect(_onHand(c, 'O-P-08'), 0);
      expect(_onHand(c, 'B-5'), 19);
      final bill = c.read(garageBillsStore).first;
      expect(bill.draft, isFalse);
      expect(bill.lines.single.itemId, 'P-08');
      expect(bill.lines.single.qty, 3);
      // The open form's search shows the new stock.
      expect(
        c
            .read(checkoutStore)
            .catalog
            .firstWhere((i) => i.name == 'Coolant (1 L)')
            .stock,
        19,
      );

      // One comes back to sell again: onto the batch it left.
      final api = c.read(returnsApiProvider)!;
      final inv = await api.returnInvoice('local', bill.id);
      expect(inv.items.single.batches.single.number, 'CLT-2608-G');
      await api.createClientReturn('local', {
        'invoiceId': bill.id,
        'returnDate': '2026-12-06',
        'action': 'NO_REFUND',
        'reason': 'Not needed',
        'restockSellable': true,
        'refundPayments': const [],
        'items': [
          {'invoiceDetailId': 1, 'quantity': 1, 'unitRefund': 0},
        ],
      });
      expect(_onHand(c, 'O-P-08'), 1);
      expect(_onHand(c, 'B-5'), 19);

      // A damaged return doesn't go back on the shelf.
      await api.createClientReturn('local', {
        'invoiceId': bill.id,
        'returnDate': '2026-12-06',
        'action': 'NO_REFUND',
        'reason': 'Damaged',
        'restockSellable': false,
        'refundPayments': const [],
        'items': [
          {'invoiceDetailId': 1, 'quantity': 1, 'unitRefund': 0},
        ],
      });
      expect(_onHand(c, 'O-P-08'), 1);
    },
  );

  test('a GRN posted on the phone can go back to the supplier', () async {
    final c = _container();
    addTearDown(c.dispose);
    final p = c.read(procurementProvider);
    final prod = p.inv.product('P-02')!;
    final g = c
        .read(procurementStore.notifier)
        .saveGrn(
          GrnInput(
            supplierId: 2,
            date: '2026-12-06',
            invoiceNo: 'MF-9',
            purchaseDate: '2026-12-06',
            overallDiscount: 0,
            lines: [
              GrnLineInput(
                productId: prod.id,
                batchNo: 'FLT-2612-Z',
                purchaseUom: prod.packUom,
                purchaseFactor: prod.unitsPerPack,
                paidUnits: 20,
                freeUnits: 0,
                cost: 210,
                mrp: prod.mrp,
                sale: prod.selling,
                discount: 0,
                gst: prod.gst,
                rateMode: 'EXCLUSIVE',
              ),
            ],
          ),
          draft: false,
        );
    final api = c.read(returnsApiProvider)!;
    expect((await api.grns('local')).map((x) => x.id), contains(g.id));
    final batch = (await api.grnBatches('local', g.id)).single;
    expect(batch.batchNumber, 'FLT-2612-Z');
    expect(batch.returnable, 20);

    await api.createSupplierReturn('local', {
      'grnId': g.id,
      'returnDate': '2026-12-06',
      'settlement': 'DEBIT_NOTE',
      'reason': 'Quality concern',
      'items': [
        {'grnItemId': batch.grnItemId, 'batchId': batch.batchId, 'quantity': 4},
      ],
    });
    // Off the batch's stock, and no more can go back than is left.
    expect(_onHand(c, 'B-${batch.batchId}'), 16);
    expect((await api.grnBatches('local', g.id)).single.returnable, 16);
    // The sample GRN's returnable still counts the sample's returns.
    final pads = (await api.grnBatches(
      'local',
      118,
    )).firstWhere((b) => b.product.startsWith('Front brake'));
    expect(pads.returnable, 8);
  });
}
