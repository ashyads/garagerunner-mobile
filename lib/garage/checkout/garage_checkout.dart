import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/checkout/checkout_entry.dart' show openCheckout;
import '../../features/checkout/checkout_store.dart';
import '../customers/customer_form.dart' show openCustomerForm;
import '../data/garage_api.dart' show garageApiProvider;
import '../data/garage_data.dart';
import '../data/garage_models.dart' show JobCard;
import '../data/garage_stores.dart';
import '../inventory/inventory_data.dart'
    show Batch, inventoryStore, partItemId;
import '../invoices/bill_edit.dart' show billEditor;
import '../invoices/bills_api.dart';
import '../invoices/garage_invoices.dart' show garageBillsStore;
import '../job_cards/job_card_form.dart' show openQuickVehicle;
import '../services/services_data.dart';

// Checkout on the workshop's records: the app's checkout screens (built
// for the clinic) fed with the dashboard's customers, vehicles, billing
// entities, catalog, mechanics and channels (`checkout.ts`). The clinic's
// "pet" is the vehicle here. Invoices stay on the phone until the
// GarageRunner backend is in.

/// The checkout's starting records, from the workshop's data. Rebuilt when
/// customers or vehicles change, so a new customer can be billed at once.
final garageCheckoutSeed = Provider<CheckoutSeed>((ref) {
  final people = ref.watch(customersStore);
  final inv = ref.watch(inventoryStore);
  final raw = ref.watch(garageDataProvider).raw['checkout'] as Map? ?? const {};
  final now = DateTime.now();
  List<Map> list(String k) => [
    for (final x in raw[k] as List? ?? const []) x as Map,
  ];
  String s(Object? x) => x?.toString() ?? '';
  double d(Object? x) => (x as num?)?.toDouble() ?? 0;

  // A real session: ledgers, catalog, mechanics and channels from the
  // server (none while they load); a sample one: the dashboard's samples.
  final server = ref.watch(garageApiProvider) == null
      ? null
      : ref.watch(serverBillingProvider).value;
  final real = server != null;
  final ledgers = <String, int>{};
  final ledgerList = real
      ? [
          for (final l in server.ledgers)
            if (l['active'] != false)
              Ledger(
                ledgerIdOf[s(l['id'])] ?? 1,
                s(l['name']),
                l['gst'] == true,
              ),
        ]
      : [
          for (final (i, l) in list('LEDGERS').indexed)
            if (l['active'] != false)
              Ledger(
                ledgers[s(l['id'])] = i + 1,
                s(l['name']),
                l['gst'] == true,
              ),
        ];

  return CheckoutSeed(
    ledgers: ledgerList,
    customers: [
      for (final c in people.customers)
        Customer(
          id: '${c.id}',
          name: c.name,
          phone: c.phone,
          email: c.email,
          advance: c.stats.advance.toDouble(),
          // One vehicle per "pet": make and model, then plate and fuel.
          pets: [
            for (final v in people.vehiclesOf(c.id))
              Pet(
                v.id,
                v.name,
                formatPlate(v.plate),
                [v.fuel, v.year].where((x) => x.isNotEmpty).join(' · '),
              ),
          ],
          // Real sessions collect old dues on their own bills (Payments)
          dueInvoices: [
            if (c.stats.due > 0 && !real)
              DueInvoice(
                id: 90000 + c.id,
                number: 'CO-${900 + c.id}',
                date: now.subtract(const Duration(days: 18)),
                balanceDue: c.stats.due.toDouble(),
                petName: people.vehiclesOf(c.id).firstOrNull?.name,
              ),
          ],
        ),
    ],
    catalog: real
        ? [
            for (final (i, x) in server.catalog.indexed)
              if (x['active'] != false)
                CatalogItem(
                  name: s(x['name']),
                  type: x['kind'] == 'part'
                      ? ItemType.product
                      : ItemType.service,
                  mrp: _withGst(d(x['mrp']), d(x['gst'])),
                  price: _withGst(d(x['rate']), d(x['gst'])),
                  gst: d(x['gst']),
                  hsn: s(x['hsn_sac'] ?? x['code']),
                  stock: (x['stock'] as num?)?.floor(),
                  unit: x['kind'] == 'part' ? s(x['unit']) : 'job',
                  itemId: serverItemBase + i,
                ),
          ]
        : [
            // Labour from the workshop's service list.
            for (final (i, x) in ref.watch(servicesStore).indexed)
              if (x['kind'] != 'part' && x['active'] != false)
                CatalogItem(
                  name: s(x['name']),
                  type: ItemType.service,
                  // The dashboard's prices are before GST; checkout counts them
                  // with it (as the invoice shows them).
                  mrp: _withGst(d(x['mrp'] ?? x['rate']), d(x['gst'])),
                  price: _withGst(d(x['rate']), d(x['gst'])),
                  gst: d(x['gst']),
                  hsn: s(x['code']),
                  unit: 'job',
                  itemId: labourItemBase + i,
                ),
            // Parts from Master Inventory: on sale, not archived, with the stock
            // on hand. A part in two or more batches with stock lists each one
            // under its name, earliest expiry first, as Furcrew's checkout does;
            // billing takes the picked batch first.
            for (final p in inv.sellable)
              ...() {
                final live = [
                  for (final b in inv.pickOrder(p.id))
                    if (b.current > 0) b,
                ];
                CatalogItem row({Batch? b}) => CatalogItem(
                  name: b == null ? p.name : '${p.name} - ${b.batchNo}',
                  type: ItemType.product,
                  mrp: _withGst(p.mrp, p.gst),
                  price: _withGst(p.selling, p.gst),
                  gst: p.gst,
                  hsn: p.hsn,
                  stock: (b?.current ?? inv.stockOf(p).qty).floor(),
                  unit: p.dispenseUom,
                  unitsPerPack: math.max(1, p.unitsPerPack.round()),
                  packUnit: p.packUom,
                  itemId: partItemId(p),
                  batchId: b == null ? null : inv.keyOf(b),
                  product: b == null ? '' : p.name,
                  batchCount: b == null ? 0 : live.length,
                );
                return live.length < 2
                    ? [row()]
                    : [for (final b in live) row(b: b)];
              }(),
          ],
    staff: [
      for (final (i, m)
          in (real
                  ? server.mechanics.keys.toList()
                  : raw['MECHANICS'] as List? ?? const [])
              .indexed)
        StaffOption(i + 1, '$m'),
    ],
    paymentModes: const [
      PaymentMode(1, 'UPI'),
      PaymentMode(2, 'Cash'),
      PaymentMode(3, 'Card'),
      PaymentMode(4, 'Bank'),
    ],
    channels: real
        ? server.channels
        : [for (final c in raw['CHANNELS'] as List? ?? const []) '$c'],
    onInvoice: real
        ? ref.read(garageBillsStore.notifier).recordOnServer
        : ref.read(garageBillsStore.notifier).record,
    loadEdit: ref.read(billEditor).load,
    reviewEdit: ref.read(billEditor).review,
    onEdit: ref.read(billEditor).save,
    newCustomer: (context, ref) async {
      final c = await openCustomerForm(context, offerJobCard: false);
      return c == null ? null : '${c.id}';
    },
    newVehicle: (context, ref, id) async {
      final owner = ref.read(customersStore).customer(int.tryParse(id) ?? -1);
      if (owner == null) return null;
      return (await openQuickVehicle(context, ref, owner))?.id;
    },
  );
});

