import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:moover/ui/core/widgets/widgets.dart';
import 'package:moover/ui/main_menu/main_menu_screen.dart';
import 'package:moover/ui/main_menu/mock_data.dart';
import 'package:moover/ui/trip/trip_detail_screen.dart';
import 'package:moover/ui/time_log/time_log_screen.dart' show formatHm;
import 'package:moover/ui/trip/trip_store.dart';
import 'package:moover/ui/trip/trip_tracker.dart';
import 'package:moover/ui/support/support_screen.dart' show openExternal;
import 'package:geolocator/geolocator.dart' show LocationPermission;

import '../core/design_system_test.dart' show contrast;

Widget app({Widget home = const MainMenuScreen(), double textScale = 1}) =>
    MaterialApp(
      theme: mooverTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: home,
    );

final first = tripsToday.first;

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> openFirst(WidgetTester tester) async {
  await tester.pumpWidget(app());
  await tap(tester, find.byType(MooverTripItem).first);
}

Future<void> start(WidgetTester tester) async {
  await tap(tester, find.text('Mulai trip'));
  expect(find.text('Mulai trip?'), findsOneWidget);
  await tap(tester, find.widgetWithText(FilledButton, 'Mulai'));
}

Future<void> openDetail(WidgetTester tester) async {
  await tap(tester, find.text('Lihat detail'));
  expect(find.text('Detail perjalanan'), findsOneWidget);
}

Future<void> tapAction(WidgetTester tester, String label) async {
  if (find.byKey(const ValueKey('detail')).evaluate().isEmpty) {
    await openDetail(tester);
  }
  await tap(tester, find.text(label));
}

Finder detailScroll() => find
    .descendant(
      of: find.byKey(const ValueKey('detail')),
      matching: find.byType(Scrollable),
    )
    .first;

Finder s08Panel() => find
    .descendant(
      of: find.byKey(const ValueKey('detail')),
      matching: find.byType(DecoratedBox),
    )
    .first;

String statusOnHome(WidgetTester tester) =>
    tester.widget<MooverTripItem>(find.byType(MooverTripItem).first).status;

