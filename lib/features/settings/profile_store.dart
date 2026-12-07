import 'package:flutter_riverpod/flutter_riverpod.dart';

/// My Profile: the signed-in member's staff page (the web opens
/// `/pr/staff-management/:memberId?from=settings`).
///
/// Mock data until `fetchStaffDetail` and friends are wired; each action
/// names the web call it stands in for.

enum StaffDoc {
  aadhaar('Aadhaar Card'),
  pan('PAN Card'),
  other('Other document');

  const StaffDoc(this.label);
  final String label;
}

/// Day names in the web's order (`ShiftDays`).
const shiftDays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

class Shift {
  const Shift({
    required this.name,
    required this.days,
    required this.start,
    required this.end,
  });

  final String name;

  /// Indexes into [shiftDays].
  final Set<int> days;

  /// Minutes from midnight.
  final int start;
  final int end;
}

class StaffService {
  const StaffService({
    required this.id,
    required this.name,
    required this.category,
    required this.basePrice,
    this.active = false,
    this.price,
  });

  final int id;
  final String name;
  final String category;
  final int basePrice;

  /// Offered by this member (`quickUpdateService` `active`).
  final bool active;

  /// Member's own price; falls back to [basePrice].
  final int? price;

  int get effectivePrice => price ?? basePrice;

  StaffService copyWith({bool? active, int? price}) => StaffService(
    id: id,
    name: name,
    category: category,
    basePrice: basePrice,
    active: active ?? this.active,
    price: price ?? this.price,
  );
}

class Education {
  const Education(this.degree, this.institution, this.startYear, this.endYear);
  final String degree;
  final String institution;
  final int? startYear;

  /// Null while studying ("Present").
  final int? endYear;
}

class Achievement {
  const Achievement(this.title, this.year);
  final String title;
  final String year;
}

enum WorkKind { appointments, inventory, enquiries }

/// One Work History line (appointment, invoice or enquiry).
class WorkEntry {
  const WorkEntry({
    required this.kind,
    required this.at,
    required this.customer,
    this.status = '',
    this.invoice = '',
    this.amount = 0,
    this.contact = '',
  });

  final WorkKind kind;
  final DateTime at;
  final String customer;
  final String status;
  final String invoice;
  final int amount;
  final String contact;
}

/// Gallery tile: a picked image file, or a colour for the mock samples.
class GalleryImage {
  const GalleryImage(this.id, this.color, {this.path});
  final int id;
  final int color;

  /// Local file from the camera or photo library.
  final String? path;
}

class StaffProfile {
  const StaffProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.gender,
    required this.phone,
    required this.address,
    this.expertises = const [],
    this.experience,
    this.license = '',
    this.about = '',
    this.photoPath,
    this.documents = const {},
    this.gallery = const [],
    this.species = const [],
    this.achievements = const [],
    this.educations = const [],
    this.openAllDay = false,
    this.shifts = const [],
  });

  final int id;
  final String name;
  final String email;
  final String role;
  final String gender;
  final String phone;
  final String address;
  final List<String> expertises;

  /// Years.
  final int? experience;
  final String license;
  final String about;

  /// Local profile photo file (`uploadProfileImage` once wired).
  final String? photoPath;

  bool get hasPhoto => photoPath != null;
  final Set<StaffDoc> documents;
  final List<GalleryImage> gallery;
  final List<String> species;
  final List<Achievement> achievements;
  final List<Education> educations;
  final bool openAllDay;
  final List<Shift> shifts;

  bool get isReceptionist => role.toLowerCase().contains('receptionist');

  /// Education shows for clinical roles (`supportsStaffEducation`).
  bool get showsEducation =>
      !isReceptionist &&
      (name.startsWith('Dr') ||
          role.toLowerCase().contains('vet') ||
          role == 'Owner');

  StaffProfile copyWith({
    String? name,
    String? email,
    String? gender,
    String? phone,
    String? address,
    List<String>? expertises,
    int? experience,
    bool clearExperience = false,
    String? license,
    String? about,
    String? photoPath,
    bool clearPhoto = false,
    List<GalleryImage>? gallery,
    List<String>? species,
  }) => StaffProfile(
    id: id,
    name: name ?? this.name,
    email: email ?? this.email,
    role: role,
    gender: gender ?? this.gender,
    phone: phone ?? this.phone,
    address: address ?? this.address,
    expertises: expertises ?? this.expertises,
    experience: clearExperience ? null : experience ?? this.experience,
    license: license ?? this.license,
    about: about ?? this.about,
    photoPath: clearPhoto ? null : photoPath ?? this.photoPath,
    documents: documents,
    gallery: gallery ?? this.gallery,
    species: species ?? this.species,
    achievements: achievements,
    educations: educations,
    openAllDay: openAllDay,
    shifts: shifts,
  );
}

