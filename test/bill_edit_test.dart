import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_store.dart';
import 'package:garagerunner_mobile/features/invoices/invoice_view_store.dart';
import 'package:garagerunner_mobile/features/invoices/invoices_store.dart';
import 'package:garagerunner_mobile/garage/checkout/garage_checkout.dart';
import 'package:garagerunner_mobile/garage/invoices/bill_edit.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_invoices.dart';

import 'support/garage_data.dart';

ProviderContainer _container() => ProviderContainer(
  overrides: [
    garageDataOverride,
    checkoutSeedProvider.overrideWith((ref) => ref.watch(garageCheckoutSeed)),
    invoicesSeedProvider.overrideWith((ref) => ref.watch(garageInvoicesSeed)),
    invoiceViewSeedProvider.overrideWith(
      (ref) => ref.watch(garageInvoiceViewSeed),
    ),
    invoiceEditHistorySeedProvider.overrideWith((ref) {
      final h = ref.watch(billHistoryStore);
      return (id) => h[id] ?? const [];
    }),
  ],
);

GarageBill _bill(ProviderContainer c, String no) =>
    c.read(garageBillsProvider).firstWhere((b) => b.no == no);

void main() {
  test('a bill with a return against it is kept as it is', () {
    final c = _container();
    addTearDown(c.dispose);
    final b = _bill(c, 'CO-1048');
    final view = c.read(garageInvoiceViewSeed)(b.id)!;
    expect(view.flowCanEdit, isFalse);
    expect(view.editNote, contains('return'));
    expect(c.read(billEditor).blockOf(b.id), isNotNull);
  });

  test('an open bill can be edited; the view offers it', () {
    final c = _container();
    addTearDown(c.dispose);
    final b = _bill(c, 'CO-1041');
    final view = c.read(garageInvoiceViewSeed)(b.id)!;
    expect(view.readOnly, isFalse);
    expect(view.flowCanEdit, isTrue);
    expect(view.hasEditHistory, isFalse);
    final row = c
        .read(garageInvoicesSeed)
        .invoices
        .firstWhere((r) => r.id == b.id);
    expect(row.canEdit, isTrue);
  });

  test('opens greyed out, filled in from the bill', () async {
    final c = _container();
    addTearDown(c.dispose);
    final b = _bill(c, 'CO-1041');
    final store = c.read(checkoutStore.notifier);
    await store.loadInvoiceEdit(b.id, number: b.no, locked: true);
    final s = c.read(checkoutStore);
    expect(s.editing!.locked, isTrue);
    expect(s.editing!.number, 'CO-1041');
    expect(s.items, hasLength(b.lines.length));
    expect(
      s.grandTotal + s.editing!.paid.values.fold(0.0, (a, x) => a + x),
      closeTo(b.grand, 0.05),
    );

    store.unlockEdit();
    expect(c.read(checkoutStore).editing!.locked, isFalse);

    // Nothing changed: nothing to save.
    final same = await store.saveEdit();
    expect(same.saved, isFalse);
    expect(same.error, contains('Nothing has changed'));
  });

  test('removing a paid line asks how to give the money back, then saves '
      'with an edit history entry', () async {
    final c = _container();
    addTearDown(c.dispose);
    final b = _bill(c, 'CO-1041');
    final store = c.read(checkoutStore.notifier);
    await store.loadInvoiceEdit(b.id, number: b.no);
    final last = c.read(checkoutStore).items.last;
    store.removeItem(last.id);

    final first = await store.saveEdit();
    expect(first.saved, isFalse);
    final review = first.review!;
    final over = review.entities.firstWhere((e) => e.excess > 0);
    expect(review.changes.map((x) => x.label), contains('Removed'));

    final saved = await store.saveEdit(
      excess: [
        {
          'billingEntityId': over.id,
          'disposition': 'CASH_REFUND',
          'amount': over.excess,
        },
      ],
    );
    expect(saved.error, isNull);
    expect(saved.saved, isTrue);

    final after = _bill(c, 'CO-1041');
    expect(after.id, b.id);
    expect(after.lines, hasLength(b.lines.length - 1));
    expect(after.grand, closeTo(b.grand - over.excess, 0.05));
    expect(after.balance, closeTo(0, 0.05));

    final history = c.read(billHistoryStore)[b.id]!;
    expect(history, hasLength(1));
    expect(history.single.method, 'EDIT_IN_PLACE');
    expect(
      history.single.entities.firstWhere((e) => e.id == over.id).disposition,
      'CASH_REFUND',
    );
    expect(c.read(garageInvoiceViewSeed)(b.id)!.hasEditHistory, isTrue);
  });
}
