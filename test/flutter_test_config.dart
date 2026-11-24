import 'dart:async';
import 'dart:io';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/reimburse/reimburse_store.dart';
import 'package:moover/ui/trip/trip_detail_screen.dart' show fetchRoute;
import 'package:moover/ui/trip/trip_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
  setUp(() => fetchRoute = (_) async => null);
  await testMain();
}
