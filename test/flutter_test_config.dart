import 'dart:async';
import 'dart:io';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/core/widgets/offline_banner.dart';
import 'package:moover/ui/login/app_data.dart';
import 'package:moover/ui/login/session.dart';
import 'package:moover/ui/reimburse/reimburse_store.dart';
import 'package:moover/ui/trip/trip_detail_screen.dart'
    show clearRouteCache, fetchRoute;
import 'package:moover/ui/trip/trip_store.dart';
import 'package:moover/ui/trip/trip_tracker.dart';
import 'package:geolocator/geolocator.dart' show LocationPermission;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_api.dart';

/// Cache tile flutter_map (singleton, butuh path_provider) dibuat di sini,
/// di luar waktu palsu testWidgets; bila di dalam tes, tes berikutnya macet.
/// SQLite: FFI tanpa isolate + DB memori, seed ulang tiap tes. OSRM: lurus.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  BuiltInMapCachingProvider.getOrCreateInstance(
    cacheDirectory: Directory.systemTemp.createTempSync('moover_tiles').path,
  );
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  reimburseDbPath = inMemoryDatabasePath;
  tripDbPath = inMemoryDatabasePath;
  setUp(reimburseStore.reset);
  setUp(tripStore.reset);
  setUp(clearRouteCache);
  setUp(() => fetchRoute = (_) async => null);
  // Tanpa GPS/izin asli: izin ditolak, tidak ada yang dikirim.
  setUp(
    () => tripTracker = TripTracker(
      ensurePermission: () async => LocationPermission.denied,
      serviceEnabled: () async => false,
      positions: (_) => const Stream.empty(),
      send: (_, _) async {},
    ),
  );
  // Tanpa jaringan/Keystore: server palsu (bentuk respons server asli) +
  // penyimpanan memori. Tes mengganti [session] bila perlu.
  setUp(() {
    final api = FakeApi();
    session = Session(http: api.call, store: MemoryStore().store);
    appData = AppData();
    connection = Connection(
      changes: () => const Stream.empty(),
      check: () async => const [],
    );
  });
  await testMain();
}
