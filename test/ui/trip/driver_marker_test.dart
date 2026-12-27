import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:moover/ui/trip/trip_detail_screen.dart';
import 'package:moover/ui/trip/trip_tracker.dart';

import '../core/design_system_test.dart' show contrast;

TripPosition pos(double lat, double lng, [double? heading]) => (
  at: DateTime(2030),
  lat: lat,
  lng: lng,
  accuracyM: 5,
  speedKmh: 30,
  heading: heading,
  mocked: false,
);

Widget map(TripPosition? p, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: FlutterMap(
      options: const MapOptions(
        initialCenter: LatLng(-6.2, 106.8),
        initialZoom: 15,
      ),
      children: [DriverMarkerLayer(p)],
    ),
  ),
);

Marker marker(WidgetTester tester) =>
    tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers.single;

void main() {
  testWidgets('tanpa posisi: tanpa marker', (tester) async {
    await tester.pumpWidget(map(null));
    expect(find.byType(MarkerLayer), findsNothing);
  });

  testWidgets('meluncur ke titik baru (bukan lompat), berhenti tepat di '
      'titik', (tester) async {
    await tester.pumpWidget(map(pos(-6.2, 106.8)));
    expect(marker(tester).point, const LatLng(-6.2, 106.8));
    await tester.pumpWidget(map(pos(-6.21, 106.81)));
    await tester.pump(DriverMarkerLayer.glide ~/ 2);
    final mid = marker(tester).point;
    expect(mid.latitude, inExclusiveRange(-6.21, -6.2));
    expect(mid.longitude, inExclusiveRange(106.8, 106.81));
    await tester.pump(DriverMarkerLayer.glide);
    expect(marker(tester).point, const LatLng(-6.21, 106.81));
    expect(
      DriverMarkerLayer.glide,
      greaterThanOrEqualTo(TripTracker.readEvery),
    );
  });

  testWidgets('titik baru saat masih meluncur: lanjut dari posisi tampil, '
      'tanpa sentak', (tester) async {
    await tester.pumpWidget(map(pos(-6.2, 106.8)));
    await tester.pumpWidget(map(pos(-6.22, 106.8)));
    await tester.pump(DriverMarkerLayer.glide ~/ 2);
    final shown = marker(tester).point;
    await tester.pumpWidget(map(pos(-6.24, 106.8)));
    await tester.pump();
    expect(marker(tester).point.latitude, closeTo(shown.latitude, 1e-6));
  });

  testWidgets('reduced motion: langsung di titik baru', (tester) async {
    await tester.pumpWidget(map(pos(-6.2, 106.8), reduce: true));
    await tester.pumpWidget(map(pos(-6.21, 106.81), reduce: true));
    await tester.pump();
    expect(marker(tester).point, const LatLng(-6.21, 106.81));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  test('belok lewat jalur terpendek', () {
    expect(nearestTurn(350, 10), 370);
    expect(nearestTurn(10, 350), -10);
    expect(nearestTurn(90, 180), 180);
    expect(nearestTurn(0, 0), 0);
  });

  testWidgets('arah: berputar mengikuti heading', (tester) async {
    await tester.pumpWidget(map(pos(-6.2, 106.8, 0)));
    await tester.pumpWidget(map(pos(-6.2, 106.8001, 90)));
    await tester.pump(DriverMarkerLayer.glide);
    final m = tester
        .widget<Transform>(
          find
              .ancestor(
                of: find.byType(DriverCar),
                matching: find.byType(Transform),
              )
              .first,
        )
        .transform;
    expect(m.entry(0, 0), closeTo(0, 1e-9));
    expect(m.entry(1, 0), closeTo(1, 1e-9));
  });

  testWidgets('penanda = mobil tampak atas (2026-12-04): moncong ke atas, '
      'bukan lingkaran/panah', (tester) async {
    await tester.pumpWidget(map(pos(-6.2, 106.8)));
    final car = find.descendant(
      of: find.byType(DriverMarkerLayer),
      matching: find.byType(DriverCar),
    );
    expect(car, findsOneWidget);
    final size = tester.getSize(car);
    expect(size.height, greaterThan(size.width));
    expect(
      find.descendant(
        of: find.byType(DriverMarkerLayer),
        matching: find.byIcon(LucideIcons.navigation2500),
      ),
      findsNothing,
    );
    expect(
      tester.renderObject(
        find.descendant(of: car, matching: find.byType(CustomPaint)),
      ),
      paints
        ..path()
        ..rrect(color: MooverColors.text)
        ..something(
          (m, args) =>
              m == #drawPath &&
              (args[1] as Paint).color == MooverColors.surface &&
              (args[1] as Paint).style == PaintingStyle.stroke,
        )
        ..rrect(color: MooverColors.primary),
    );
    expect(
      contrast(MooverColors.primary, MooverColors.blueTint),
      greaterThanOrEqualTo(3),
    );
  });

  test('ukuran (pemilik project 2026-12-24): dua ukuran tetap, zoom masuk '
      '56 dp, zoom keluar 40 dp (lebih kecil)', () {
    expect(carLength(16), 56);
    expect(carLength(18), 56, reason: 'zoom masuk: tetap');
    expect(carLength(21), 56);
    expect(carLength(15.5), inExclusiveRange(40, 56), reason: 'halus');
    expect(carLength(15), 40, reason: 'zoom keluar: tetap');
    expect(carLength(12), 40);
    expect(carLength(3), 40);
  });

  testWidgets('zoom keluar: mobil di layar lebih kecil', (tester) async {
    Future<double> lengthAt(double zoom) async {
      await tester.pumpWidget(
        MaterialApp(
          home: FlutterMap(
            key: ValueKey(zoom),
            options: MapOptions(
              initialCenter: const LatLng(-6.2, 106.8),
              initialZoom: zoom,
            ),
            children: [DriverMarkerLayer(pos(-6.2, 106.8))],
          ),
        ),
      );
      return tester.getSize(find.byType(DriverCar)).height;
    }

    expect(await lengthAt(14), lessThan(await lengthAt(18)));
  });

  group('jalur driver → penumpang (2026-12-24)', () {
    const pickup = LatLng(-6.21, 106.81);
    const dest = LatLng(-6.25, 106.85);
    late List<List<LatLng>> asked;

    setUp(() {
      asked = [];
      fetchRoute = (pts) async {
        asked.add(pts);
        final [a, b] = pts;
        return (
          line: [a, LatLng(a.latitude, b.longitude), b],
          meters: 1000,
          seconds: 120,
        );
      };
    });

    Widget layer(TripPosition p, {LatLng? pickupAt = pickup}) => MaterialApp(
      home: FlutterMap(
        options: const MapOptions(
          initialCenter: LatLng(-6.2, 106.8),
          initialZoom: 13,
        ),
        children: [DriverMarkerLayer(p, pickup: pickupAt, destination: dest)],
      ),
    );

    List<LatLng> line(WidgetTester tester) => tester
        .widget<PolylineLayer>(find.byType(PolylineLayer))
        .polylines
        .single
        .points;

    testWidgets('rute jalan dari posisi driver ke titik jemput', (
      tester,
    ) async {
      await tester.pumpWidget(layer(pos(-6.2, 106.8)));
      await tester.pump();
      expect(asked.single, [const LatLng(-6.2, 106.8), pickup]);
      final l = line(tester);
      expect(l.first, const LatLng(-6.2, 106.8), reason: 'mulai dari mobil');
      expect(l.last, pickup);
      expect(l, hasLength(3), reason: 'ikut jalan, bukan garis lurus');
    });

    testWidgets('meluncur: garis ikut ujung mobil tanpa menghitung ulang '
        'potongan rute tiap frame', (tester) async {
      var calls = 0;
      final inner = fetchRoute;
      fetchRoute = (pts) {
        calls++;
        return inner(pts);
      };
      await tester.pumpWidget(layer(pos(-6.2, 106.8)));
      await tester.pump();
      await tester.pumpWidget(layer(pos(-6.2003, 106.8)));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
        final l = line(tester);
        // Ujung garis = posisi mobil yang sedang meluncur.
        expect(l.first, marker(tester).point);
      }
      expect(calls, 1, reason: 'geser <200 m: tanpa minta rute ulang');
      // Frame meluncur tanpa titik GPS baru: rute tidak dipotong ulang.
      DriverMarkerLayer.trims = 0;
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(DriverMarkerLayer.trims, 0, reason: 'bukan per frame');
      await tester.pumpWidget(layer(pos(-6.2006, 106.8)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(DriverMarkerLayer.trims, 1, reason: 'titik GPS baru');
    });

    testWidgets('rute gagal/offline: garis lurus tetap ada', (tester) async {
      fetchRoute = (_) async => null;
      await tester.pumpWidget(layer(pos(-6.2, 106.8)));
      await tester.pump();
      expect(line(tester), [const LatLng(-6.2, 106.8), pickup]);
    });

    testWidgets('penumpang dijemput (pickup null): jalur pindah ke tujuan, '
        'tanpa menebak dari jarak', (tester) async {
      await tester.pumpWidget(layer(pos(-6.2, 106.8)));
      await tester.pump();
      await tester.pumpWidget(layer(pos(-6.2101, 106.8101)));
      await tester.pump(DriverMarkerLayer.glide);
      expect(line(tester).last, pickup);
      await tester.pumpWidget(layer(pos(-6.2101, 106.8101), pickupAt: null));
      await tester.pump();
      expect(asked.last.last, dest);
      expect(line(tester).last, dest);
    });

    testWidgets('bergeser sedikit: tidak minta rute ulang; jauh: minta', (
      tester,
    ) async {
      await tester.pumpWidget(layer(pos(-6.2, 106.8)));
      await tester.pump();
      await tester.pumpWidget(layer(pos(-6.2005, 106.8)));
      await tester.pump(DriverMarkerLayer.glide);
      expect(asked, hasLength(1));
      await tester.pumpWidget(layer(pos(-6.203, 106.8)));
      await tester.pump(DriverMarkerLayer.glide);
      expect(asked, hasLength(2));
    });

    testWidgets(
      'tujuan sudah ada yang tiba (pickup null): langsung ke tujuan',
      (tester) async {
        await tester.pumpWidget(layer(pos(-6.2, 106.8), pickupAt: null));
        await tester.pump();
        expect(asked.single.last, dest);
      },
    );
  });

  group('kamera mengikuti mobil (gaya Google Maps, 2026-12-27)', () {
    Widget followMap(TripPosition p, ValueNotifier<bool> follow) => MaterialApp(
      home: FlutterMap(
        options: const MapOptions(
          initialCenter: LatLng(-6.3, 106.9),
          initialZoom: 12,
        ),
        children: [DriverMarkerLayer(p, follow: follow)],
      ),
    );
    MapCamera cam(WidgetTester tester) =>
        MapCamera.of(tester.element(find.byType(DriverCar)));

    testWidgets('fokus ke mobil, zoom jalan, peta diputar searah gerak, '
        'mobil miring 3D', (tester) async {
      final follow = ValueNotifier(true);
      addTearDown(follow.dispose);
      await tester.pumpWidget(followMap(pos(-6.2, 106.8, 90), follow));
      await tester.pump();
      await tester.pump();
      final c = cam(tester);
      expect(c.zoom, DriverMarkerLayer.followZoom);
      expect(c.rotation, closeTo(-90, 1e-6), reason: 'arah gerak ke atas');
      // Mobil di bawah tengah layar (jalan di depan terlihat).
      final car = tester.getCenter(find.byType(DriverCar));
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(car.dx, closeTo(screen.width / 2, 2));
      expect(car.dy, greaterThan(screen.height / 2));
      expect(
        tester.widget<DriverCar>(find.byType(DriverCar)).tilt,
        DriverCar.followTilt,
      );
    });

    testWidgets('tidak mengikuti: kamera diam, mobil tampak atas', (
      tester,
    ) async {
      final follow = ValueNotifier(false);
      addTearDown(follow.dispose);
      await tester.pumpWidget(followMap(pos(-6.2, 106.8, 90), follow));
      await tester.pump();
      await tester.pump();
      expect(cam(tester).zoom, 12);
      expect(cam(tester).rotation, 0);
      expect(tester.widget<DriverCar>(find.byType(DriverCar)).tilt, 0);
      // Diaktifkan lagi (tombol fokus): kamera kembali ke mobil.
      follow.value = true;
      await tester.pump();
      await tester.pump();
      expect(cam(tester).zoom, DriverMarkerLayer.followZoom);
    });
  });
}
