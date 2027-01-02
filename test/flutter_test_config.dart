import 'dart:async';
import 'dart:io';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/core/widgets/offline_banner.dart';
import 'package:moover/ui/login/app_data.dart';
import 'package:moover/ui/login/session.dart';
import 'package:moover/ui/main_menu/mock_data.dart' show serverComplete;
import 'package:moover/ui/onboarding/onboarding_screen.dart';
import 'package:moover/ui/reimburse/reimburse_store.dart';
import 'package:moover/ui/trip/trip_detail_screen.dart'
    show clearRouteCache, fetchRoute;
import 'package:moover/ui/trip/trip_store.dart';
import 'package:moover/ui/trip/trip_tracker.dart';
import 'package:geolocator/geolocator.dart' show LocationPermission;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_api.dart';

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
  setUp(
    () => tripTracker = TripTracker(
      ensurePermission: () async => LocationPermission.denied,
      serviceEnabled: () async => false,
      positions: (_) => const Stream.empty(),
      send: (_, _) async {},
    ),
  );
  setUp(() {
    final api = FakeApi();
    session = Session(http: api.call, store: MemoryStore().store);
    serverComplete.clear();
    onboardingStore = (MemoryStore()..value = '1').store;
    appData = AppData(referenceStore: MemoryStore().store);
    connection = Connection(
      changes: () => const Stream.empty(),
      check: () async => const [],
    );
  });
  await testMain();
}