/// Species labels from the web (`speciesLabels`).
const speciesLabels = {
  'Dog': 'Dogs (Canine)',
  'Cat': 'Cats (Felines)',
  'Bird': 'Birds',
  'Exotic': 'Exotic Animals',
};

class ProfileState {
  const ProfileState({
    required this.profile,
    required this.services,
    required this.work,
    required this.workDate,
    this.workKind = WorkKind.appointments,
    this.serviceTab,
  });

  final StaffProfile profile;
  final List<StaffService> services;
  final List<WorkEntry> work;
  final DateTime workDate;
  final WorkKind workKind;

  /// Service category filter; null is "All".
  final String? serviceTab;

  List<String> get serviceCategories =>
      {for (final s in services) s.category}.toList();

  /// Active first, like the web.
  List<StaffService> get visibleServices {
    final list = [
      for (final s in services)
        if (serviceTab == null || s.category == serviceTab) s,
    ];
    list.sort((a, b) => (b.active ? 1 : 0) - (a.active ? 1 : 0));
    return list;
  }

  List<WorkEntry> get workOnDay => [
    for (final w in work)
      if (w.kind == workKind &&
          w.at.year == workDate.year &&
          w.at.month == workDate.month &&
          w.at.day == workDate.day)
        w,
  ]..sort((a, b) => a.at.compareTo(b.at));

  ProfileState copyWith({
    StaffProfile? profile,
    List<StaffService>? services,
    DateTime? workDate,
    WorkKind? workKind,
    String? serviceTab,
    bool allServices = false,
  }) => ProfileState(
    profile: profile ?? this.profile,
    services: services ?? this.services,
    work: work,
    workDate: workDate ?? this.workDate,
    workKind: workKind ?? this.workKind,
    serviceTab: allServices ? null : serviceTab ?? this.serviceTab,
  );
}

class ProfileStore extends Notifier<ProfileState> {
  int _nextId = 500;

  @override
  ProfileState build() => _mock();

  /// `updateStaff` (Edit Information).
  void save(StaffProfile p) => state = state.copyWith(profile: p);

  /// `deleteProfileImage`.
  void removePhoto() =>
      state = state.copyWith(profile: state.profile.copyWith(clearPhoto: true));

  /// `uploadProfileImage`: a photo from the camera or library.
  void setPhoto(String path) =>
      state = state.copyWith(profile: state.profile.copyWith(photoPath: path));

  /// `AppMultiImageUpload`: add, remove and reorder gallery images.
  void addGalleryImages(List<String> paths) {
    if (paths.isEmpty) return;
    state = state.copyWith(
      profile: state.profile.copyWith(
        gallery: [
          ...state.profile.gallery,
          for (final p in paths) GalleryImage(_nextId++, 0xFFE9ECF2, path: p),
        ],
      ),
    );
  }

  void removeGalleryImage(int id) => state = state.copyWith(
    profile: state.profile.copyWith(
      gallery: [
        for (final g in state.profile.gallery)
          if (g.id != id) g,
      ],
    ),
  );

  void moveGalleryImage(int from, int to) {
    final g = [...state.profile.gallery];
    final item = g.removeAt(from);
    g.insert(to > from ? to - 1 : to, item);
    state = state.copyWith(profile: state.profile.copyWith(gallery: g));
  }

  // Connected services (`quickUpdateService`).
  void setServiceTab(String? category) => state = category == null
      ? state.copyWith(allServices: true)
      : state.copyWith(serviceTab: category);

  void toggleService(int id, bool active) =>
      _patchService(id, (s) => s.copyWith(active: active));

  void setServicePrice(int id, int price) =>
      _patchService(id, (s) => s.copyWith(price: price));

  void _patchService(int id, StaffService Function(StaffService) f) =>
      state = state.copyWith(
        services: [for (final s in state.services) s.id == id ? f(s) : s],
      );

  // Work history (`fetchStaffWorkHistory`).
  void setWorkKind(WorkKind k) => state = state.copyWith(workKind: k);

  void setWorkDate(DateTime d) =>
      state = state.copyWith(workDate: DateTime(d.year, d.month, d.day));

  void shiftWorkDate(int days) =>
      setWorkDate(state.workDate.add(Duration(days: days)));
}

