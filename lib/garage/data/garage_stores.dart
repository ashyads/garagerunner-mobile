import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_config.dart';
import 'customers_api.dart';
import 'garage_api.dart';
import 'garage_data.dart';
import 'garage_models.dart';
import 'job_board_store.dart';
import 'jobs_api.dart';

/// Customers and their vehicles: the sample records plus any added in the
/// app. In memory, like the dashboard's sample data.
class CustomersState {
  const CustomersState({required this.customers, required this.vehicles});

  final List<Customer> customers;
  final List<Vehicle> vehicles;

  Customer? customer(int id) => customers.where((c) => c.id == id).firstOrNull;

  Customer? customerNamed(String name) => customers
      .where((c) => c.name.toLowerCase() == name.toLowerCase())
      .firstOrNull;

  List<Vehicle> vehiclesOf(int customerId) => [
    for (final v in vehicles)
      if (v.customerId == customerId) v,
  ];
}

class CustomersStore extends Notifier<CustomersState> {
  @override
  CustomersState build() {
    if (ref.watch(garageApiProvider) != null) {
      Future.microtask(reload);
      return const CustomersState(customers: [], vehicles: []);
    }
    final data = ref.watch(garageDataProvider);
    return CustomersState(customers: data.customers, vehicles: data.vehicles);
  }

  GarageApi? get _api => ref.read(garageApiProvider);

  /// Loads customers and vehicles from the server again (real sessions).
  Future<void> reload() async {
    final api = _api;
    if (api == null) return;
    try {
      final all = {'limit': 200};
      final cs = await api.page(
        GarageEndpoints.customers,
        customerFromApi,
        query: all,
      );
      final vs = await api.page(
        GarageEndpoints.vehicles,
        vehicleFromApi,
        query: all,
      );
      state = CustomersState(customers: cs.items, vehicles: vs.items);
    } on Exception catch (e) {
      ref.read(jobBoardError.notifier).say('$e');
    }
  }

  /// After a save on the server: the lists, and the job cards, which carry
  /// customer and vehicle names.
  Future<void> _refresh() async {
    await reload();
    await ref.read(jobCardsStore.notifier).reload();
  }

  int _nextId(Iterable<int> ids) =>
      ids.fold<int>(0, (m, id) => id > m ? id : m) + 1;

  /// Adds a customer; new ones go to the top of the list. On the server in
  /// a real session, which numbers them.
  Future<Customer> addCustomer({
    required String name,
    required String phone,
    String email = '',
    String secondaryPhone = '',
    String gender = '',
    List<String> groups = const [],
    List<CustomerAddress> addresses = const [],
  }) async {
    final c = Customer(
      id: _nextId(state.customers.map((c) => c.id)),
      name: name,
      phone: phone,
      email: email,
      secondaryPhone: secondaryPhone,
      gender: gender,
      groups: groups,
      addresses: addresses,
      createdOn: DateFormat('dd MMM yyyy').format(DateTime.now()),
    );
    final api = _api;
    if (api != null) {
      final saved = await api.post(
        GarageEndpoints.customers,
        customerToApi(c),
        (j) => customerFromApi(Map<String, dynamic>.from(j! as Map)),
      );
      await reload();
      return saved;
    }
    state = CustomersState(
      customers: [c, ...state.customers],
      vehicles: state.vehicles,
    );
    return c;
  }

  Future<void> updateCustomer(Customer c) async {
    final api = _api;
    if (api != null) {
      await api.patch(
        GarageEndpoints.customer('${c.id}'),
        customerToApi(c),
        (_) {},
      );
      await _refresh();
      return;
    }
    state = CustomersState(
      customers: [for (final x in state.customers) x.id == c.id ? c : x],
      vehicles: state.vehicles,
    );
  }

  Future<void> deleteCustomer(int id) async {
    final api = _api;
    if (api != null) {
      await api.delete(GarageEndpoints.customer('$id'));
      await _refresh();
      return;
    }
    state = CustomersState(
      customers: [...state.customers.where((c) => c.id != id)],
      vehicles: [...state.vehicles.where((v) => v.customerId != id)],
    );
  }

  Future<void> deleteVehicle(int id) async {
    final api = _api;
    if (api != null) {
      await api.delete(GarageEndpoints.vehicle('$id'));
      await _refresh();
      return;
    }
    state = CustomersState(
      customers: state.customers,
      vehicles: [...state.vehicles.where((v) => v.id != id)],
    );
  }

  /// Edit Vehicle: the basics, and [details] merged into the record.
  Future<Vehicle> updateVehicle(
    int id, {
    required String plate,
    required String make,
    required String model,
    required String type,
    Map<String, String> details = const {},
    Map<String, String>? coOwner,
  }) async {
    final api = _api;
    if (api != null) {
      final saved = await api.patch(
        GarageEndpoints.vehicle('$id'),
        vehicleToApi(
          type: type,
          plate: plate,
          make: make,
          model: model,
          details: details,
          coOwner: coOwner,
        ),
        (j) => vehicleFromApi(Map<String, dynamic>.from(j! as Map)),
      );
      await _refresh();
      return saved;
    }
    final old = state.vehicles.firstWhere((v) => v.id == id);
    final km = int.tryParse(details['odometer'] ?? '');
    final v = Vehicle(
      id: id,
      customerId: old.customerId,
      plate: plate,
      make: make,
      model: model,
      type: vehicleTypeOf(type),
      odometer: km ?? old.odometer,
      raw: {
        ...old.raw,
        for (final d in details.entries)
          if (d.key != 'odometer') d.key: d.value,
        'coOwner': ?_coOwnerRecord(coOwner, old.raw['coOwner']),
      }..removeWhere((k, v) => k == 'coOwner' && coOwner == null),
    );
    state = CustomersState(
      customers: state.customers,
      vehicles: [for (final x in state.vehicles) x.id == id ? v : x],
    );
    return v;
  }