void main() {
  setUp(() {
    tripStatus.value = {};
    activeTrip.value = null;
  });

  testWidgets('atribusi OSM (2026-12-04): tampil saat dibuka, mengecil jadi '
      'ⓘ setelah 5 dtk / saat peta disentuh; ⓘ & tautan copyright', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final opened = <Uri>[];
    openExternal = (u) async {
      opened.add(u);
      return true;
    };
    addTearDown(() => openExternal = (_) async => false);
    activeTrip.value = (trip: first, startedAt: DateTime(2030, 1, 1, 9));
    markPickedUp(first);
    await tester.pumpWidget(
      app(home: ActiveTripScreen(active: activeTrip.value!)),
    );
    await tester.pump();
    const label = '© OpenStreetMap';
    expect(find.text(label), findsOneWidget);
    expect(
      tester
          .getSize(
            find
                .ancestor(of: find.text(label), matching: find.byType(InkWell))
                .first,
          )
          .height,
      greaterThanOrEqualTo(48),
    );
    final box = tester.getRect(
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first,
    );
    expect(box.height, lessThanOrEqualTo(56));
    expect(box.width, lessThan(200));
    await tester.tap(find.text(label));
    expect(opened, [OsmAttribution.copyright]);
    expect(
      OsmAttribution.copyright.toString(),
      'https://www.openstreetmap.org/copyright',
    );

    await tester.pump(const Duration(seconds: 4));
    expect(find.text(label), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(label), findsNothing);
    final info = find.byTooltip('Info peta © OpenStreetMap');
    expect(info, findsOneWidget);
    expect(tester.getSize(info).height, greaterThanOrEqualTo(48));

    await tester.tap(info);
    await tester.pump();
    expect(find.text(label), findsOneWidget);
    await tester.pump(OsmAttribution.showFor + const Duration(seconds: 1));
    expect(find.text(label), findsNothing);

    await tester.tap(info);
    await tester.pump();
    await tester.drag(find.byType(FlutterMap), const Offset(-80, 0));
    await tester.pump();
    expect(find.text(label), findsNothing);
    expect(info, findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    activeTrip.value = null;
    handle.dispose();
  });

  testWidgets('lokasi (U25, 2026-12-04): Start mulai kirim, End berhenti', (
    tester,
  ) async {
    final sent = <(String, int)>[];
    final gps = StreamController<TripPosition>.broadcast();
    addTearDown(gps.close);
    tripTracker = TripTracker(
      ensurePermission: () async => LocationPermission.whileInUse,
      serviceEnabled: () async => true,
      positions: (_) => gps.stream,
      send: (trip, batch) async => sent.add((trip, batch.length)),
    );
    await openFirst(tester);
    expect(tripTracker.state.value, TrackingState.off);
    await start(tester);
    expect(tripTracker.state.value, TrackingState.sharing);
    expect(find.textContaining('tidak dibagikan'), findsNothing);
    gps.add((
      at: DateTime(2030, 1, 2, 9, 30),
      lat: -6.19,
      lng: 106.83,
      accuracyM: 8,
      speedKmh: 20,
      heading: 0,
      mocked: false,
    ));
    await tester.pump();
    expect(sent, [(first.number, 1)]);

    await tapAction(tester, 'Akhiri trip');
    await tap(tester, find.byType(CheckboxListTile));
    await tap(tester, find.widgetWithText(FilledButton, 'Akhiri'));
    expect(activeTrip.value, isNull);
    expect(tripTracker.state.value, TrackingState.off);
    expect(gps.hasListener, isFalse, reason: 'GPS berhenti setelah End');
  });

  testWidgets('hemat baterai (2026-12-17): S08 terbuka = GPS cepat; Back / '
      'app ke latar = tiap 5 mnt', (tester) async {
    final asked = <Duration>[];
    final gps = StreamController<TripPosition>.broadcast();
    addTearDown(gps.close);
    tripTracker = TripTracker(
      ensurePermission: () async => LocationPermission.whileInUse,
      serviceEnabled: () async => true,
      positions: (every) {
        asked.add(every);
        return gps.stream;
      },
      send: (_, _) async {},
    );
    await openFirst(tester);
    await start(tester);
    expect(find.byType(ActiveTripScreen), findsOneWidget);
    expect(tripTracker.readInterval, TripTracker.readEvery);
    expect(asked.last, TripTracker.readEvery);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(asked.last, TripTracker.interval, reason: 'layar mati / latar');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(asked.last, TripTracker.readEvery);

    await tap(tester, find.byTooltip('Kembali ke Beranda'));
    expect(find.byType(ActiveTripScreen), findsNothing);
    expect(asked.last, TripTracker.interval, reason: 'S08 ditutup');
    expect(
      tripTracker.state.value,
      TrackingState.sharing,
      reason: 'tetap kirim',
    );
  });

  testWidgets('S08 mengikuti mobil (2026-12-27): geser peta = berhenti '
      'mengikuti; tombol fokus = ikuti lagi', (tester) async {
    final gps = StreamController<TripPosition>.broadcast();
    addTearDown(gps.close);
    tripTracker = TripTracker(
      ensurePermission: () async => LocationPermission.whileInUse,
      serviceEnabled: () async => true,
      positions: (_) => gps.stream,
      send: (_, _) async {},
    );
    await openFirst(tester);
    await start(tester);
    gps.add((
      at: DateTime(2030, 1, 2, 9, 30),
      lat: -6.19,
      lng: 106.83,
      accuracyM: 5,
      speedKmh: 20,
      heading: 0,
      mocked: false,
    ));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    MapCamera camera() =>
        MapCamera.of(tester.element(find.byType(OsmAttribution)));
    DriverCar car() => tester.widget<DriverCar>(find.byType(DriverCar));
    expect(camera().zoom, DriverMarkerLayer.followZoom, reason: 'ikuti');
    expect(car().tilt, DriverCar.followTilt);

    final map = tester.getRect(find.byType(FlutterMap));
    await tester.dragFrom(map.center.translate(0, -150), const Offset(-150, 0));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(car().tilt, 0, reason: 'berhenti mengikuti setelah digeser');
    final moved = camera().center;
    await tester.pump(const Duration(milliseconds: 500));
    expect(camera().center, moved, reason: 'kamera tidak ditarik balik');

    await tester.tap(find.byTooltip('Fokus ke rute saat ini'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(car().tilt, DriverCar.followTilt, reason: 'ikuti lagi');
    expect(camera().zoom, DriverMarkerLayer.followZoom);
  });

  testWidgets('lokasi tiruan (fake GPS): banner peringatan, trip tetap '
      'berjalan', (tester) async {
    final gps = StreamController<TripPosition>.broadcast();
    addTearDown(gps.close);
    tripTracker = TripTracker(
      ensurePermission: () async => LocationPermission.whileInUse,
      serviceEnabled: () async => true,
      positions: (_) => gps.stream,
      send: (_, _) async {},
    );
    await openFirst(tester);
    await start(tester);
    gps.add((
      at: DateTime(2030, 1, 2, 9, 30),
      lat: -6.19,
      lng: 106.83,
      accuracyM: 5,
      speedKmh: 0,
      heading: 0,
      mocked: true,
    ));
    await tester.pump(); // event GPS
    await tester.pump(); // banner dibangun ulang
    final banner = find.textContaining('Lokasi tiruan terdeteksi');
    expect(banner, findsOneWidget);
    final c = tester.widget<Text>(banner).style!.color!;
    expect(contrast(c, StatusTone.warn.background), greaterThanOrEqualTo(4.5));
    expect(
      find.byType(ActiveTripScreen),
      findsOneWidget,
      reason: 'tidak diblokir',
    );
  });

  testWidgets('izin lokasi ditolak: trip tetap berjalan + banner, buka '
      'pengaturan lalu coba lagi', (tester) async {
    final handle = tester.ensureSemantics();
    var opened = 0;
    var permission = LocationPermission.denied;
    openLocationAppSettings = () async {
      opened++;
      permission = LocationPermission.whileInUse;
      return true;
    };
    addTearDown(() => openLocationAppSettings = () async => false);
    tripTracker = TripTracker(
      ensurePermission: () async => permission,
      serviceEnabled: () async => true,
      positions: (_) => const Stream.empty(),
      send: (_, _) async {},
    );
    await openFirst(tester);
    await start(tester);
    expect(find.byType(ActiveTripScreen), findsOneWidget);
    expect(
      activeTrip.value?.trip.number,
      first.number,
      reason: 'tidak diblokir',
    );
    const msg = 'Lokasi tidak dibagikan ke admin.';
    expect(find.text(msg), findsOneWidget);
    final c = tester.widget<Text>(find.text(msg)).style!.color!;
    expect(contrast(c, StatusTone.warn.background), greaterThanOrEqualTo(4.5));
    expect(
      tester.getSemantics(find.text(msg)),
      isSemantics(label: msg, isLiveRegion: true),
    );
    expect(
      tester.getSize(find.widgetWithText(TextButton, 'Izinkan')).height,
      greaterThanOrEqualTo(48),
    );
    await tap(tester, find.text('Izinkan'));
    expect(opened, 1);
    expect(tripTracker.state.value, TrackingState.sharing);
    expect(find.text(msg), findsNothing);
    handle.dispose();
  });

  testWidgets('alur Start → S08 → Back → banner → End → S10 → Beranda', (
    tester,
  ) async {
    await openFirst(tester);
    expect(find.byType(TripDetailScreen), findsOneWidget);
    expect(
      find.text(first.number),
      findsNothing,
      reason: 'nomor disembunyikan',
    );
    expect(find.text('Terjadwal'), findsOneWidget);

    await tap(tester, find.text('Mulai trip'));
    await tap(tester, find.text('Batal'));
    expect(activeTrip.value, isNull);

    await start(tester);
    expect(find.byType(ActiveTripScreen), findsOneWidget);
    expect(
      tester.widget<StatusBadge>(find.byType(StatusBadge)).tone,
      StatusTone.indigo,
    );
    expect(find.text('Dalam Perjalanan'), findsOneWidget);
    expect(activeTrip.value?.trip.number, first.number);

    await tap(tester, find.byTooltip('Kembali ke Beranda'));
    expect(find.byType(MainMenuScreen), findsOneWidget);
    expect(find.byType(TripDetailScreen), findsNothing);
    expect(statusOnHome(tester), 'Dalam Perjalanan');
    expect(find.text('Trip berjalan · Lanjutkan'), findsOneWidget);
    await tester.tap(find.byTooltip('Akun'));
    await tester.pumpAndSettle();
    expect(find.text('Trip berjalan · Lanjutkan'), findsOneWidget);

    await tap(tester, find.text('Trip berjalan · Lanjutkan'));
    expect(find.byType(ActiveTripScreen), findsOneWidget);

    await tapAction(tester, 'Akhiri trip');
    expect(find.text('Akhiri trip ini?'), findsOneWidget);
    final end = find.widgetWithText(FilledButton, 'Akhiri');
    expect(tester.widget<FilledButton>(end).onPressed, isNull);
    await tap(tester, find.text('Belum'));
    expect(activeTrip.value, isNotNull);

    await tapAction(tester, 'Akhiri trip');
    await tap(tester, find.byType(CheckboxListTile));
    await tap(tester, end);
    expect(find.byType(QrFeedbackScreen), findsOneWidget);
    expect(
      find.text(first.number),
      findsNothing,
      reason: 'nomor disembunyikan',
    );
    expect(activeTrip.value, isNull);
    expect(
      find.textContaining(RegExp('berhasil', caseSensitive: false)),
      findsNothing,
    );

    await tap(tester, find.text('Selesai'));
    expect(find.byType(MainMenuScreen), findsOneWidget);
    expect(find.text('Trip berjalan · Lanjutkan'), findsNothing);
    await tester.tap(find.byTooltip('Beranda'));
    await tester.pumpAndSettle();
    expect(statusOnHome(tester), 'Menunggu Feedback');

    await tap(tester, find.byType(MooverTripItem).first);
    expect(find.text('Mulai trip'), findsNothing);
    expect(find.text('Batalkan'), findsNothing);
  });

  testWidgets('satu trip berjalan: trip lain tidak bisa dimulai', (
    tester,
  ) async {
    activeTrip.value = (trip: first, startedAt: DateTime(2030));
    setTripStatus(first, onTrip);
    await tester.pumpWidget(app());
    await tap(tester, find.byType(MooverTripItem).at(1));
    final startButton = find.ancestor(
      of: find.text('Mulai trip'),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(tester.widget<ButtonStyleButton>(startButton).onPressed, isNull);
    expect(
      find.text('Akhiri trip yang sedang berjalan sebelum memulai trip ini.'),
      findsOneWidget,
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.byType(MooverTripItem).first);
    expect(find.byType(ActiveTripScreen), findsOneWidget);
  });

  testWidgets('Cancel Trip wajib alasan, lalu Dibatalkan', (tester) async {
    await openFirst(tester);
    await tap(tester, find.text('Batalkan'));
    expect(find.text('Batalkan trip ini?'), findsOneWidget);
    for (final r in cancelReasons) {
      expect(find.text(r), findsOneWidget);
    }
    final confirm = find.widgetWithText(FilledButton, 'Batalkan trip');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

    await tap(tester, find.text('Jadwal berubah'));
    await tap(tester, confirm);
    expect(find.byType(TripDetailScreen), findsNothing);
    expect(statusOnHome(tester), 'Dibatalkan');
    expect(find.textContaining('simulasi'), findsOneWidget);
    expect(activeTrip.value, isNull);
  });

  testWidgets('320dp + teks 200%: S07, S08, S10 tanpa overflow', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final active = (trip: first, startedAt: DateTime(2030, 1, 1, 9, 5));
    for (final screen in <Widget>[
      TripDetailScreen(trip: first),
      ActiveTripScreen(active: active),
      QrFeedbackScreen(trip: first),
    ]) {
      await tester.pumpWidget(app(home: screen, textScale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '${screen.runtimeType}');
    }
    await tester.pumpWidget(
      app(home: ActiveTripScreen(active: active), textScale: 2),
    );
    await tapAction(tester, 'Akhiri trip');
    expect(tester.takeException(), isNull);
  });

  testWidgets('S10: QR asli berisi nomor trip, kontras tinggi', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(home: QrFeedbackScreen(trip: first)));
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.bySemanticsLabel('QR feedback trip'), findsOneWidget);
    expect(
      find.text(first.number),
      findsNothing,
      reason: 'nomor disembunyikan',
    );
    final painter =
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(QrImageView),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as QrPainter;
    final reference = QrPainter(
      data: first.number,
      version: QrVersions.auto,
      errorCorrectionLevel: painter.errorCorrectionLevel,
      gapless: painter.gapless,
      eyeStyle: painter.eyeStyle,
      dataModuleStyle: painter.dataModuleStyle,
    );
    final (got, want) = (await tester.runAsync(
      () async => (
        (await painter.toImageData(200))!.buffer.asUint8List(),
        (await reference.toImageData(200))!.buffer.asUint8List(),
      ),
    ))!;
    expect(got, want);
    expect(painter.eyeStyle.color, MooverColors.text);
    expect(painter.dataModuleStyle.color, MooverColors.text);
    expect(
      contrast(MooverColors.text, MooverColors.surface),
      greaterThanOrEqualTo(4.5),
    );
    handle.dispose();
  });

  testWidgets('target sentuh, label, semantik', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(home: TripDetailScreen(trip: first)));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(
      tester.getSemantics(find.text('Waktu jemput')),
      isSemantics(label: 'Waktu jemput\n${first.time}'),
    );

    activeTrip.value = (trip: first, startedAt: DateTime(2030, 1, 1, 9, 5));
    await tester.pumpWidget(
      app(home: ActiveTripScreen(active: activeTrip.value!)),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await openDetail(tester);
    expect(find.text('Mulai 09.05 WIB'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    await tester.pumpWidget(app());
    expect(
      find.bySemanticsLabel(RegExp('^Trip berjalan · Lanjutkan')),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('peta rute S07/S08: OSM + atribusi, dekoratif, fallback', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    imageCache.clear();
    await tester.pumpWidget(app(home: TripDetailScreen(trip: first)));
    await tester.pumpAndSettle();
    final map = find.byType(FlutterMap);
    expect(map, findsOneWidget);
    final (origin, destination) = tripPoints[first.number]!;
    expect(
      tester
          .widget<PolylineLayer>(find.byType(PolylineLayer))
          .polylines
          .single
          .points,
      [origin, destination],
    );
    expect(
      tester.widget<TileLayer>(find.byType(TileLayer)).urlTemplate,
      contains('tile.openstreetmap.org'),
    );
    expect(find.text('© OpenStreetMap'), findsOneWidget);
    expect(
      find.ancestor(of: map, matching: find.byType(ExcludeSemantics)),
      findsWidgets,
    );
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    expect(
      find.text('Peta tidak dapat dimuat. Periksa koneksi internet.'),
      findsOneWidget,
    );
    expect(find.text('Waktu jemput'), findsOneWidget);

    await tester.pumpWidget(
      app(
        home: ActiveTripScreen(
          active: (trip: first, startedAt: DateTime(2030, 1, 1, 9, 5)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('Peta rute belum tersedia.'), findsNothing);

    final noPoints = tripHistory.first;
    expect(tripPoints[noPoints.number], isNull);
    await tester.pumpWidget(app(home: TripDetailScreen(trip: noPoints)));
    expect(find.byType(FlutterMap), findsNothing);
    handle.dispose();
  });

  test('data penumpang mock: jumlah = teks "N penumpang", fiktif', () {
    for (final t in [...tripsToday, ...tripHistory]) {
      final list = tripPassengers[t.number];
      expect(list, isNotEmpty, reason: t.number);
      if (t.passengers case final text?) {
        expect(text, '${list!.length} penumpang', reason: t.number);
      }
      for (final p in list!) {
        expect(p.name, endsWith('Contoh'), reason: '${t.number} fiktif');
        expect(p.division, isNotEmpty);
      }
    }
  });

  testWidgets('detail penumpang S07, S08, S13: nama + divisi, semantik, '
      '320dp teks 200%', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final list = tripPassengers[first.number]!;
    final done = tripHistory.first;
    for (final (screen, trip) in <(Widget, Trip)>[
      (TripDetailScreen(trip: first), first),
      (
        ActiveTripScreen(active: (trip: first, startedAt: DateTime(2030))),
        first,
      ),
      (TripSummaryScreen(trip: done), done),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(home: screen, textScale: 2));
      await tester.pumpAndSettle();
      if (screen is ActiveTripScreen) await openDetail(tester);
      final people = tripPassengers[trip.number]!;
      final firstPerson = find.text(people.first.name);
      await tester.scrollUntilVisible(
        firstPerson,
        200,
        scrollable: screen is ActiveTripScreen
            ? detailScroll()
            : find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull, reason: '${screen.runtimeType}');
      expect(find.text('${people.length} penumpang'), findsOneWidget);
      for (final p in people) {
        expect(find.text(p.name), findsOneWidget, reason: p.name);
        expect(find.text(p.division), findsOneWidget, reason: p.division);
      }
      expect(
        tester.getSemantics(firstPerson),
        isSemantics(label: '${people.first.name}\n${people.first.division}'),
      );
    }
    expect(list, hasLength(2));
    handle.dispose();
  });

  testWidgets('S08 peta penuh, panel tetap (2026-11-24): ringkas → detail '
      '≈90% + tombol aksi, tanpa geser, estimasi total rute', (tester) async {
    final handle = tester.ensureSemantics();
    fetchRoute = (p) async => (line: p, meters: 12437.5, seconds: 1490.2);
    activeTrip.value = (trip: first, startedAt: DateTime(2030, 1, 1, 9, 5));
    markPickedUp(first);
    setTripStatus(first, onTrip);
    await tester.pumpWidget(
      app(home: ActiveTripScreen(active: activeTrip.value!)),
    );
    await tester.pumpAndSettle();
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final mapRect = tester.getRect(find.byType(FlutterMap));
    expect(mapRect, Offset.zero & screen);
    expect(find.text('Akhiri trip'), findsNothing);
    expect(find.text('Tujuan'), findsNothing);
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(
      map.options.interactionOptions.flags & InteractiveFlag.drag,
      InteractiveFlag.drag,
    );
    expect(find.byType(DraggableScrollableSheet), findsNothing);

    expect(find.text('± 25 mnt'), findsOneWidget);
    expect(find.text('Total rute ± 25 mnt · 12,4 km'), findsOneWidget);
    expect(find.text('Tujuan saat ini'), findsOneWidget);
    expect(find.text('Info perjalanan'), findsNothing);
    double panelTop() => tester.getTopLeft(find.text('Tujuan saat ini')).dy;
    final compactTop = panelTop();
    await tester.drag(find.text('Tujuan saat ini'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(panelTop(), compactTop);

    await openDetail(tester);
    final panel = s08Panel();
    expect(tester.getBottomLeft(panel).dy, screen.height);
    final topButtons = tester
        .getBottomLeft(find.byTooltip('Fokus ke rute saat ini'))
        .dy;
    expect(
      tester.getTopLeft(panel).dy - topButtons,
      greaterThanOrEqualTo(MooverSpace.md),
    );
    expect(tester.getSize(panel).height, greaterThan(screen.height * 0.85));
    final scroll = find.byKey(const ValueKey('detail'));
    for (final label in ['Tujuan', 'Akhiri trip']) {
      expect(
        find.descendant(
          of: find.descendant(of: scroll, matching: find.byType(ListView)),
          matching: find.text(label),
        ),
        findsOneWidget,
        reason: 'detail: $label',
      );
    }
    expect(
      tester.getTopLeft(find.text('Akhiri trip')).dy,
      greaterThan(tester.getTopLeft(find.text('Tujuan saat ini')).dy),
    );
    expect(find.byType(Divider), findsNothing);
    expect(
      tester.getSemantics(find.text('Total rute')),
      isSemantics(label: 'Total rute\n± 25 mnt · 12,4 km'),
    );
    expect(
      tester.getSemantics(find.text('Detail perjalanan')),
      isSemantics(label: 'Detail perjalanan', isHeader: true),
    );
    expect(find.text('Akhiri trip'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    fetchRoute = (_) async => null;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      app(home: ActiveTripScreen(active: activeTrip.value!)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining(' mnt'), findsNothing);
    await openDetail(tester);
    expect(find.text('Belum tersedia'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('S08 detail naik/turun dari bawah seperti sheet, tanpa '
      'pudar (2026-11-24); langsung saat reduced motion', (tester) async {
    activeTrip.value = (trip: first, startedAt: DateTime(2030, 1, 1, 9, 5));
    setTripStatus(first, onTrip);
    await tester.pumpWidget(
      MaterialApp(
        theme: mooverTheme(),
        home: ActiveTripScreen(active: activeTrip.value!),
      ),
    );
    await tester.pumpAndSettle();
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    Finder detail() => find.byKey(const ValueKey('detail'));
    double top() => tester.getTopLeft(detail()).dy;

    await tester.tap(find.text('Lihat detail'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final early = top();
    await tester.pump(const Duration(milliseconds: 90));
    final later = top();
    await tester.pumpAndSettle();
    final rest = top();
    expect(early, greaterThan(later));
    expect(later, greaterThan(rest));
    expect(early, lessThan(screen.height));
    expect(
      find.byType(FadeTransition).evaluate().where((e) {
        final f = e.widget as FadeTransition;
        return f.opacity.value < 1 &&
            find
                .descendant(of: find.byWidget(f), matching: detail())
                .evaluate()
                .isNotEmpty;
      }),
      isEmpty,
      reason: 'tanpa pudar',
    );

    await tester.tap(find.byTooltip('Tutup detail').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(top(), inExclusiveRange(rest, screen.height));
    await tester.pumpAndSettle();
    expect(detail(), findsNothing);

    await tester.pumpWidget(
      app(home: ActiveTripScreen(active: activeTrip.value!)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat detail'));
    await tester.pump();
    expect(top(), rest);
  });

  testWidgets('S08 tutup detail (2026-11-24): tombol tutup, Back, ketuk '
      'peta, tombol fokus; Back kedua ke Beranda', (tester) async {
    final (origin, destination) = tripPoints[first.number]!;
    const far = LatLng(-6.6, 107.2);
    setTripStops(first, [
      ...stopsOf(first),
      (name: 'Jauh', address: null, point: far, arrivedAt: null),
    ]);
    await openFirst(tester);
    await start(tester);
    expect(find.byType(ActiveTripScreen), findsOneWidget);
    MapCamera camera() =>
        MapCamera.of(tester.element(find.byType(OsmAttribution)));
    bool visible(LatLng p) => camera().visibleBounds.contains(p);
    bool detailOpen() => find.text('Detail perjalanan').evaluate().isNotEmpty;
    expect([origin, destination, far].every(visible), isTrue);
    expect(detailOpen(), isFalse);
    expect(find.text('Menuju penjemputan'), findsOneWidget);
    expect(find.text('Tiba di tujuan ini'), findsNothing);
    await tap(tester, find.text('Penumpang dijemput'));
    expect(find.text('Menuju penjemputan'), findsNothing);
    expect(find.text('Tiba di tujuan ini'), findsOneWidget);

    await openDetail(tester);
    await tap(tester, find.byTooltip('Tutup detail').last);
    expect(detailOpen(), isFalse);

    await openDetail(tester);
    expect(find.byTooltip('Tutup detail'), findsNWidgets(2));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(detailOpen(), isFalse);
    expect(find.byType(ActiveTripScreen), findsOneWidget);

    await openDetail(tester);
    final zoom = camera().zoom;
    await tester.tapAt(
      Offset(400, tester.getTopLeft(find.text('Detail perjalanan')).dy - 60),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(detailOpen(), isFalse);
    expect(camera().zoom, greaterThan(zoom));
    expect([origin, destination].every(visible), isTrue);
    expect(visible(far), isFalse);

    final center = camera().center;
    final from = Offset(
      400,
      tester.getTopLeft(find.text('Dalam Perjalanan')).dy - 100,
    );
    await tester.dragFrom(from, const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(camera().center, isNot(center));

    await openDetail(tester);
    await tap(tester, find.byTooltip('Fokus ke rute saat ini'));
    expect(detailOpen(), isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ActiveTripScreen), findsNothing);
    expect(activeTrip.value, isNotNull);
  });

  testWidgets('S08 info perjalanan + lapor kendala (2026-11-24): wajib '
      'kategori + keluhan, minta pengganti, tersimpan', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final started = DateTime.now().subtract(const Duration(minutes: 75));
    activeTrip.value = (trip: first, startedAt: started);
    setTripStatus(first, onTrip);
    await tester.pumpWidget(
      app(home: ActiveTripScreen(active: activeTrip.value!), textScale: 2),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'ringkas 200%');
    await openDetail(tester);
    Future<void> reveal(Finder f) async {
      await tester.scrollUntilVisible(f, 200, scrollable: detailScroll());
      await tester.pumpAndSettle();
    }

    await reveal(find.text('Kendaraan'));
    expect(tester.takeException(), isNull);
    expect(
      find.text(first.number),
      findsNothing,
      reason: 'nomor disembunyikan',
    );
    for (final t in ['1j 15m', '${vehicle.model} · ${vehicle.plate}']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.text('Mulai ${formatHm(started)} WIB'), findsOneWidget);

    await reveal(find.text('Lapor kendala ke admin'));
    await tap(tester, find.text('Lapor kendala ke admin'));
    expect(tester.takeException(), isNull, reason: 'sheet 200%');
    final send = find.widgetWithText(FilledButton, 'Kirim laporan');
    bool enabled() => tester.widget<FilledButton>(send).onPressed != null;
    expect(enabled(), isFalse);
    await tap(tester, find.text('Kendaraan bermasalah'));
    expect(enabled(), isFalse);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(enabled(), isFalse);
    await tester.enterText(find.byType(TextField), '  Ban bocor di tol  ');
    await tester.pump();
    expect(enabled(), isTrue);
    await tap(tester, find.text('Urgent: minta driver pengganti'));
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();

    final report = tripReports.value[first.number]!.single;
    expect(
      (report.category, report.note, report.reassign),
      ('Kendaraan bermasalah', 'Ban bocor di tol', true),
    );
    expect(find.textContaining('belum dikirim ke server'), findsWidgets);
    expect(
      find.textContaining(RegExp('berhasil|terkirim', caseSensitive: false)),
      findsNothing,
    );
    expect(activeTrip.value, isNotNull);
    await reveal(find.text('Minta driver pengganti'));
    expect(find.text('Ban bocor di tol'), findsOneWidget);

    ScaffoldMessenger.of(tester.element(find.byType(ActiveTripScreen)))
        .removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await reveal(find.text('Lapor kendala ke admin'));
    await tap(tester, find.text('Lapor kendala ke admin'));
    await tap(tester, find.text('Lainnya'));
    await tester.enterText(find.byType(TextField), 'Macet total');
    await tester.pump();
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(tripReports.value[first.number]!.last.reassign, isFalse);
    expect(
      find.text('Laporan tercatat di simulasi (belum dikirim ke server).'),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  test('laporan kendala tersimpan di SQLite dan pulih', () async {
    final dir = Directory.systemTemp.createTempSync('moover_report');
    final path = tripDbPath;
    tripDbPath = '${dir.path}/trip.db';
    addTearDown(() async {
      await tripStore.reset();
      tripDbPath = path;
      dir.deleteSync(recursive: true);
    });
    final r = (
      category: 'Kecelakaan',
      note: 'Senggolan ringan',
      reassign: true,
      at: DateTime(2030, 1, 1, 10, 15),
    );
    addTripReport(first, r);
    await tripStore.saveReport(first.number, r);
    await tripStore.reset();
    expect(tripReports.value, isEmpty);
    await tripStore.load();
    expect(tripReports.value[first.number], [r, r]);
  });

  testWidgets('S09 tambah tujuan: tiba berurutan, peta lewat semua titik, '
      'End menutup tujuan terakhir', (tester) async {
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final geocode = reverseGeocode;
    reverseGeocode = (_) async => 'Halte Uji';
    addTearDown(() => reverseGeocode = geocode);
    final (origin, destination) = tripPoints[first.number]!;
    activeTrip.value = (trip: first, startedAt: DateTime(2030, 1, 1, 9, 5));
    markPickedUp(first);
    setTripStatus(first, onTrip);
    await tester.pumpWidget(
      app(home: ActiveTripScreen(active: activeTrip.value!), textScale: 2),
    );
    await tester.pumpAndSettle();
    expect(find.text('Daftar tujuan'), findsNothing);
    expect(find.text('Tiba di tujuan ini'), findsNothing);

    await tapAction(tester, 'Tujuan');
    expect(find.text('Tambah tujuan'), findsOneWidget);
    expect(
      MapCamera.of(tester.element(find.byType(OsmAttribution))).center,
      destination,
    );
    await tester.drag(find.byType(FlutterMap), const Offset(-100, 0));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Pilih titik ini'));
    expect(tester.takeException(), isNull, reason: 'dialog alamat');
    await tester.enterText(find.byType(TextField), ' Jl. Halte No. 2 ');
    await tap(tester, find.text('Tambahkan'));
    expect(find.byType(ActiveTripScreen), findsOneWidget);
    expect(stopsOf(first).last.address, 'Jl. Halte No. 2');
    final added = stopsOf(first).last.point!;
    expect(added.longitude, greaterThan(destination.longitude));
    expect(stopsOf(first).map((s) => s.name), [
      tripDestination(first),
      'Halte Uji',
    ]);
    expect(tester.takeException(), isNull);
    await tap(tester, find.byTooltip('Tutup detail').last);
    await tester.scrollUntilVisible(
      find.text('Tiba di tujuan ini'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Tujuan saat ini · 1 dari 2'), findsOneWidget);
    expect(find.text('Daftar tujuan'), findsNothing);
    await openDetail(tester);
    await tester.scrollUntilVisible(
      find.text('Daftar tujuan'),
      200,
      scrollable: detailScroll(),
    );
    expect(tester.takeException(), isNull, reason: 'detail 200%');
    await tap(tester, find.byTooltip('Tutup detail').last);
    expect(
      tester
          .widget<PolylineLayer>(find.byType(PolylineLayer))
          .polylines
          .single
          .points,
      [origin, destination, added],
    );
    await tapAction(tester, 'Tujuan');
    expect(
      MapCamera.of(tester.element(find.byType(OsmAttribution))).center,
      added,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(stopsOf(first), hasLength(2));
    await tap(tester, find.byTooltip('Tutup detail').last);
    await tester.scrollUntilVisible(
      find.text('Tiba di tujuan ini'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    await tap(tester, find.text('Tiba di tujuan ini'));
    expect(find.text('Tujuan saat ini · 2 dari 2'), findsOneWidget);
    expect(find.text('Halte Uji'), findsWidgets);
    expect(find.text('Jl. Halte No. 2'), findsOneWidget);
    await openDetail(tester);
    await tester.scrollUntilVisible(
      find.textContaining(RegExp(r'^Tiba \d\d\.\d\d$')),
      200,
      scrollable: detailScroll(),
    );
    expect(find.text('Jl. Halte No. 2'), findsNWidgets(2));
    expect(find.text('Tiba di tujuan ini'), findsNothing);
    expect(stopsOf(first).first.arrivedAt, isNotNull);
    expect(stopsOf(first).last.arrivedAt, isNull);
    final arrived = find.textContaining(RegExp(r'^Tiba \d\d\.\d\d$'));
    expect(arrived, findsOneWidget);

    await tapAction(tester, 'Akhiri trip');
    await tap(tester, find.byType(CheckboxListTile));
    await tap(tester, find.widgetWithText(FilledButton, 'Akhiri'));
    expect(stopsOf(first).every((s) => s.arrivedAt != null), isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(home: TripSummaryScreen(trip: first)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Daftar tujuan'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.scrollUntilVisible(
      find.text('2. Halte Uji'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Daftar tujuan'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Tiba \d\d\.\d\d$')), findsNWidgets(2));
    expect(find.text('Jl. Halte No. 2'), findsOneWidget);
  });

  testWidgets('S08: tanpa ilustrasi 2D; driver tidak bisa menghapus tujuan', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final geocode = reverseGeocode;
    reverseGeocode = (_) async => 'Halte Uji';
    addTearDown(() => reverseGeocode = geocode);
    activeTrip.value = (trip: first, startedAt: DateTime(2030, 1, 1, 9, 5));
    markPickedUp(first);
    setTripStatus(first, onTrip);
    await tester.pumpWidget(
      app(home: ActiveTripScreen(active: activeTrip.value!)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MooverRoadIllustration), findsNothing);

    await tapAction(tester, 'Tujuan');
    await tap(tester, find.text('Pilih titik ini'));
    await tap(tester, find.text('Batal'));
    expect(stopsOf(first), hasLength(1));
    await tapAction(tester, 'Tujuan');
    await tap(tester, find.text('Pilih titik ini'));
    await tap(tester, find.text('Tambahkan'));
    expect(stopsOf(first).map((s) => (s.name, s.address)), [
      (tripDestination(first), first.address),
      ('Halte Uji', null),
    ]);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tester.scrollUntilVisible(
      find.text('Daftar tujuan'),
      200,
      scrollable: detailScroll(),
    );
    expect(find.text('Daftar tujuan'), findsOneWidget);
    expect(find.byTooltip(RegExp('^Hapus tujuan')), findsNothing);
    expect(
      [
        for (final b in tester.widgetList<IconButton>(
          find.byType(IconButton, skipOffstage: false),
        ))
          b.tooltip,
      ],
      ['Tutup detail', 'Fokus ke rute saat ini', 'Tutup detail'],
    );
    handle.dispose();
  });

  test('S09 daftar tujuan tersimpan di SQLite dan pulih', () async {
    final dir = Directory.systemTemp.createTempSync('moover_trip');
    final path = tripDbPath;
    tripDbPath = '${dir.path}/trip.db';
    addTearDown(() async {
      await tripStore.reset();
      tripDbPath = path;
      dir.deleteSync(recursive: true);
    });
    final stops = <TripStop>[
      (
        name: 'Tujuan Uji',
        address: null,
        point: null,
        arrivedAt: DateTime(2030, 1, 1, 9),
      ),
      (
        name: 'Halte Uji',
        address: 'Jl. Halte No. 2',
        point: const LatLng(-6.2, 106.8),
        arrivedAt: null,
      ),
    ];
    await tripStore.saveStops(first.number, stops);
    await tripStore.reset();
    expect(stopsOf(first), hasLength(1));
    await tripStore.load();
    expect(stopsOf(first), stops);
  });

  test('kontras banner dan tombol batal', () {
    expect(contrast(MooverColors.surface, MooverColors.navy), greaterThan(4.5));
    expect(contrast(MooverColors.sky, MooverColors.navy), greaterThan(4.5));
    expect(
      contrast(StatusTone.err.foreground, MooverColors.surface),
      greaterThan(4.5),
    );
    expect(
      contrast(StatusTone.indigo.foreground, StatusTone.indigo.background),
      greaterThan(4.5),
    );
    expect(
      contrast(MooverColors.textMuted, MooverColors.blueTint),
      greaterThan(4.5),
    );
  });

  group('fase jemput (2026-12-24)', () {
    test('terlambat = sekarang + perjalanan − jam jemput', () {
      final now = DateTime(2030, 1, 1, 9, 10);
      expect(pickupLateness('09.30 WIB', now, 10 * 60), -10);
      expect(pickupLateness('09.30 WIB', now, 20 * 60), 0);
      expect(pickupLateness('09.30 WIB', now, 35 * 60), 15);
      expect(pickupLateness('09.30 WIB', now, 20 * 60 + 1), 1);
      expect(pickupLateness('-', now, 60), isNull);
    });

    testWidgets('S08 sebelum dijemput: estimasi ke titik jemput, peringatan '
        'terlambat, tombol Penumpang dijemput', (tester) async {
      final handle = tester.ensureSemantics();
      final gps = StreamController<TripPosition>.broadcast();
      addTearDown(gps.close);
      tripTracker = TripTracker(
        ensurePermission: () async => LocationPermission.whileInUse,
        serviceEnabled: () async => true,
        positions: (_) => gps.stream,
        send: (_, _) async {},
      );
      final asked = <List<LatLng>>[];
      fetchRoute = (p) async {
        asked.add(p);
        return (line: p, meters: 12437.5, seconds: 24 * 3600);
      };
      activeTrip.value = (trip: first, startedAt: DateTime(2030, 1, 1, 9, 5));
      setTripStatus(first, onTrip);
      await tripTracker.start(first.number);
      await tester.pumpWidget(
        app(home: ActiveTripScreen(active: activeTrip.value!)),
      );
      await tester.pump();
      expect(find.text('Menuju penjemputan'), findsOneWidget);
      expect(find.text(tripOrigin(first)), findsWidgets);
      expect(find.textContaining('menunggu lokasi'), findsOneWidget);
      expect(find.text('Tujuan saat ini'), findsNothing);

      const here = LatLng(-6.25, 106.70);
      gps.add((
        at: DateTime(2030, 1, 1, 9, 6),
        lat: here.latitude,
        lng: here.longitude,
        accuracyM: 5,
        speedKmh: 0,
        heading: 0,
        mocked: false,
      ));
      await tester.pump();
      await tester.pump();
      final pickup = tripPoints[first.number]!.$1;
      expect(asked, contains(equals([here, pickup])));
      expect(find.textContaining('12,4 km'), findsWidgets);
      expect(find.textContaining('Perkiraan terlambat'), findsOneWidget);
      expect(
        contrast(StatusTone.warn.foreground, StatusTone.warn.background),
        greaterThanOrEqualTo(4.5),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      await tester.ensureVisible(find.text('Penumpang dijemput'));
      await tester.pump();
      await tester.tap(find.text('Penumpang dijemput'));
      await tester.pump();
      expect(isPickedUp(first), isTrue);
      expect(find.text('Menuju penjemputan'), findsNothing);
      expect(find.text('Tujuan saat ini'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      handle.dispose();
    });

    testWidgets('tiba di tujuan = penumpang pasti sudah naik', (tester) async {
      expect(isPickedUp(first), isFalse);
      arriveAt(first, 0);
      expect(isPickedUp(first), isTrue);
    });
  });
}