final profileStore = NotifierProvider<ProfileStore, ProfileState>(
  ProfileStore.new,
);

// ── Mock data ────────────────────────────────────────────────────────────

ProfileState _mock() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime at(int dayOffset, int h, int m) =>
      today.add(Duration(days: dayOffset, hours: h, minutes: m));

  return ProfileState(
    workDate: today,
    profile: const StaffProfile(
      id: 1042,
      name: 'Dr. Meera Rao',
      email: 'meera.rao@happypaws.in',
      role: 'Owner',
      gender: 'Female',
      phone: '+91 98450 12345',
      address:
          '12, 100 Feet Road, Indiranagar, Bengaluru, Karnataka, '
          '560038, India',
      expertises: ['Small Animal Surgery', 'Dermatology', 'Vaccination'],
      experience: 9,
      license: 'KVC/2016/04821',
      about:
          'Veterinarian and founder of Happy Paws. Loves soft-tissue '
          'surgery and helping anxious pets feel at home.',
      documents: {StaffDoc.aadhaar, StaffDoc.pan},
      gallery: [
        GalleryImage(1, 0xFFB8C4F5),
        GalleryImage(2, 0xFFF5C8B8),
        GalleryImage(3, 0xFFB8E6D0),
      ],
      species: ['Dog', 'Cat', 'Exotic'],
      achievements: [
        Achievement('Best Small Animal Practice, Bengaluru', '2023'),
        Achievement('Fear Free Certified Professional', '2021'),
      ],
      educations: [
        Education(
          'B.V.Sc & A.H.',
          'Veterinary College, Hebbal, Bengaluru',
          2009,
          2014,
        ),
        Education(
          'M.V.Sc (Veterinary Surgery)',
          'Madras Veterinary College, Chennai',
          2014,
          2016,
        ),
      ],
      shifts: [
        Shift(
          name: 'Morning Shift',
          days: {1, 2, 3, 4, 5, 6},
          start: 9 * 60,
          end: 13 * 60 + 30,
        ),
        Shift(
          name: 'Evening Shift',
          days: {1, 2, 3, 4, 5},
          start: 17 * 60,
          end: 20 * 60 + 30,
        ),
      ],
    ),
    services: const [
      StaffService(
        id: 1,
        name: 'General Consultation',
        category: 'Consultation',
        basePrice: 600,
        active: true,
        price: 700,
      ),
      StaffService(
        id: 2,
        name: 'Follow-up Consultation',
        category: 'Consultation',
        basePrice: 300,
        active: true,
      ),
      StaffService(
        id: 3,
        name: 'Rabies Vaccination',
        category: 'Vaccination',
        basePrice: 450,
        active: true,
      ),
      StaffService(
        id: 4,
        name: 'DHPPi Vaccination',
        category: 'Vaccination',
        basePrice: 850,
      ),
      StaffService(
        id: 5,
        name: 'Spay / Neuter',
        category: 'Surgery',
        basePrice: 6500,
        active: true,
        price: 7000,
      ),
      StaffService(
        id: 6,
        name: 'Dental Scaling',
        category: 'Surgery',
        basePrice: 3500,
      ),
      StaffService(
        id: 7,
        name: 'Full Grooming',
        category: 'Grooming',
        basePrice: 1200,
      ),
    ],
    work: [
      WorkEntry(
        kind: WorkKind.appointments,
        at: at(0, 9, 30),
        customer: 'Ananya Sharma',
        status: 'Completed',
      ),
      WorkEntry(
        kind: WorkKind.appointments,
        at: at(0, 11, 15),
        customer: 'Vikram Menon',
        status: 'Created',
      ),
      WorkEntry(
        kind: WorkKind.appointments,
        at: at(0, 17, 45),
        customer: 'Priya Kulkarni',
        status: 'Cancelled',
      ),
      WorkEntry(
        kind: WorkKind.appointments,
        at: at(-1, 10, 0),
        customer: 'Rohan Gupta',
        status: 'Completed',
      ),
      WorkEntry(
        kind: WorkKind.inventory,
        at: at(0, 12, 5),
        customer: 'Ananya Sharma',
        invoice: 'HP-1048',
        amount: 1840,
      ),
      WorkEntry(
        kind: WorkKind.inventory,
        at: at(-1, 18, 20),
        customer: 'Rohan Gupta',
        invoice: 'HP-1046',
        amount: 760,
      ),
      WorkEntry(
        kind: WorkKind.enquiries,
        at: at(0, 15, 10),
        customer: 'Kabir Shah',
        contact: '+91 99001 22334',
      ),
    ],
  );
}
