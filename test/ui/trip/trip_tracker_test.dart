import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' show LocationPermission;
import 'package:moover/ui/trip/trip_tracker.dart';

// Lokasi trip (U25, pemilik project 2026-12-04): tiap 5 menit selama trip
// berjalan, antre saat gagal kirim, berhenti saat End/Cancel, izin ditolak
// = tidak mengirim tapi trip tetap jalan.

TripPosition at(DateTime t, [double lat = -6.2]) =>
    (at: t, lat: lat, lng: 106.8, accuracyM: 10, speedKmh: 30, heading: 90);

void main() {
  final t0 = DateTime(2030, 1, 2, 9, 30);
  late StreamController<TripPosition> gps;
  late List<(String, List<TripPosition>)> sent;
  late bool failSend;
  late LocationPermission permission;
  late bool serviceOn;

  TripTracker tracker() => TripTracker(
    ensurePermission: () async => permission,
    serviceEnabled: () async => serviceOn,
    positions: (_) => gps.stream,
    send: (trip, batch) async {
      if (failSend) throw Exception('offline');
      sent.add((trip, List.of(batch)));
    },
  );

  setUp(() {
    gps = StreamController<TripPosition>.broadcast();
    sent = [];
    failSend = false;
    permission = LocationPermission.whileInUse;
    serviceOn = true;
  });
  tearDown(() => gps.close());

  test('titik pertama langsung, lalu hanya tiap 5 menit', () async {
    final t = tracker();
    await t.start('TRP-1');
    expect(t.state.value, TrackingState.sharing);
    for (final m in [0, 1, 4, 5, 7, 10]) {
      gps.add(at(t0.add(Duration(minutes: m))));
    }
    await pumpEventQueue();
    expect([for (final (_, b) in sent) b.single.at.minute], [30, 35, 40]);
    expect(sent.map((s) => s.$1).toSet(), {'TRP-1'});
    expect(TripTracker.interval, const Duration(minutes: 5));
    await t.stop();
  });

  test('gagal kirim: antre, ikut terkirim bersama titik berikutnya', () async {
    final t = tracker();
    await t.start('TRP-1');
    failSend = true;
    gps.add(at(t0));
    gps.add(at(t0.add(const Duration(minutes: 5))));
    await pumpEventQueue();
    expect(sent, isEmpty);
    expect(t.pending, hasLength(2));
    failSend = false;
    gps.add(at(t0.add(const Duration(minutes: 10))));
    await pumpEventQueue();
    expect(sent.single.$2.map((p) => p.at.minute), [30, 35, 40]);
    expect(t.pending, isEmpty);
    await t.stop();
  });

  test('stop (End/Cancel/logout): berhenti dan kirim sisa antrean', () async {
    final t = tracker();
    await t.start('TRP-1');
    failSend = true;
    gps.add(at(t0));
    await pumpEventQueue();
    failSend = false;
    await t.stop();
    expect(t.state.value, TrackingState.off);
    expect(sent.single.$2, hasLength(1), reason: 'sisa terkirim saat stop');
    gps.add(at(t0.add(const Duration(minutes: 10))));
    await pumpEventQueue();
    expect(sent, hasLength(1), reason: 'tidak mengirim setelah stop');
    expect(gps.hasListener, isFalse);
  });

  test(
    'izin ditolak / GPS mati: tidak mengirim, status untuk banner',
    () async {
      for (final p in [
        LocationPermission.denied,
        LocationPermission.deniedForever,
      ]) {
        permission = p;
        final t = tracker();
        await t.start('TRP-1');
        expect(t.state.value, TrackingState.denied, reason: '$p');
        expect(gps.hasListener, isFalse);
      }
      permission = LocationPermission.whileInUse;
      serviceOn = false;
      final t = tracker();
      await t.start('TRP-1');
      expect(t.state.value, TrackingState.serviceOff);
      // Driver menyalakan GPS lalu Coba lagi.
      serviceOn = true;
      await t.retry();
      expect(t.state.value, TrackingState.sharing);
      gps.add(at(t0));
      await pumpEventQueue();
      expect(sent, hasLength(1));
      await t.stop();
    },
  );

  test('trip lain menggantikan; trip sama tidak memulai ulang', () async {
    final t = tracker();
    await t.start('TRP-1');
    gps.add(at(t0));
    await pumpEventQueue();
    await t.start('TRP-1'); // pulih/rebuild: tetap jalan, interval tetap
    gps.add(at(t0.add(const Duration(minutes: 1))));
    await pumpEventQueue();
    expect(sent, hasLength(1));
    await t.start('TRP-2');
    gps.add(at(t0.add(const Duration(minutes: 2))));
    await pumpEventQueue();
    expect(sent.map((s) => s.$1), ['TRP-1', 'TRP-2']);
    await t.stop();
  });

  test('posisi untuk marker: setiap titik GPS (bukan hanya tiap 5 menit), '
      'kosong setelah stop', () async {
    final t = tracker();
    expect(t.position.value, isNull);
    await t.start('TRP-1');
    for (final s in [0, 3, 6]) {
      gps.add(at(t0.add(Duration(seconds: s)), -6.2 - s / 1000));
      await pumpEventQueue();
      expect(t.position.value?.lat, -6.2 - s / 1000, reason: 'detik $s');
    }
    expect(sent, hasLength(1), reason: 'kirim tetap tiap 5 menit');
    expect(TripTracker.readEvery, lessThan(TripTracker.interval));
    await t.stop();
    expect(t.position.value, isNull);
  });

  test('hemat baterai (2026-12-17): 5 mnt di latar, 3 dtk saat S08 dilihat; '
      'ganti tanpa jeda, jadwal kirim tetap', () async {
    final asked = <Duration>[];
    final t = TripTracker(
      ensurePermission: () async => permission,
      serviceEnabled: () async => serviceOn,
      positions: (every) {
        asked.add(every);
        return gps.stream;
      },
      send: (trip, batch) async => sent.add((trip, List.of(batch))),
    );
    await t.start('TRP-1');
    expect(asked, [TripTracker.interval], reason: 'bawaan: tiap 5 menit');
    gps.add(at(t0));
    await pumpEventQueue();
    t.watch(true);
    expect(asked.last, TripTracker.readEvery);
    expect(t.readInterval, const Duration(seconds: 3));
    t.watch(true); // tidak membuka ulang bila tidak berubah
    expect(asked, hasLength(2));
    // Titik setelah ganti interval tetap diterima (tanpa jeda).
    gps.add(at(t0.add(const Duration(seconds: 3)), -6.25));
    await pumpEventQueue();
    expect(t.position.value?.lat, -6.25);
    expect(sent, hasLength(1), reason: 'kirim tetap tiap 5 menit');
    t.watch(false);
    expect(asked.last, TripTracker.interval);
    gps.add(at(t0.add(const Duration(minutes: 5))));
    await pumpEventQueue();
    expect(sent, hasLength(2));
    await t.stop();
    expect(gps.hasListener, isFalse);
  });

  test('ganti interval benar-benar membuka GPS baru (geolocator memakai ulang '
      'stream yang masih didengar)', () async {
    // Meniru geolocator_android 5.2.1: stream disimpan selama masih ada
    // pendengar; baru dibuat ulang (dengan interval baru) setelah kosong.
    StreamController<TripPosition>? cached;
    Duration? active;
    final t = TripTracker(
      ensurePermission: () async => permission,
      serviceEnabled: () async => serviceOn,
      positions: (every) {
        if (cached case final c?) return c.stream;
        active = every;
        final c = StreamController<TripPosition>.broadcast(
          onCancel: () => cached = null,
        );
        return (cached = c).stream;
      },
      send: (_, _) async {},
    );
    await t.start('TRP-1');
    expect(active, TripTracker.interval);
    t.watch(true);
    expect(active, TripTracker.readEvery, reason: 'S08 dibuka: tiap 3 dtk');
    t.watch(false);
    expect(active, TripTracker.interval);
    await t.stop();
  });

  test('watch sebelum start: interval berlaku saat trip dimulai', () async {
    final asked = <Duration>[];
    final t = TripTracker(
      ensurePermission: () async => permission,
      serviceEnabled: () async => serviceOn,
      positions: (every) {
        asked.add(every);
        return gps.stream;
      },
      send: (_, _) async {},
    );
    t.watch(true);
    expect(asked, isEmpty);
    await t.start('TRP-1');
    expect(asked, [TripTracker.readEvery]);
    await t.stop();
  });

  test('JSON = skema TripPosition kontrak', () {
    expect(positionJson(at(t0)), {
      'at': t0.toIso8601String(),
      'lat': -6.2,
      'lng': 106.8,
      'accuracy_m': 10.0,
      'speed_kmh': 30.0,
      'heading': 90.0,
    });
  });
}