  Future<Vehicle> addVehicle({
    required int customerId,
    required String plate,
    required String make,
    required String model,
    required String type,
    Map<String, String> details = const {},
    Map<String, String>? coOwner,
  }) async {
    final api = _api;
    if (api != null) {
      final saved = await api.post(
        GarageEndpoints.vehicles,
        {
          ...vehicleToApi(
            type: type,
            plate: plate,
            make: make,
            model: model,
            details: details,
            coOwner: coOwner,
          ),
          'customer_id': '$customerId',
        },
        (j) => vehicleFromApi(Map<String, dynamic>.from(j! as Map)),
      );
      await reload();
      return saved;
    }
    final v = Vehicle(
      id: _nextId(state.vehicles.map((v) => v.id)),
      customerId: customerId,
      plate: plate,
      make: make,
      model: model,
      type: vehicleTypeOf(type),
      odometer: int.tryParse(details['odometer'] ?? ''),
      raw: {
        for (final d in details.entries)
          if (d.key != 'odometer' && d.value.isNotEmpty) d.key: d.value,
        'coOwner': ?_coOwnerRecord(coOwner, null),
      },
    );
    state = CustomersState(
      customers: state.customers,
      vehicles: [...state.vehicles, v],
    );
    return v;
  }
}

/// The co-owner as vehicle records keep it (the web's `coOwner`): the
/// phone as "+91 98765 43210", and the date it was first added.
Map<String, String>? _coOwnerRecord(Map<String, String>? c, Object? old) {
  if (c == null) return null;
  final p = c['phone'] ?? '';
  final created = old is Map ? '${old['createdOn'] ?? ''}' : '';
  return {
    ...c,
    'phone': p.length == 10 ? '+91 ${p.substring(0, 5)} ${p.substring(5)}' : p,
    'createdOn': created.isNotEmpty
        ? created
        : DateFormat('d MMM yyyy').format(DateTime.now()),
  };
}

final customersStore = NotifierProvider<CustomersStore, CustomersState>(
  CustomersStore.new,
);

/// The Job Cards list, newest first. New Job Card adds to the front.
/// Every job card, newest first: from the server when there is one, else
/// the sample list, in memory.
class JobCardsStore extends Notifier<List<JobCard>> {
  @override
  List<JobCard> build() {
    if (ref.watch(garageApiProvider) != null) {
      Future.microtask(reload);
      return const [];
    }
    return ref.watch(garageDataProvider).jobCards;
  }

  /// Loads the list from the server again.
  Future<void> reload() async {
    final api = ref.read(garageApiProvider);
    if (api == null) return;
    try {
      final page = await api.page(
        GarageEndpoints.jobCards,
        jobCardFromApi,
        query: {'limit': 200},
      );
      state = page.items;
    } on Exception catch (e) {
      ref.read(jobBoardError.notifier).say('$e');
    }
  }

  /// The next job card number, e.g. "JC-008" (`nextJobCardNo`).
  String nextNo() {
    final n = state.fold<int>(0, (m, j) {
      final v = int.tryParse(j.id.replaceAll(RegExp(r'\D'), '')) ?? 0;
      return v > m ? v : m;
    });
    return 'JC-${(n + 1).toString().padLeft(3, '0')}';
  }

  JobCard create({
    required String vehicle,
    required String plate,
    required String customer,
    required String service,
    required String manager,
    required String estimatedCost,
    required JobPriority priority,
    DateTime? now,
  }) {
    final time = DateFormat('h:mm a').format(now ?? DateTime.now());
    final card = JobCard(
      id: nextNo(),
      vehicle: vehicle,
      plate: plate,
      customer: customer,
      service: service,
      manager: manager,
      estimatedCost: estimatedCost,
      createdAt: 'Today, $time',
      priority: priority,
      status: JobCardStatus.received,
    );
    state = [card, ...state];
    return card;
  }

  /// Opens a job card ([id] null) or saves changes to one, on the server.
  /// Null in a sample session (the caller keeps it in memory). The lists,
  /// the board and Today's numbers reload after.
  Future<JobCard?> saveOnServer(Map<String, dynamic> body, {String? id}) async {
    final api = ref.read(garageApiProvider);
    if (api == null) return null;
    JobCard parse(Object? j) =>
        jobCardFromApi(Map<String, dynamic>.from(j! as Map));
    final card = id == null
        ? await api.post(GarageEndpoints.jobCards, body, parse)
        : await api.patch(GarageEndpoints.jobCard(id), body, parse);
    ref.invalidate(todayNumbersProvider);
    await Future.wait([
      reload(),
      ref.read(jobBoardStore.notifier).reload(),
      ref.read(customersStore.notifier).reload(),
    ]);
    return card;
  }

  /// Writes a row back. A new status is sent to the server, when there is
  /// one; the board and Today follow.
  void update(JobCard card) {
    final before = state.where((j) => j.id == card.id).firstOrNull;
    state = [for (final j in state) j.id == card.id ? card : j];
    if (before != null && before.status != card.status) {
      sendJobMove(ref, card.id, card.status.stage, cards: this);
    }
  }
}

final jobCardsStore = NotifierProvider<JobCardsStore, List<JobCard>>(
  JobCardsStore.new,
);
