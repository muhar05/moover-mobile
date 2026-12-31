import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/themes/theme.dart';
import '../login/login_screen.dart' show demoDriverName, demoEmployeeId;
import '../login/session.dart';
import '../trip/trip_store.dart';

typedef Trip = ({
  String number,
  String date,
  String time,
  String route,
  String? address,
  String? passengers,
  String status,
  StatusTone tone,
});

const tripsToday = <Trip>[
  (
    number: 'TRP-20261009-0001',
    date: '9 Okt 2026',
    time: '09.30 WIB',
    route: 'Kantor Pusat → Kantor Cabang (contoh)',
    address: 'Jl. Contoh Raya No. 10, Jakarta Selatan (contoh)',
    passengers: '2 penumpang',
    status: 'Terjadwal',
    tone: StatusTone.neutral,
  ),
  (
    number: 'TRP-20261009-0002',
    date: '9 Okt 2026',
    time: '13.00 WIB',
    route: 'Kantor Cabang → Kantor Pusat (contoh)',
    address: 'Jl. Contoh Utama No. 1, Jakarta Pusat (contoh)',
    passengers: '1 penumpang',
    status: 'Terjadwal',
    tone: StatusTone.neutral,
  ),
];

final extraTrips = ValueNotifier<List<Trip>>(const []);

List<Trip> todayTrips() => tripsOnServer
    ? serverTrips.value?.today ?? const []
    : [...tripsToday, ...extraTrips.value];

const dailyTripTarget = 30;

const tripHistory = <Trip>[
  (
    number: 'TRP-20261008-0003',
    date: '8 Okt 2026',
    time: '14.00 WIB',
    route: 'Kantor Pusat → Bandara (contoh)',
    address: null,
    passengers: null,
    status: 'Selesai',
    tone: StatusTone.ok,
  ),
  (
    number: 'TRP-20261008-0001',
    date: '8 Okt 2026',
    time: '08.00 WIB',
    route: 'Kantor Pusat → Kantor Cabang (contoh)',
    address: null,
    passengers: null,
    status: 'Menunggu Feedback',
    tone: StatusTone.warn,
  ),
  (
    number: 'TRP-20261007-0002',
    date: '7 Okt 2026',
    time: '10.00 WIB',
    route: 'Kantor Cabang → Kantor Pusat (contoh)',
    address: null,
    passengers: null,
    status: 'Dibatalkan',
    tone: StatusTone.err,
  ),
];

typedef TripStatus = (String, StatusTone);
const onTrip = ('Dalam Perjalanan', StatusTone.indigo);
const waitingFeedback = ('Menunggu Feedback', StatusTone.warn);
const canceled = ('Dibatalkan', StatusTone.err);

final tripStatus = ValueNotifier<Map<String, TripStatus>>({});

typedef ActiveTrip = ({Trip trip, DateTime startedAt});
final activeTrip = ValueNotifier<ActiveTrip?>(null);

TripStatus statusOf(Trip t) => tripStatus.value[t.number] ?? (t.status, t.tone);

void setTripStatus(Trip t, TripStatus status, [TripResult? result]) {
  if (result != null) tripResults[t.number] = result;
  tripStatus.value = {...tripStatus.value, t.number: status};
  final active = activeTrip.value;
  tripStore.saveState(
    t.number,
    status,
    result,
    active?.trip.number == t.number ? active!.startedAt : null,
  );
}

typedef TripStop = ({
  String name,
  String? address,
  LatLng? point,
  DateTime? arrivedAt,
});

final tripStops = ValueNotifier<Map<String, List<TripStop>>>({});

List<TripStop> stopsOf(Trip t) =>
    tripStops.value[t.number] ??
    [
      (
        name: tripDestination(t),
        address: t.address,
        point: tripPoints[t.number]?.$2,
        arrivedAt: null,
      ),
    ];

void setTripStops(Trip t, List<TripStop> stops) {
  tripStops.value = {...tripStops.value, t.number: stops};
  tripStore.saveStops(t.number, stops);
}

final pickedUp = ValueNotifier<Set<String>>({});

