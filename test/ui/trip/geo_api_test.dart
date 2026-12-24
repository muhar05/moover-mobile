import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moover/ui/login/session.dart';
import 'package:moover/ui/trip/trip_detail_screen.dart';

import '../../fake_api.dart';

// Peta lewat API Moover (2026-12-17): fungsi asli (bukan pengganti tes)
// memanggil /app/geo/* dengan token; respons = server asli (diuji langsung).

RoadRoute road(List<LatLng> p) => (line: p, meters: 1000, seconds: 60);

void main() {
  late FakeApi api;
  // Fungsi asli disimpan sebelum tes lain menggantinya.
  final realRoute = fetchRoute;
  final realReverse = reverseGeocode;
  final realSearch = searchPlaces;

  setUp(() async {
    api = FakeApi();
    session = Session(http: api.call, store: MemoryStore().store);
    await session.login(fakePn, fakePassword);
    api.calls.clear();
  });

  test(
    'rute: POST /app/geo/route {points} dengan token, MRoute → RoadRoute',
    () async {
      api.overrides['/app/geo/route'] = (_) => (
        status: 200,
        body: {
          'line': [
            {'lat': -6.18649, 'lng': 106.834101},
            {'lat': -6.2607, 'lng': 106.8105},
          ],
          'distance_m': 11136.9,
          'duration_s': 746.2,
        },
      );
      final r = await realRoute(const [
        LatLng(-6.1865, 106.834),
        LatLng(-6.2607, 106.8105),
      ]);
      expect(r!.meters, 11136.9);
      final (method, path, json, token) = api.calls.single;
      expect((method, path, token), ('POST', '/app/geo/route', 'akses-1'));
      expect(json, {
        'points': [
          {'lat': -6.1865, 'lng': 106.834},
          {'lat': -6.2607, 'lng': 106.8105},
        ],
      });
    },
  );

  test('rute 404/503: null (garis lurus); maks. 25 titik dikirim', () async {
    for (final status in [404, 503]) {
      api.overrides['/app/geo/route'] = (_) => err(status, 'X', 'x');
      expect(await realRoute(const [LatLng(0, 0), LatLng(1, 1)]), isNull);
    }
    api.overrides['/app/geo/route'] = (_) => err(404, 'NOT_FOUND', 'x');
    await realRoute([for (var i = 0; i < 30; i++) LatLng(i / 100, 0)]);
    expect(((api.calls.last.$3! as Map)['points'] as List).length, 25);
    // Satu titik: tidak memanggil server (server minta 2–25).
    api.calls.clear();
    expect(await realRoute(const [LatLng(0, 0)]), isNull);
    expect(api.calls, isEmpty);
  });

  test('nama tempat: GET /app/geo/reverse?lat&lng; 404 → null', () async {
    api.overrides['/app/geo/reverse'] = (_) => (
      status: 200,
      body: {
        'name': 'Menara BRILiaN',
        'address': 'Jl. Jenderal Gatot Subroto, Jakarta Selatan',
        'coords': {'lat': -6.2407, 'lng': 106.8364},
      },
    );
    expect(
      await realReverse(const LatLng(-6.2407, 106.8364)),
      'Menara BRILiaN',
    );
    final uri = api.calls.single;
    expect(uri.$2, '/app/geo/reverse');
    api.overrides['/app/geo/reverse'] = (_) => err(404, 'NOT_FOUND', 'x');
    expect(await realReverse(const LatLng(0, -160)), isNull);
  });

  test('cari tempat: GET /app/geo/search?q (di-encode) → daftar', () async {
    Uri? sent;
    session = Session(
      http: (m, u, {json, token, form}) {
        if (u.path.endsWith('/app/geo/search')) sent = u;
        return api.call(m, u, json: json, token: token);
      },
      store: MemoryStore().store,
    );
    await session.login(fakePn, fakePassword);
    api.overrides['/app/geo/search'] = (_) => (
      status: 200,
      body: [
        {
          'name': 'Hotel Bidakara Jakarta',
          'address': null,
          'coords': {'lat': -6.2418, 'lng': 106.8414},
        },
      ],
    );
    final found = await realSearch('Bidakara & Co');
    expect(found.single.name, 'Hotel Bidakara Jakarta');
    expect(sent!.queryParameters['q'], 'Bidakara & Co');
  });

  test('cari tempat 422 (q < 3 huruf): pesan server diteruskan', () async {
    api.overrides['/app/geo/search'] = (_) =>
        err(422, 'VALIDATION', 'Data tidak valid.', [
          {'field': 'q', 'message': 'Ketik 3 sampai 120 karakter'},
        ]);
    await expectLater(
      realSearch('ab'),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 422)),
    );
  });

  group('cache rute (2026-12-17)', () {
    const a = [LatLng(-6.1865, 106.834), LatLng(-6.2607, 106.8105)];
    const b = [LatLng(-6.2607, 106.8105), LatLng(-6.1865, 106.834)];
    late int calls;
    late List<RoadRoute?> answers;
    Future<RoadRoute?> load(List<LatLng> p) async {
      calls++;
      return answers.isEmpty ? road(p) : answers.removeAt(0);
    }

    setUp(() {
      clearRouteCache();
      calls = 0;
      answers = [];
    });

    test('titik sama: diminta sekali, hasil sama', () async {
      final first = await cachedRoute(a, load);
      final again = await cachedRoute(a, load);
      expect(calls, 1);
      expect(identical(first, again), isTrue);
      await cachedRoute(b, load); // urutan beda = rute beda
      expect(calls, 2);
    });

    test('permintaan bersamaan dipakai bersama', () async {
      final results = await Future.wait([
        cachedRoute(a, load),
        cachedRoute(a, load),
      ]);
      expect(calls, 1);
      expect(identical(results[0], results[1]), isTrue);
    });

    test('gagal / null tidak disimpan: dicoba lagi berikutnya', () async {
      answers = [null];
      expect(await cachedRoute(a, load), isNull);
      expect(await cachedRoute(a, load), isNotNull);
      expect(calls, 2);
      Future<RoadRoute?> boom(List<LatLng> _) async {
        calls++;
        throw Exception('offline');
      }

      clearRouteCache();
      await expectLater(cachedRoute(a, boom), throwsException);
      expect(await cachedRoute(a, load), isNotNull);
    });

    test('maks. 50 rute: yang paling lama dibuang', () async {
      for (var i = 0; i < 51; i++) {
        await cachedRoute([LatLng(i / 1000, 0), const LatLng(1, 1)], load);
      }
      expect(calls, 51);
      await cachedRoute([const LatLng(50 / 1000, 0), const LatLng(1, 1)], load);
      expect(calls, 51, reason: 'terbaru masih tersimpan');
      await cachedRoute([const LatLng(0, 0), const LatLng(1, 1)], load);
      expect(calls, 52, reason: 'yang pertama sudah dibuang');
    });

    test('rute yang baru dibuka tidak dibuang lebih dulu', () async {
      List<LatLng> p(int i) => [LatLng(i / 1000, 0), const LatLng(1, 1)];
      for (var i = 0; i < 50; i++) {
        await cachedRoute(p(i), load);
      }
      await cachedRoute(p(0), load); // dibuka lagi → jadi terbaru
      await cachedRoute(p(50), load); // penuh: buang yang paling lama (p1)
      final before = calls;
      await cachedRoute(p(0), load);
      expect(calls, before, reason: 'p0 masih tersimpan');
      await cachedRoute(p(1), load);
      expect(calls, before + 1, reason: 'p1 yang dibuang');
    });

    test('lewat fetchRoute asli: server dipanggil sekali per rute', () async {
      api.overrides['/app/geo/route'] = (_) => (
        status: 200,
        body: {
          'line': [
            {'lat': -6.1865, 'lng': 106.834},
            {'lat': -6.2607, 'lng': 106.8105},
          ],
          'distance_m': 11136.9,
          'duration_s': 746.2,
        },
      );
      await realRoute(a);
      await realRoute(a);
      expect(api.calls.where((c) => c.$2 == '/app/geo/route'), hasLength(1));
    });
  });
}
