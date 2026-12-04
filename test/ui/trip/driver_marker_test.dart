import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:moover/ui/trip/trip_detail_screen.dart';
import 'package:moover/ui/trip/trip_tracker.dart';

import '../core/design_system_test.dart' show contrast;

// Marker posisi driver S08 (pemilik project 2026-12-04): meluncur mulus ke
// titik GPS baru dan berputar mengikuti arah; reduced motion = lompat.

TripPosition pos(double lat, double lng, [double? heading]) => (
  at: DateTime(2030),
  lat: lat,
  lng: lng,
  accuracyM: 5,
  speedKmh: 30,
  heading: heading,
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
    // Gerak tidak berhenti sebelum titik GPS berikutnya (tiap 3 dtk).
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
    expect(nearestTurn(350, 10), 370); // +20°, bukan −340°
    expect(nearestTurn(10, 350), -10); // −20°
    expect(nearestTurn(90, 180), 180);
    expect(nearestTurn(0, 0), 0);
  });

  testWidgets('arah: berputar mengikuti heading', (tester) async {
    await tester.pumpWidget(map(pos(-6.2, 106.8, 0)));
    await tester.pumpWidget(map(pos(-6.2, 106.8001, 90)));
    await tester.pump(DriverMarkerLayer.glide);
    // Transform terdekat di atas mobil (flutter_map punya Transform
    // sendiri di luar marker).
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
    // 90°: sumbu x menunjuk ke bawah (cos 0, sin 1).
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
    // Panjang > lebar: memanjang searah gerak (diputar oleh heading).
    final size = tester.getSize(car);
    expect(size.height, greaterThan(size.width));
    expect(
      find.descendant(
        of: find.byType(DriverMarkerLayer),
        matching: find.byIcon(LucideIcons.navigation2500),
      ),
      findsNothing,
    );
    // Bodi primary, tepi putih: terlihat di tile terang (≥3:1 non-teks).
    expect(
      tester.renderObject(
        find.descendant(of: car, matching: find.byType(CustomPaint)),
      ),
      paints
        ..rrect() // bayangan
        ..rrect(color: MooverColors.text) // roda
        ..rrect(color: MooverColors.text)
        ..rrect(color: MooverColors.primary) // bodi
        ..rrect(color: MooverColors.surface, style: PaintingStyle.stroke),
    );
    expect(
      contrast(MooverColors.primary, MooverColors.blueTint),
      greaterThanOrEqualTo(3),
    );
  });
}