void markPickedUp(Trip t) => pickedUp.value = {...pickedUp.value, t.number};

bool isPickedUp(Trip t) =>
    pickedUp.value.contains(t.number) ||
    stopsOf(t).any((s) => s.arrivedAt != null);

void arriveAt(Trip t, int i) {
  final stops = [...stopsOf(t)];
  stops[i] = (
    name: stops[i].name,
    address: stops[i].address,
    point: stops[i].point,
    arrivedAt: DateTime.now(),
  );
  setTripStops(t, stops);
}

typedef TripReport = ({
  String category,
  String note,
  bool reassign,
  DateTime at,
});

const reportCategories = [
  'Kendaraan bermasalah',
  'Kecelakaan',
  'Kondisi jalan / lalu lintas',
  'Masalah dengan penumpang',
  'Kesehatan driver',
  'Lainnya',
];

final tripReports = ValueNotifier<Map<String, List<TripReport>>>({});

void addTripReport(Trip t, TripReport r) {
  tripReports.value = {
    ...tripReports.value,
    t.number: [...?tripReports.value[t.number], r],
  };
  tripStore.saveReport(t.number, r);
}

typedef TripResult = ({
  String? start,
  String? arrival,
  int? rating,
  String? comment,
  String? reason,
});

final tripResults = <String, TripResult>{
  'TRP-20261008-0003': (
    start: '14.05 WIB',
    arrival: '14.50 WIB',
    rating: 4,
    comment: 'Perjalanan nyaman dan tepat waktu. (contoh)',
    reason: null,
  ),
  'TRP-20261008-0001': (
    start: '08.00 WIB',
    arrival: '08.40 WIB',
    rating: null,
    comment: null,
    reason: null,
  ),
  'TRP-20261007-0002': (
    start: null,
    arrival: null,
    rating: null,
    comment: null,
    reason: 'Jadwal berubah',
  ),
};

List<Trip> pastTrips() {
  final today = [
    for (final t in todayTrips().reversed)
      if (!{'Terjadwal', onTrip.$1}.contains(statusOf(t).$1)) t,
  ];
  final seen = {for (final t in todayTrips()) t.number};
  return [
    ...today,
    for (final t
        in tripsOnServer
            ? serverTrips.value?.history ?? const <Trip>[]
            : tripHistory)
      if (!seen.contains(t.number)) t,
  ];
}

typedef Punch = ({DateTime at, String? photo, LatLng? point});

typedef TimeLog = ({Punch clockIn, Punch clockOut});

final clockIn = ValueNotifier<Punch?>(null);
final clockOut = ValueNotifier<Punch?>(null);

final pastTimeLogs = <TimeLog>[
  (
    clockIn: (at: DateTime(2026, 10, 9, 7, 30), photo: null, point: null),
    clockOut: (at: DateTime(2026, 10, 9, 16, 30), photo: null, point: null),
  ),
  (
    clockIn: (at: DateTime(2026, 10, 8, 7, 55), photo: null, point: null),
    clockOut: (at: DateTime(2026, 10, 8, 14, 30), photo: null, point: null),
  ),
  (
    clockIn: (at: DateTime(2026, 10, 7, 7, 45), photo: null, point: null),
    clockOut: (at: DateTime(2026, 10, 7, 16, 45), photo: null, point: null),
  ),
];

/// Lengkap/Tidak Lengkap dari server per waktu clock-in.
final serverComplete = <DateTime, bool>{};

final serverTimeLogs = ValueNotifier<List<TimeLog>?>(null);

List<TimeLog> timeLogs() {
  final today = switch ((clockIn.value, clockOut.value)) {
    (final i?, final o?) => (clockIn: i, clockOut: o),
    _ => null,
  };
  final past = session.driver != null
      ? serverTimeLogs.value ?? const <TimeLog>[]
      : pastTimeLogs;
  bool sameDay(TimeLog l) =>
      today != null && DateUtils.isSameDay(l.clockIn.at, today.clockIn.at);
  return [
    ?today,
    for (final l in past)
      if (!sameDay(l)) l,
  ];
}

typedef Vehicle = ({String model, String plate, String capacity, String image});

