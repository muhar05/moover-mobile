import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moover/ui/core/widgets/widgets.dart';
import 'package:moover/ui/main_menu/mock_data.dart';
import 'package:moover/ui/trip/new_trip_screen.dart';
import 'package:moover/ui/trip/trip_detail_screen.dart';
import 'package:moover/ui/trip/trip_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'trip_flow_test.dart' show app, tap;

String firstNumberToday() {
  final n = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return 'TRP-${n.year}${two(n.month)}${two(n.day)}-0001';
}

Future<void> openForm(WidgetTester tester, {double textScale = 1}) async {
  await tester.pumpWidget(app(textScale: textScale));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Trip').last);
  await tester.pumpAndSettle();
  await tap(tester, find.text('Tambah trip baru'));
  expect(find.byType(NewTripScreen), findsOneWidget);
}

/// Scrollable form S11 (Main Menu di bawahnya punya Scrollable sendiri).
Finder formScroll() => find
    .descendant(
      of: find.byType(NewTripScreen),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> reveal(WidgetTester tester, Finder f) async {
  for (final delta in [-200.0, 200.0]) {
    if (f.evaluate().isNotEmpty) break;
    try {
      await tester.scrollUntilVisible(
        f,
        delta,
        scrollable: formScroll(),
        maxScrolls: 10,
      );
    } on StateError {
      // tidak di arah ini
    }
  }
}

/// Isian di bawah [label] (MooverField).
Finder labeled(String label) => find.descendant(
  of: find.widgetWithText(MooverField, label),
  matching: find.byType(TextFormField),
);

Future<void> fill(WidgetTester tester, Map<String, String> values) async {
  for (final MapEntry(:key, :value) in values.entries) {
    final field = labeled(key);
    await reveal(tester, field);
    await tester.enterText(field, value);
  }
}

Future<void> tapInForm(WidgetTester tester, String text) async {
  await reveal(tester, find.text(text));
  await tap(tester, find.text(text));
}

Finder locationField(String label) => labeled(label);

Future<void> pickPoint(WidgetTester tester, String label, Offset by) async {
  await reveal(tester, locationField(label));
  await tap(tester, locationField(label));
  expect(find.byType(LocationPickerScreen), findsOneWidget);
  expect(find.text('© OpenStreetMap'), findsOneWidget);
  await tester.drag(find.byType(FlutterMap), by);
  await tester.pumpAndSettle();
  await tap(tester, find.text('Pilih titik ini'));
  expect(find.byType(LocationPickerScreen), findsNothing);
}

const sample = {'Nama penumpang': 'Penumpang Uji', 'Divisi': 'Divisi Uji'};

/// Geocoding palsu: Kantor Pusat → 'Gedung A', lain → 'Gedung → B'.
final geocoded = <LatLng>[];
Future<String?> fakeGeocode(LatLng p) async {
  geocoded.add(p);
  return p == kantorPusat ? 'Gedung A' : 'Gedung → B';
}

void main() {
  setUp(() {
    geocoded.clear();
    reverseGeocode = fakeGeocode;
    searchPlaces = (_) async => const [];
    tripStatus.value = {};
    activeTrip.value = null;
    clockOut.value = null;
    clockIn.value = (at: DateTime(2030, 1, 2, 7, 5), photo: null, point: null);
  });
  tearDown(() => clockIn.value = null);

  testWidgets('S11: validasi per field, simpan → Jadwal hari ini, S07', (
    tester,
  ) async {
    await openForm(tester);
    await tapInForm(tester, 'Simpan trip');
    for (final e in [
      'Isi nama penumpang.',
      'Isi divisi penumpang.',
      'Pilih lokasi jemput di peta.',
      'Pilih tujuan di peta.',
    ]) {
      await reveal(tester, find.text(e));
      expect(find.text(e), findsOneWidget, reason: e);
    }
    expect(find.byType(NewTripScreen), findsOneWidget);

    await fill(tester, {...sample, 'Divisi': '   '});
    await tapInForm(tester, 'Simpan trip');
    await reveal(tester, find.text('Isi divisi penumpang.'));
    expect(find.text('Isi divisi penumpang.'), findsOneWidget);
    expect(find.text('Isi nama penumpang.'), findsNothing);

    await fill(tester, sample);
    await tapInForm(tester, 'Simpan trip');
    await reveal(tester, find.text('Pilih lokasi jemput di peta.'));
    expect(find.text('Pilih lokasi jemput di peta.'), findsOneWidget);
    expect(find.byType(NewTripScreen), findsOneWidget);

    // Nama lokasi hanya dari peta (koreksi 2026-10-14).
    for (final label in ['Lokasi jemput', 'Tujuan']) {
      await reveal(tester, locationField(label));
      final f = tester.widget<TextField>(
        find.descendant(
          of: locationField(label),
          matching: find.byType(TextField),
        ),
      );
      expect(f.readOnly, isTrue, reason: label);
    }

    await pickPoint(tester, 'Lokasi jemput', Offset.zero);
    expect(find.text('Gedung A'), findsOneWidget);
    expect(find.text('Pilih lokasi jemput di peta.'), findsNothing);
    expect(find.text('Pilih tujuan di peta.'), findsOneWidget);
    // Peta ke kiri-atas → titik ke timur-selatan; rute palsu 1 belokan.
    const bend = LatLng(-6.19, 106.84);
    fetchRoute = (p) async =>
        (line: [p.first, bend, p.last], meters: 1000, seconds: 60);
    expect(find.byType(PolylineLayer), findsNothing); // baru satu titik
    await pickPoint(tester, 'Tujuan', const Offset(-150, -150));
    expect(find.text('Gedung → B'), findsOneWidget);
    expect(find.text('Pilih tujuan di peta.'), findsNothing);
    await reveal(tester, find.byType(PolylineLayer));
    final preview = tester
        .widget<PolylineLayer>(find.byType(PolylineLayer))
        .polylines
        .single
        .points;
    expect(preview, hasLength(3));
    expect(preview[1], bend);
    // Alamat manual opsional (2026-10-14).
    await fill(tester, {
      'Alamat lengkap tujuan (opsional)': '  Jl. Uji No. 7, Lt. 3  ',
    });
    await tapInForm(tester, 'Simpan trip');
    expect(find.byType(NewTripScreen), findsNothing);
    final number = firstNumberToday();
    // D10: tanpa "berhasil".
    expect(
      find.textContaining('$number disimpan di perangkat'),
      findsOneWidget,
    );
    expect(find.textContaining('berhasil'), findsNothing);
    expect(extraTrips.value.single.number, number);
    final (origin, destination) = tripPoints[number]!;
    expect(origin, kantorPusat);
    expect(geocoded, [origin, destination]);
    expect(destination.longitude, greaterThan(kantorPusat.longitude));
    expect(destination.latitude, lessThan(kantorPusat.latitude));

    await tester.tap(find.text('Beranda').last);
    await tester.pumpAndSettle();
    expect(find.text('3 trip'), findsWidgets); // agenda + judul bagian
    final items = tester.widgetList<MooverTripItem>(
      find.byType(MooverTripItem),
    );
    final added = items.last;
    // Panah di isian diganti agar rute tetap "Asal → Tujuan".
    expect(
      (added.destination, added.status, added.passengers),
      ('Gedung - B', 'Terjadwal', 'Penumpang Uji (Divisi Uji)'),
    );

    // Snackbar "disimpan" menutupi kartu terakhir (jadwal di bawah
    // ringkasan, 2026-11-29): tutup dulu, seperti driver menunggunya hilang.
    ScaffoldMessenger.of(tester.element(find.byType(MooverTripItem).last))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tap(tester, find.byType(MooverTripItem).last);
    expect(find.byType(TripDetailScreen), findsOneWidget);
    expect(
      tester
          .widget<PolylineLayer>(find.byType(PolylineLayer))
          .polylines
          .single
          .points,
      [origin, bend, destination],
    );
    expect(find.text(number), findsOneWidget);
    expect(find.text('Gedung A'), findsOneWidget);
    for (final t in ['1 penumpang', 'Penumpang Uji', 'Divisi Uji']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.text('Jl. Uji No. 7, Lt. 3'), findsOneWidget);
    await tap(tester, find.text('Mulai trip'));
    await tap(tester, find.widgetWithText(FilledButton, 'Mulai'));
    expect(find.byType(ActiveTripScreen), findsOneWidget);
    expect(activeTrip.value?.trip.number, number);
    expect(pastTrips().map((t) => t.number), isNot(contains(number)));
    setTripStatus(extraTrips.value.single, waitingFeedback);
    expect(pastTrips().first.number, number);
  });

  testWidgets('cari tempat → pilih hasil → konfirmasi: nama + titik hasil', (
    tester,
  ) async {
    const plaza = (point: LatLng(-6.2, 106.82), name: 'Plaza Uji, Jl. Uji');
    final queries = <String>[];
    searchPlaces = (q) async {
      queries.add(q);
      return q == 'kosong' ? const [] : [plaza];
    };
    await openForm(tester);
    await reveal(tester, locationField('Lokasi jemput'));
    await tap(tester, locationField('Lokasi jemput'));

    final search = find.descendant(
      of: find.byType(LocationPickerScreen),
      matching: find.byType(TextField),
    );
    // Kurang dari 3 huruf: pesan di app, tanpa memanggil server (batas
    // server 3–120, 2026-12-17).
    await tester.enterText(search, 'ab');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Ketik minimal 3 huruf.'), findsOneWidget);
    expect(queries, isEmpty);

    await tester.enterText(search, 'kosong');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.textContaining('Tempat tidak ditemukan'), findsOneWidget);

    await tester.enterText(search, '  plaza  ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(queries.last, 'plaza');
    await tap(tester, find.widgetWithText(ListTile, plaza.name));
    expect(find.byType(ListTile), findsNothing);
    expect(find.text(plaza.name), findsOneWidget);
    expect(
      MapCamera.of(tester.element(find.byType(OsmAttribution))).center,
      plaza.point,
    );
    await tap(tester, find.text('Pilih titik ini'));
    // Nama hasil dipakai apa adanya, tanpa geocoding ulang.
    expect(geocoded, isEmpty);
    expect(find.text(plaza.name), findsOneWidget);

    await tap(tester, locationField('Lokasi jemput'));
    await tester.enterText(search, 'plaza');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(ListTile, plaza.name));
    await tester.drag(find.byType(FlutterMap), const Offset(-100, 0));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Pilih titik ini'));
    expect(geocoded.single.longitude, greaterThan(plaza.point.longitude));
    expect(find.text('Gedung → B'), findsOneWidget);
  });

  testWidgets('pencarian gagal (offline): pesan, tutup → peta lagi', (
    tester,
  ) async {
    searchPlaces = (_) async => throw const SocketException('offline');
    await openForm(tester);
    await reveal(tester, locationField('Tujuan'));
    await tap(tester, locationField('Tujuan'));
    await tester.enterText(
      find.descendant(
        of: find.byType(LocationPickerScreen),
        matching: find.byType(TextField),
      ),
      'plaza',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(
      find.text('Pencarian gagal. Periksa koneksi internet.'),
      findsOneWidget,
    );
    expect(find.text('Pilih titik ini'), findsNothing);
    await tap(tester, find.byTooltip('Tutup pencarian'));
    expect(find.text('Pilih titik ini'), findsOneWidget);
  });

  test('respons /app/geo/search (MPlace[]): nama + coords; rusak '
      'dilewati', () {
    expect(
      placesFromApi([
        {
          'name': 'Hotel Bidakara Jakarta',
          'address': 'Jl. Jenderal Gatot Subroto 71-73, Jakarta Selatan',
          'coords': {'lat': -6.2418, 'lng': 106.8414},
        },
        {
          'name': 'rusak',
          'coords': {'lat': 'x'},
        },
        {
          'coords': {'lat': -6.2, 'lng': 106.8},
        },
      ]),
      [
        (
          point: const LatLng(-6.2418, 106.8414),
          name: 'Hotel Bidakara Jakarta',
        ),
      ],
    );
    expect(placesFromApi(<Object?>[]), isEmpty);
    expect(placesFromApi({'code': 'VALIDATION'}), isEmpty);
  });

  testWidgets('tersimpan di SQLite: trip dan status pulih setelah app dibuka '
      'ulang', (tester) async {
    final dir = Directory.systemTemp.createTempSync('moover_trip');
    final path = tripDbPath;
    tripDbPath = '${dir.path}/trip.db';
    addTearDown(() {
      tripDbPath = path;
      dir.deleteSync(recursive: true);
    });

    late Trip trip;
    await tester.runAsync(() async {
      trip = await tripStore.add((
        passengerName: 'Penumpang Uji',
        passengerDivision: 'Divisi Uji',
        origin: 'Gedung A',
        destination: 'Gedung B',
        originPoint: const LatLng(-6.2, 106.8),
        destinationPoint: const LatLng(-6.3, 106.9),
        destinationAddress: 'Jl. Uji No. 5',
      ));
      final startedAt = DateTime(2030, 1, 2, 9, 5);
      activeTrip.value = (trip: trip, startedAt: startedAt);
      setTripStatus(trip, onTrip);
      setTripStatus(tripsToday[1], canceled, (
        start: null,
        arrival: null,
        rating: null,
        comment: null,
        reason: 'Jadwal berubah',
      ));
      await tripStore.load();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // "Tutup app": memori kosong, DB file tetap.
      await tripStore.reset();
      expect(tripPoints[trip.number], isNull);
      tripStatus.value = {};
      activeTrip.value = null;
      tripResults.remove(tripsToday[1].number);
      await tripStore.load();
    });

    expect(extraTrips.value.map((t) => t.number), [trip.number]);
    expect(tripPoints[trip.number], (
      const LatLng(-6.2, 106.8),
      const LatLng(-6.3, 106.9),
    ));
    // Alamat manual ikut pulih (2026-10-14).
    expect(extraTrips.value.single.address, 'Jl. Uji No. 5');
    expect(statusOf(trip), onTrip);
    expect(activeTrip.value?.trip.number, trip.number);
    expect(activeTrip.value?.startedAt, DateTime(2030, 1, 2, 9, 5));
    expect(statusOf(tripsToday[1]), canceled);
    expect(tripResults[tripsToday[1].number]?.reason, 'Jadwal berubah');
    await tester.runAsync(tripStore.reset);
  });

  testWidgets('nama tempat tidak ditemukan / offline: koordinat jadi nama', (
    tester,
  ) async {
    await openForm(tester);
    reverseGeocode = (_) async => null;
    await pickPoint(tester, 'Lokasi jemput', Offset.zero);
    expect(find.text('Titik -6.18650, 106.83400'), findsOneWidget);
    reverseGeocode = (_) async => throw const SocketException('offline');
    await pickPoint(tester, 'Tujuan', Offset.zero);
    expect(find.textContaining('Titik '), findsNWidgets(2));
    expect(find.text('Pilih tujuan di peta.'), findsNothing);
  });

  testWidgets('S11 gaya isian = Login: label di atas (MooverField), ikon '
      'kiri, tanpa label mengambang (2026-11-24)', (tester) async {
    await openForm(tester);
    final fields = tester.widgetList<TextField>(
      find.descendant(
        of: find.byType(NewTripScreen),
        matching: find.byType(TextField),
        skipOffstage: false,
      ),
    );
    expect(fields, hasLength(5));
    for (final f in fields) {
      expect(f.decoration!.labelText, isNull);
      expect(f.decoration!.prefixIcon, isNotNull);
    }
    expect(
      find.descendant(
        of: find.byType(NewTripScreen),
        matching: find.byType(MooverField),
        skipOffstage: false,
      ),
      findsNWidgets(5),
    );
  });

  test('respons /app/geo/route (MRoute): line + jarak + durasi; lain → '
      'null', () {
    final route = routeFromApi({
      'line': [
        {'lat': -6.18649, 'lng': 106.834101},
        {'lat': -6.2607, 'lng': 106.8105},
      ],
      'distance_m': 11136.9,
      'duration_s': 746.2,
    })!;
    expect(route.line, [
      const LatLng(-6.18649, 106.834101),
      const LatLng(-6.2607, 106.8105),
    ]);
    expect((route.meters, route.seconds), (11136.9, 746.2));
    expect(routeFromApi({'status': 404, 'code': 'NOT_FOUND'}), isNull);
    expect(routeFromApi(null), isNull);
  });

  test('ringkasan estimasi D4: menit dibulatkan ke atas, km koma', () {
    String s(num meters, num seconds) {
      final (time, distance) = routeSummary((
        line: const [],
        meters: meters,
        seconds: seconds,
      ));
      return '$time · $distance';
    }

    expect(s(12437.5, 1490.2), '25 mnt · 12,4 km');
    expect(s(850, 20), '1 mnt · 850 m');
    expect(s(0, 0), '1 mnt · 0 m');
    expect(s(60000, 3600), '1 j · 60,0 km');
    expect(s(60000, 3901), '1 j 6 mnt · 60,0 km');
  });

  test('skema SQLite menolak isian kosong', () async {
    await tripStore.load(); // buat DB
    await expectLater(
      tripStore.add((
        passengerName: ' ',
        passengerDivision: 'x',
        origin: 'x',
        destination: 'x',
        originPoint: kantorPusat,
        destinationPoint: kantorCabang,
        destinationAddress: null,
      )),
      throwsA(isA<DatabaseException>()),
    );
  });

  test(
    'DB v1 di HP demo (tanpa titik peta) dimigrasi: trip lama tetap',
    () async {
      final dir = Directory.systemTemp.createTempSync('moover_trip');
      final path = tripDbPath;
      tripDbPath = '${dir.path}/trip.db';
      addTearDown(() {
        tripDbPath = path;
        dir.deleteSync(recursive: true);
      });
      final v1 = await openDatabase(
        tripDbPath,
        version: 1,
        singleInstance: false,
        onCreate: (db, _) async {
          for (final sql in tripSchema) {
            await db.execute(sql);
          }
        },
      );
      await v1.insert('trip', {
        'number': 'TRP-20261014-0001',
        'trip_date': '2026-10-14',
        'pickup_time': '09:05',
        'origin': 'Gedung A',
        'destination': 'Gedung B',
        'passenger_name': 'Penumpang Uji',
        'passenger_division': 'Divisi Uji',
        'created_at': '2026-10-14T09:05:00',
      });
      await v1.close();

      await tripStore.load();
      expect(extraTrips.value.single.number, 'TRP-20261014-0001');
      expect(tripPoints['TRP-20261014-0001'], isNull); // tanpa peta
      final trip = await tripStore.add((
        passengerName: 'Penumpang Uji',
        passengerDivision: 'Divisi Uji',
        origin: 'Gedung A',
        destination: 'Gedung B',
        originPoint: kantorPusat,
        destinationPoint: kantorCabang,
        destinationAddress: null,
      ));
      expect(tripPoints[trip.number], (kantorPusat, kantorCabang));
      await tripStore.reset();
    },
  );

  testWidgets('320dp, teks 200%: S11 tanpa overflow; target sentuh, label', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await openForm(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tapInForm(tester, 'Simpan trip');
    expect(tester.takeException(), isNull, reason: 'dengan pesan galat');
    await reveal(tester, find.text('Penumpang'));
    expect(find.bySemanticsLabel(RegExp('^Nama penumpang')), findsOneWidget);
    expect(find.bySemanticsLabel('Penumpang'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Penumpang')),
      isSemantics(label: 'Penumpang', isHeader: true),
    );
    await reveal(tester, locationField('Tujuan'));
    await tap(tester, locationField('Tujuan'));
    expect(find.byType(LocationPickerScreen), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'pemilih lokasi');
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
