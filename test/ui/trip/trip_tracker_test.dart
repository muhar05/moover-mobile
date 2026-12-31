import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' show LocationPermission, Position;
import 'package:moover/ui/trip/trip_store.dart';
import 'package:moover/ui/trip/trip_tracker.dart';

TripPosition at(DateTime t, [double lat = -6.2]) => (
  at: t,
  lat: lat,
  lng: 106.8,
  accuracyM: 10,
  speedKmh: 30,
  heading: 90,
  mocked: false,
);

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
    await t.start('TRP-1');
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
    t.watch(true);
    expect(asked, hasLength(2));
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
      'is_mocked': false,
    });
  });

  test('antrean posisi bertahan: app ditutup paksa saat offline → titik '
      'terkirim setelah dibuka lagi', () async {
    final saved = <String, List<TripPosition>>{};
    final PositionQueue disk = (
      load: (trip) async => saved[trip] ?? const [],
      save: (trip, pending) async => saved[trip] = List.of(pending),
    );
    failSend = true;
    final a = TripTracker(
      ensurePermission: () async => permission,
      serviceEnabled: () async => serviceOn,
      positions: (_) => gps.stream,
      send: (trip, batch) async {
        if (failSend) throw Exception('offline');
        sent.add((trip, List.of(batch)));
      },
      queue: disk,
    );
    await a.start('TRP-1');
    gps.add(at(t0));
    await pumpEventQueue();
    expect(saved['TRP-1'], hasLength(1), reason: 'tersimpan di disk');

    // App mati tanpa stop() (proses dibunuh): GPS lama berhenti total,
    // antrean di memori hilang. Tracker baru setelah dibuka lagi, online.
    await gps.close();
    gps = StreamController<TripPosition>.broadcast();
    failSend = false;
    final b = TripTracker(
      ensurePermission: () async => permission,
      serviceEnabled: () async => serviceOn,
      positions: (_) => gps.stream,
      send: (trip, batch) async => sent.add((trip, List.of(batch))),
      queue: disk,
    );
    await b.start('TRP-1');
    gps.add(at(t0.add(const Duration(minutes: 6))));
    await pumpEventQueue();
    expect(sent.single.$2, hasLength(2), reason: 'titik lama ikut terkirim');
    expect(saved['TRP-1'], isEmpty, reason: 'antrean kosong setelah terkirim');
    await b.stop();
  });

  test('antrean posisi SQLite: simpan, baca urut, kosongkan', () async {
    final a = at(t0), b = at(t0.add(const Duration(minutes: 5)), -6.3);
    await sqlitePositionQueue.save('TRP-9', [b, a]);
    final got = await sqlitePositionQueue.load('TRP-9');
    expect(got.map((p) => p.at), [a.at, b.at], reason: 'urut waktu');
    expect(got.last.lat, -6.3);
    expect(await sqlitePositionQueue.load('TRP-LAIN'), isEmpty);
    await sqlitePositionQueue.save('TRP-9', const []);
    expect(await sqlitePositionQueue.load('TRP-9'), isEmpty);
  });

  test(
    'lokasi tiruan: ditandai ke server + peringatan di layar trip',
    () async {
      final t = tracker();
      await t.start('TRP-1');
      gps.add((
        at: t0,
        lat: -6.2,
        lng: 106.8,
        accuracyM: 5,
        speedKmh: 0,
        heading: 0,
        mocked: true,
      ));
      await pumpEventQueue();
      expect(t.mocked.value, isTrue);
      expect(positionJson(sent.single.$2.single)['is_mocked'], isTrue);
      gps.add(at(t0.add(const Duration(seconds: 3))));
      await pumpEventQueue();
      expect(t.mocked.value, isFalse, reason: 'kembali normal');
      await t.stop();
    },
  );

  test('arah GPS hanya saat bergerak; tanpa data arah bukan utara (0)', () {
    Position gps({double heading = 0, bool has = false, double speed = 0}) =>
        Position(
          latitude: -6.2,
          longitude: 106.8,
          timestamp: t0,
          accuracy: 5,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: heading,
          headingAccuracy: 0,
          speed: speed,
          speedAccuracy: 0,
          hasHeading: has,
        );
    expect(positionFromGps(gps()).heading, isNull);
    expect(positionFromGps(gps(speed: 8)).heading, isNull);
    expect(positionFromGps(gps(heading: 90, has: true)).heading, isNull);
    expect(positionFromGps(gps(heading: 90, has: true, speed: 8)).heading, 90);
    expect(positionFromGps(gps(has: true, speed: 8)).heading, 0);
  });

  test(
    'sesi habis: titik GPS tetap di antrean, bukan dianggap terkirim',
    () async {
      final saved = <String, List<TripPosition>>{};
      final t = TripTracker(
        ensurePermission: () async => permission,
        serviceEnabled: () async => serviceOn,
        positions: (_) => gps.stream,
        queue: (
          load: (trip) async => saved[trip] ?? const [],
          save: (trip, pending) async => saved[trip] = List.of(pending),
        ),
      );
      await t.start('TRP-1');
      gps.add(at(t0));
      await pumpEventQueue();
      await t.stop();
      expect(saved['TRP-1'], hasLength(1));
    },
  );
}