/// Labour lines' item ids in checkout: 7000 + their place in `CATALOG`.
const labourItemBase = 7000;

/// Checkout for [customerId] (and their [vehicleId]), from a job card, a
/// customer or a vehicle: the form starts with them picked.
void openGarageCheckout(
  BuildContext context,
  WidgetRef ref, {
  int? customerId,
  int? vehicleId,
  String? jobCard,
}) {
  ref.read(checkoutJobCard.notifier).set(jobCard);
  ref
      .read(checkoutStore.notifier)
      .startFor(
        customerId: customerId == null ? null : '$customerId',
        vehicleId: vehicleId,
      );
  openCheckout(context);
}

/// Checkout for job card [card]: its customer and vehicle picked.
void openJobCheckout(BuildContext context, WidgetRef ref, JobCard card) {
  final people = ref.read(customersStore);
  final owner = people.customerNamed(card.customer);
  String key(String p) =>
      p.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  final vehicle = owner == null
      ? null
      : people
            .vehiclesOf(owner.id)
            .where((v) => key(v.plate) == key(card.plate))
            .firstOrNull;
  openGarageCheckout(
    context,
    ref,
    customerId: owner?.id,
    vehicleId: vehicle?.id,
    // The bill is made for this job card, which then shows as billed
    jobCard: card.id,
  );
}

double _withGst(double rate, double gst) =>
    (rate * (1 + gst / 100) * 100).roundToDouble() / 100;