const vehicle = (
  model: 'BYD Sealion 7',
  plate: 'B 1234 XYZ',
  capacity: '6 kursi',
  image: 'assets/images/vehicles/vehicle-placeholder.jpg',
);

typedef Faq = ({String question, String answer});

const faqs = <Faq>[
  (
    question: 'Bagaimana cara clock-in?',
    answer:
        'Di Beranda, ketuk Clock-in, ambil foto wajah di dalam bingkai, lalu '
        'kirim. Clock-out memakai cara yang sama.',
  ),
  (
    question: 'Bagaimana memulai dan mengakhiri trip?',
    answer:
        'Buka trip dari Beranda atau tab Trip, lalu ketuk Mulai trip. Saat '
        'trip berjalan, ketuk Akhiri trip setelah sampai di tujuan terakhir.',
  ),
  (
    question: 'Bisakah saya menambah atau mengubah tujuan?',
    answer:
        'Tujuan bisa ditambah saat trip berjalan lewat Tambah tujuan. '
        'Mengubah atau menghapus tujuan diatur oleh pemesan.',
  ),
  (
    question: 'Bagaimana mengajukan reimburse?',
    answer:
        'Buka tab Reimburse, ketuk Ajukan reimburse, isi kategori, nominal, '
        'dan foto nota, lalu ketuk Kirim pengajuan.',
  ),
  (
    question: 'Saya lupa kata sandi, apa yang harus dilakukan?',
    answer:
        'Akun dibuat oleh admin. Hubungi support melalui menu Hubungi support '
        'di tab Akun.',
  ),
];

typedef SupportContact = ({IconData icon, String label, String value, Uri uri});

final supportContacts = <SupportContact>[
  (
    icon: LucideIcons.messageCircle,
    label: 'WhatsApp',
    value: '+62 812-0000-0000',
    uri: Uri.https('wa.me', '/6281200000000'),
  ),
  (
    icon: LucideIcons.mail,
    label: 'Email',
    value: 'support@moover.example',
    uri: Uri(scheme: 'mailto', path: 'support@moover.example'),
  ),
  (
    icon: LucideIcons.phone,
    label: 'Telepon',
    value: '(021) 000-0000',
    uri: Uri(scheme: 'tel', path: '+62210000000'),
  ),
];

const demoDriverEmail = 'driver.demo@moover.example';

String driverName() => session.driver?.name ?? demoDriverName;
String driverPn() => session.driver?.employeeId ?? demoEmployeeId;
String driverEmail() => session.driver?.email ?? demoDriverEmail;

List<String> _routeParts(Trip t) {
  final parts = t.route.split(' → ');
  assert(parts.length == 2, 'rute mock harus "Asal → Tujuan": ${t.route}');
  return parts;
}

String tripOrigin(Trip t) => _routeParts(t).first;
String tripDestination(Trip t) => _routeParts(t).last;

typedef Passenger = ({String name, String division});

final tripFeedbackQr = <String, String>{};

String feedbackQrOf(Trip t) => tripFeedbackQr[t.number] ?? t.number;

final tripDays = <String, DateTime>{};

final tripPassengers = <String, List<Passenger>>{
  'TRP-20261009-0001': [
    (name: 'Rina Contoh', division: 'IT Development & Operation'),
    (name: 'Dimas Contoh', division: 'Data Operation'),
  ],
  'TRP-20261009-0002': [(name: 'Sari Contoh', division: 'Legal & Governance')],
  'TRP-20261008-0003': [
    (name: 'Andi Contoh', division: 'Business Corporate Marketing'),
  ],
  'TRP-20261008-0001': [
    (name: 'Maya Contoh', division: 'IT Strategy & Business'),
  ],
  'TRP-20261007-0002': [(name: 'Yoga Contoh', division: 'General Affair')],
};

const kantorPusat = LatLng(-6.1865, 106.8340);
const kantorCabang = LatLng(-6.2607, 106.8105);
final tripPoints = <String, (LatLng, LatLng)>{
  'TRP-20261009-0001': (kantorPusat, kantorCabang),
  'TRP-20261009-0002': (kantorCabang, kantorPusat),
};
