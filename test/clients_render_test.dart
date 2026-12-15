import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/clients/client_detail_screen.dart';
import 'package:garagerunner_mobile/features/clients/client_sheets.dart';
import 'package:garagerunner_mobile/features/clients/clients_screen.dart';
import 'package:garagerunner_mobile/features/clients/clients_store.dart';
import 'package:garagerunner_mobile/features/clients/pet_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:garagerunner_mobile/core/names.dart';

Future<ProviderContainer> _pump(WidgetTester tester, Widget home) async {
  await initializeDateFormatting('en_IN');
  tester.view.physicalSize = const Size(1084, 2412);
  tester.view.devicePixelRatio = 2.8;
  final container = ProviderContainer();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: AppTheme.light, home: home),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _scroll(WidgetTester tester) async {
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('clients list: tabs, filters, selection, paging', (tester) async {
    final c = await _pump(tester, const Scaffold(body: ClientsScreen()));
    final store = c.read(clientsStore.notifier);
    expect(c.read(clientsStore).visible.length, 20);

    // Pull to refresh: label while pulling, spinner after release.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(CustomScrollView)),
    );
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(find.text('Pull to refresh'), findsOneWidget);
    await gesture.moveBy(const Offset(0, 260));
    await tester.pump();
    expect(find.text('Release to refresh'), findsOneWidget);
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Refreshing…'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Refreshing…'), findsNothing);

    for (final t in ClientTab.values) {
      store.setTab(t);
      await tester.pumpAndSettle();
    }
    store.setGroupTab(c.read(clientsStore).groups.first.id);
    await tester.pumpAndSettle();
    store.setTab(ClientTab.all);

    store.editDraft(
      const ClientFilters(species: {'Dog'}, visits: VisitBucket.lt10),
    );
    store.applyFilters();
    await tester.pumpAndSettle();
    expect(
      c
          .read(clientsStore)
          .filtered
          .every(
            (x) => x.totalVisits < 10 && x.pets.any((p) => p.species == 'Dog'),
          ),
      isTrue,
    );
    store.resetFilters();

    store.toggleSelect(101);
    store.toggleSelect(102);
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await store.addToGroups(c.read(clientsStore).selected, {2});
    expect(c.read(clientsStore).byId(101)!.groupIds.contains(2), isTrue);

    store.loadMore();
    await tester.pumpAndSettle();
    await _scroll(tester);

    // Sheets
    final ctx = tester.element(find.byType(ClientsScreen));
    final ref = ProviderScope.containerOf(ctx);
    expect(ref, c);
  });

  testWidgets('client profile: all tabs and money flows', (tester) async {
    // 32dp status bar: the pinned tabs must stop below it.
    tester.view.padding = const FakeViewPadding(top: 32 * 2.8);
    addTearDown(tester.view.resetPadding);
    final c = await _pump(tester, const ClientDetailScreen(clientId: 101));
    final store = c.read(clientsStore.notifier);
    final restY = tester.getTopLeft(find.text('Overview')).dy;
    expect(restY, greaterThan(32));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -150));
    await tester.pumpAndSettle();
    await _scroll(tester);
    expect(tester.getTopLeft(find.text('Overview')).dy, greaterThan(32 + 12));

    // Deep in Overview, switch to the shorter Pets tab: the page eases to
    // its end (no spring past it) and the tab row stays on screen.
    await tester.tap(find.text('Pets (2)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    final pos = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(pos.pixels, lessThanOrEqualTo(pos.maxScrollExtent + 0.5));
    expect(tester.getTopLeft(find.text('Overview')).dy, greaterThan(32));
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    for (final tab in ['Client Activity', 'Pets (2)']) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 6000));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      await _scroll(tester);
    }

    final due = c.read(clientsStore).byId(101)!.due;
    store.addAdvance(
      101,
      amount: 1000,
      source: 'UPI',
      clearances: {'INV-1042': 750},
    );
    final after = c.read(clientsStore).byId(101)!;
    expect(after.due, closeTo(due - 750, 0.01));
    expect(after.advanceBalance, closeTo(250, 0.01));

    store.saveAddress(
      101,
      const Address(
        id: 1,
        line1: 'A',
        city: 'Pune',
        state: 'MH',
        pincode: '411001',
        primary: true,
      ),
    );
    expect(
      c.read(clientsStore).byId(101)!.addresses.where((a) => a.primary).length,
      1,
    );
    await tester.pumpAndSettle();
  });

  testWidgets('pet profile: every tab and pet actions', (tester) async {
    // 32dp status bar: the sticky chips must stop below it.
    tester.view.padding = const FakeViewPadding(top: 32 * 2.8);
    addTearDown(tester.view.resetPadding);
    final c = await _pump(
      tester,
      const PetDetailScreen(clientId: 101, petId: 11),
    );
    await _scroll(tester);
    expect(tester.getTopLeft(find.text('Pet Profile')).dy, greaterThan(32));

    // Deep in the profile, switch tabs: the chips stay on screen and the
    // page settles within its content.
    await tester.tap(find.text('Appointment History'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    final pos = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(pos.pixels, lessThanOrEqualTo(pos.maxScrollExtent + 0.5));
    expect(tester.getTopLeft(find.text('Pet Profile')).dy, greaterThan(32));
    expect(c.read(draftStore('pet-view-11'))['tab'], 1);
    for (var t = 0; t < PetDetailScreen.tabs.length; t++) {
      c.read(draftStore('pet-view-11').notifier).set('tab', t);
      await tester.pumpAndSettle();
      await _scroll(tester);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 6000));
      await tester.pumpAndSettle();
    }
    final store = c.read(clientsStore.notifier);
    store.setDeceased(101, 11, deceased: true, on: DateTime(2026, 1, 1));
    await tester.pumpAndSettle();
    expect(find.text('Record Walk-In'), findsNothing);
    store.transferPet(101, 12, 102);
    expect(c.read(clientsStore).byId(102)!.pets.any((p) => p.id == 12), isTrue);
  });

  testWidgets('the filter sheet picks breeds inline and applies', (
    tester,
  ) async {
    final c = await _pump(tester, const Scaffold(body: ClientsScreen()));
    final species = c.read(clientsStore).allSpecies.first;
    final breed = c.read(clientsStore).breedsFor({species}).first;
    await tester.tap(find.byIcon(LucideIcons.slidersHorizontal));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Client Filters'), findsOneWidget);
    expect(find.text('Pick a species above to choose breeds.'), findsOneWidget);

    await tester.tap(find.text(titleName(species)).first);
    await tester.pumpAndSettle();
    expect(find.text('Pick a species above to choose breeds.'), findsNothing);
    await tester.tap(find.text(titleName(breed)).last);
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    // Still one sheet: the breeds are picked inside it.
    expect(find.byType(BottomSheet), findsOneWidget);

    await tester.ensureVisible(find.text('<10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('<10'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Apply Filters'));
    await tester.tap(find.text('Apply Filters'));
    await tester.pumpAndSettle();
    final f = c.read(clientsStore).filters;
    expect(f.species, {species});
    expect(f.breeds, {breed});
    expect(f.visits, VisitBucket.lt10);
    expect(tester.takeException(), isNull);
  });

  testWidgets('form sheets render without overflow', (tester) async {
    await _pump(tester, const Scaffold(body: ClientsScreen()));
    final ctx = tester.element(find.byType(ClientsScreen));
    late WidgetRef ref;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: ProviderScope.containerOf(ctx),
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Consumer(
              builder: (context, r, _) {
                ref = r;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      ),
    );
    final sheetCtx = tester.element(find.byType(SizedBox).last);
    final sheets = <void Function()>[
      () => openFiltersSheet(sheetCtx, ref),
      () => openAdvanceSheet(sheetCtx, ref, 101),
      () => openAddToGroupSheet(sheetCtx, ref, {101}),
      () => openGroupForm(sheetCtx, ref),
      () => openClientForm(sheetCtx, ref),
      () => openAddressForm(sheetCtx, ref, 101),
      () => openPetForm(sheetCtx, ref, 101),
      () => openAdvanceHistory(sheetCtx, ref, 102),
      () => openClearDuesSheet(sheetCtx, ref, 101),
      () => openImportSheet(sheetCtx, 'Import Clients', 'Upload a sheet.'),
    ];
    for (final open in sheets) {
      open();
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    }
    // Balance-out rows in the advance sheet.
    openAdvanceSheet(sheetCtx, ref, 101);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Balance out'));
    await tester.pumpAndSettle();
    expect(find.text('INV-1042'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Pet form: species and breed dropdowns open the picker sheet.
    final before = ref.read(clientsStore).byId(101)!.pets.length;
    openPetForm(sheetCtx, ref, 101);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Coco');
    await tester.tap(find.text('Dog').last);
    await tester.pumpAndSettle();
    expect(find.text('5 OPTIONS'), findsOneWidget);
    await tester.tap(find.text('Cat').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Cat breed'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'pers');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Persian').last);
    await tester.pumpAndSettle();
    expect(find.text('Cat · Persian'), findsOneWidget);
    await tester.tap(find.text('Add Pet'));
    await tester.pumpAndSettle();
    final pets = ref.read(clientsStore).byId(101)!.pets;
    expect(pets.length, before + 1);
    expect(pets.last.breed, 'Persian');
  });

  testWidgets('client card keeps pets and "+N more" on one line', (
    tester,
  ) async {
    Pet pet(int id, String name) => Pet(
      id: id,
      name: name,
      species: 'Dog',
      breed: 'Bernese Mountain Dog',
      sex: 'Male',
      dob: DateTime(2020),
      weightKg: 30,
      color: '',
      avatar: const Color(0xFFEEEEEE),
    );
    final c = Client(
      id: 1,
      name: 'Meenakshi Sundaram Venkataraman',
      phone: '9000000001',
      isAppUser: true,
      isHighPaying: true,
      isPriority: true,
      createdAt: DateTime(2024),
      pets: [
        pet(1, 'Bella Maximiliana'),
        pet(2, 'Google the Great'),
        pet(3, 'Coco'),
        pet(4, 'Max'),
      ],
    );
    await _pump(
      tester,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [ClientCard(client: c)],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final more = tester.getCenter(find.text('+2 more'));
    final first = tester.getCenter(find.text('Bella Maximiliana'));
    expect((more.dy - first.dy).abs(), lessThan(12));
  });
}
