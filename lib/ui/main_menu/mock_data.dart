import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/themes/theme.dart';
import '../login/login_screen.dart' show demoDriverName, demoEmployeeId;
import '../login/session.dart';
import '../trip/trip_store.dart';

// MOCK/DEMO, bukan data server. Label §4.7, tone Lampiran A.2, format D4.
typedef Trip = ({
  // Format nomor TRP-YYYYMMDD-NNNN dari mock web (belum Terverifikasi).
  String number,
  String date,
  String time,
  String route,
  // Alamat tujuan, hanya di jadwal hari ini (V2.1 Home). Fiktif.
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

/// Trip tambahan Tipe A dari S11, disimpan di SQLite ([tripStore]).
final extraTrips = ValueNotifier<List<Trip>>(const []);

/// Jadwal hari ini. Login: dari server (belum dimuat = kosong, bukan data
/// contoh); tanpa sesi (tes): jadwal mock lalu trip tambahan.
List<Trip> todayTrips() => tripsOnServer
    ? serverTrips.value?.today ?? const []
    : [...tripsToday, ...extraTrips.value];

/// MOCK/DEMO: target trip harian di bar Kartu Agenda (pemilik project
/// 2026-11-29, "minimal 30 trip per hari"). Bukan aturan KAK; target nyata
/// Belum ditentukan.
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

// Status simulasi per nomor trip, menimpa mock (pemilik project 2026-10-13).
// On Trip = indigo seperti web (A.2), bukan live V2.1.
// ponytail: ganti dengan data server saat API trip Terverifikasi.
typedef TripStatus = (String, StatusTone);
const onTrip = ('Dalam Perjalanan', StatusTone.indigo);
const waitingFeedback = ('Menunggu Feedback', StatusTone.warn);
const canceled = ('Dibatalkan', StatusTone.err);

final tripStatus = ValueNotifier<Map<String, TripStatus>>({});

/// Trip berjalan + waktu Start; satu sekaligus: Perlu konfirmasi (Q-B2).
typedef ActiveTrip = ({Trip trip, DateTime startedAt});
final activeTrip = ValueNotifier<ActiveTrip?>(null);

TripStatus statusOf(Trip t) => tripStatus.value[t.number] ?? (t.status, t.tone);

/// Isi [result] dan [activeTrip] dulu: pendengar dan DB membacanya.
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

/// Tujuan trip; [arrivedAt] null = belum tiba. Ditambah saat trip berjalan
/// (S09, pemilik project 2026-10-14, Q-B4); hapus/ubah: Belum ditentukan.
typedef TripStop = ({
  String name,
  String? address,
  LatLng? point,
  DateTime? arrivedAt,
});

/// Tujuan per nomor trip yang pernah diubah; 0 = tujuan awal.
final tripStops = ValueNotifier<Map<String, List<TripStop>>>({});

/// Tujuan berurutan; belum diubah = tujuan awal saja.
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

/// Trip yang penumpangnya sudah dijemput (tombol "Penumpang dijemput",
/// pemilik project 2026-12-24). Mengikuti pola backend: server hanya tahu
/// on_trip; penumpang tidak hadir = lapor kendala "Masalah dengan
/// penumpang". ponytail: lokal, tidak disimpan; app ditutup = tombol muncul
/// lagi. Upgrade: field/status jemput bila backend menambahkannya.
final pickedUp = ValueNotifier<Set<String>>({});

void markPickedUp(Trip t) => pickedUp.value = {...pickedUp.value, t.number};

/// Penumpang dianggap sudah naik: ditandai, atau ada tujuan yang tiba.
bool isPickedUp(Trip t) =>
    pickedUp.value.contains(t.number) ||
    stopsOf(t).any((s) => s.arrivedAt != null);

/// Tandai tujuan ke-[i] tiba sekarang.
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

/// Laporan kendala ke admin (pemilik project 2026-11-24; bukan KAK).
/// [reassign] minta pengganti; konflik KAK §5.4.4: Perlu konfirmasi.
typedef TripReport = ({
  String category,
  String note,
  bool reassign,
  DateTime at,
});

/// Kategori laporan kendala (usulan, Perlu konfirmasi).
const reportCategories = [
  'Kendaraan bermasalah',
  'Kecelakaan',
  'Kondisi jalan / lalu lintas',
  'Masalah dengan penumpang',
  'Kesehatan driver',
  'Lainnya',
];

/// Laporan per nomor trip, terbaru di akhir. Disimpan juga di SQLite.
final tripReports = ValueNotifier<Map<String, List<TripReport>>>({});

void addTripReport(Trip t, TripReport r) {
  tripReports.value = {
    ...tripReports.value,
    t.number: [...?tripReports.value[t.number], r],
  };
  tripStore.saveReport(t.number, r);
}

/// Hasil trip S13 (rating KAK §5.2.1); null = tidak ada/belum.
typedef TripResult = ({
  String? start,
  String? arrival,
  int? rating,
  String? comment,
  String? reason,
});

// ponytail: fiktif; ganti data server saat API trip/feedback Terverifikasi.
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

/// Trip lewat, terbaru dulu: yang sudah lewat hari ini, lalu riwayat
/// (server, atau [tripHistory] tanpa sesi). Riwayat server bisa memuat trip
/// hari ini juga: tidak diulang.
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

/// Satu absensi: waktu + foto bukti (path file HP atau URL server) + lokasi.
/// [photo] null = foto simulasi/contoh; [point] null = tanpa lokasi.
typedef Punch = ({DateTime at, String? photo, LatLng? point});

/// Satu hari di Time Log (S05).
typedef TimeLog = ({Punch clockIn, Punch clockOut});

// Available = clock-in, belum clock-out (2026-10-10, Q-B1/K2). Login:
// dari GET /app/attendance/today (lib/ui/attendance/attendance_api.dart).
final clockIn = ValueNotifier<Punch?>(null);
final clockOut = ValueNotifier<Punch?>(null);

// Riwayat contoh tanpa sesi (tes), terbaru dulu (nilai V2.1). Tanpa foto.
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

/// Riwayat absensi server (GET /app/attendance); null = belum dimuat.
/// Hari tanpa clock-out tidak dimasukkan (Time Log butuh keduanya).
final serverTimeLogs = ValueNotifier<List<TimeLog>?>(null);

/// Hari ini (setelah clock-out) lalu riwayat (server, atau contoh tanpa
/// sesi). Riwayat server sudah memuat hari ini: tidak diulang.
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

// Sumber kendaraan Perlu konfirmasi (Q-B8). Pelat fiktif.
const vehicle = (
  model: 'BYD Sealion 7',
  plate: 'B 1234 XYZ',
  capacity: '6 kursi',
  image: 'assets/images/vehicles/vehicle-placeholder.jpg',
);

typedef Faq = ({String question, String answer});

// MOCK/DEMO: FAQ S20. Konten asli Perlu konfirmasi (Q-B8).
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

// MOCK/DEMO: kontak S21 fiktif (.example RFC 2606). Perlu konfirmasi (Q-B8).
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

// Email fiktif (pemilik project 2026-10-10), domain .example RFC 2606.
const demoDriverEmail = 'driver.demo@moover.example';

/// Identitas driver dari sesi login API (2026-12-08); cadangan demo bila
/// belum ada sesi (tes, data layar lain masih dummy).
String driverName() => session.driver?.name ?? demoDriverName;
String driverPn() => session.driver?.employeeId ?? demoEmployeeId;
String driverEmail() => session.driver?.email ?? demoDriverEmail;

// ponytail: rute mock dipecah di sini; hapus saat asal/tujuan terpisah.
List<String> _routeParts(Trip t) {
  final parts = t.route.split(' → ');
  assert(parts.length == 2, 'rute mock harus "Asal → Tujuan": ${t.route}');
  return parts;
}

String tripOrigin(Trip t) => _routeParts(t).first;
String tripDestination(Trip t) => _routeParts(t).last;

// Titik peta S07/S08 (KAK §9.2), fiktif. ponytail: pindah ke data trip
// saat API Terverifikasi.
/// Penumpang: nama + divisi (KAK §5.1.4–5.1.6, §5.2.2).
typedef Passenger = ({String name, String division});

// Penumpang per trip (pemilik project 2026-11-24), fiktif; jumlah diuji.
// ponytail: seperti [tripPoints]. Kontak penumpang: tidak ada di KAK.
/// Isi QR feedback dari server (`feedback_qr`, terisi saat End Trip);
/// belum ada = nomor trip (isi server saat ini, 2026-12-26).
final tripFeedbackQr = <String, String>{};

String feedbackQrOf(Trip t) => tripFeedbackQr[t.number] ?? t.number;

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
