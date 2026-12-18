import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_config.dart';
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
    final data = ref.watch(garageDataProvider);
    return CustomersState(customers: data.customers, vehicles: data.vehicles);
  }

  int _nextId(Iterable<int> ids) =>
      ids.fold<int>(0, (m, id) => id > m ? id : m) + 1;

  /// Adds a customer; new ones go to the top of the list.
  Customer addCustomer({
    required String name,
    required String phone,
    String email = '',
    String secondaryPhone = '',
    String gender = '',
    List<String> groups = const [],
    List<CustomerAddress> addresses = const [],
  }) {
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
    state = CustomersState(
      customers: [c, ...state.customers],
      vehicles: state.vehicles,
    );
    return c;
  }

  void updateCustomer(Customer c) => state = CustomersState(
    customers: [for (final x in state.customers) x.id == c.id ? c : x],
    vehicles: state.vehicles,
  );

  void deleteCustomer(int id) => state = CustomersState(
    customers: [...state.customers.where((c) => c.id != id)],
    vehicles: [...state.vehicles.where((v) => v.customerId != id)],
  );

  void deleteVehicle(int id) => state = CustomersState(
    customers: state.customers,
    vehicles: [...state.vehicles.where((v) => v.id != id)],
  );

  /// Edit Vehicle: the basics, and [details] merged into the record.
  Vehicle updateVehicle(
    int id, {
    required String plate,
    required String make,
    required String model,
    required String type,
    Map<String, String> details = const {},
    Map<String, String>? coOwner,
  }) {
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

  Vehicle addVehicle({
    required int customerId,
    required String plate,
    required String make,
    required String model,
    required String type,
    Map<String, String> details = const {},
    Map<String, String>? coOwner,
  }) {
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
