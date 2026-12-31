import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../login/session.dart';

typedef TripPosition = ({
  DateTime at,
  double lat,
  double lng,
  double? accuracyM,
  double? speedKmh,
  double? heading,
  // Android "lokasi tiruan" (app fake GPS). Server yang menilai.
  bool mocked,
});

Map<String, Object?> positionJson(TripPosition p) => {
  'at': p.at.toIso8601String(),
  'lat': p.lat,
  'lng': p.lng,
  'accuracy_m': p.accuracyM,
  'speed_kmh': p.speedKmh,
  'heading': p.heading,
  'is_mocked': p.mocked,
};

enum TrackingState { off, starting, sharing, denied, serviceOff }

/// Antrean titik belum terkirim yang bertahan saat app ditutup paksa.
typedef PositionQueue = ({
  Future<List<TripPosition>> Function(String trip) load,
  Future<void> Function(String trip, List<TripPosition> pending) save,
});

/// Tanpa penyimpanan (tes / bawaan sebelum DB siap).
final PositionQueue memoryQueue = (
  load: (_) async => const <TripPosition>[],
  save: (_, _) async {},
);

/// Diisi trip_store.dart (SQLite); tes memakai [memoryQueue].
PositionQueue positionQueue = memoryQueue;

class TripTracker {
  TripTracker({
    Future<LocationPermission> Function()? ensurePermission,
    Future<bool> Function()? serviceEnabled,
    Stream<TripPosition> Function(Duration every)? positions,
    Future<void> Function(String trip, List<TripPosition> batch)? send,
    PositionQueue? queue,
  }) : _queueStore = queue,
       _ensurePermission = ensurePermission ?? _requestPermission,
       _serviceEnabled = serviceEnabled ?? Geolocator.isLocationServiceEnabled,
       _positions = positions ?? _gpsStream,
       _send = send ?? _serverSend;

  static const interval = Duration(minutes: 5);

  static const readEvery = Duration(seconds: 3);

  final Future<LocationPermission> Function() _ensurePermission;
  final Future<bool> Function() _serviceEnabled;
  final Stream<TripPosition> Function(Duration every) _positions;
  final Future<void> Function(String, List<TripPosition>) _send;
  final PositionQueue? _queueStore;
  PositionQueue get _store => _queueStore ?? positionQueue;

  final state = ValueNotifier(TrackingState.off);

  final position = ValueNotifier<TripPosition?>(null);

  /// Titik terakhir dari app fake GPS: banner peringatan di S08.
  final mocked = ValueNotifier(false);
  final _queue = <TripPosition>[];
  StreamSubscription<TripPosition>? _sub;
  String? _trip;
  DateTime? _lastSent;

  bool _watching = false;

  Duration get readInterval => _watching ? readEvery : interval;

  @visibleForTesting
  List<TripPosition> get pending => List.unmodifiable(_queue);

  Future<void> start(String trip) async {
    if (_trip == trip && _sub != null) return;
    await stop();
    _trip = trip;
    state.value = TrackingState.starting;
    // Titik tertunda dari sebelum app ditutup: ikut terkirim berikutnya.
    try {
      _queue.addAll(await _store.load(trip));
    } on Object catch (e) {
      debugPrint('Antrean posisi tidak terbaca: ${e.runtimeType}');
    }
    if (_trip != trip) return;
    final permission = await _ensurePermission();
    if (_trip != trip) return;
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever ||
        permission == LocationPermission.unableToDetermine) {
      state.value = TrackingState.denied;
      return;
    }
    if (!await _serviceEnabled()) {
      if (_trip == trip) state.value = TrackingState.serviceOff;
      return;
    }
    if (_trip != trip) return;
    state.value = TrackingState.sharing;
    _listen(trip);
  }

  void _listen(String trip) {
    _sub = _positions(readInterval).listen(
      (p) => _onPosition(trip, p),
      onError: (Object e) => debugPrint('GPS trip $trip gagal: $e'),
    );
  }

  /// S08 terbuka & app di depan = true; ditutup / layar mati = false.
  /// GPS dibuka ulang dengan interval baru; antrean & jadwal kirim tetap.
  /// Stream lama WAJIB ditutup dulu: geolocator_android memakai ulang stream
  /// yang masih didengar (pengaturan lama), jadi stream baru tidak pernah
  /// dibuat dan interval tertahan 5 menit (bug, ditemukan 2026-12-24).
  void watch(bool on) {
    if (_watching == on) return;
    _watching = on;
    final trip = _trip, old = _sub;
    if (trip == null || old == null) return;
    old.cancel();
    _listen(trip);
  }

  Future<void> retry() async {
    final trip = _trip;
    if (trip == null) return;
    _trip = null;
    await start(trip);
  }

  Future<void> stop() async {
    // Status dan trip diubah sebelum await: titik yang masih datang saat
    // stream ditutup diabaikan, dan banner langsung tahu sudah berhenti.
    final trip = _trip;
    final sub = _sub;
    _sub = null;
    _trip = null;
    _lastSent = null;
    state.value = TrackingState.off;
    position.value = null;
    mocked.value = false;
    await sub?.cancel();
    if (trip != null) await _flush(trip);
    _queue.clear();
  }

  Future<void> _persist(String trip) async {
    try {
      await _store.save(trip, List.of(_queue));
    } on Object catch (e) {
      debugPrint('Antrean posisi gagal disimpan: ${e.runtimeType}');
    }
  }

  void _onPosition(String trip, TripPosition p) {
    if (_trip != trip) return;
    position.value = p;
    mocked.value = p.mocked;
    final last = _lastSent;
    if (last != null && p.at.difference(last) < interval) return;
    _lastSent = p.at;
    _queue.add(p);
    _flush(trip);
  }

  Future<void> _flush(String trip) async {
    if (_queue.isEmpty) return;
    final batch = List.of(_queue);
    try {
      await _send(trip, batch);
      _queue.removeRange(0, batch.length);
    } on Object catch (e) {
      debugPrint('Posisi trip $trip belum terkirim (${batch.length}): $e');
    }
    await _persist(trip);
  }
}

Future<LocationPermission> _requestPermission() async {
  final now = await Geolocator.checkPermission();
  return now == LocationPermission.denied
      ? Geolocator.requestPermission()
      : now;
}

Stream<TripPosition> _gpsStream(Duration every) => Geolocator.getPositionStream(
  locationSettings: AndroidSettings(
    accuracy: LocationAccuracy.high,
    intervalDuration: every,
    foregroundNotificationConfig: const ForegroundNotificationConfig(
      notificationTitle: 'Moover membagikan lokasi trip',
      notificationText: 'Lokasi dikirim tiap 5 menit selama trip berjalan.',
      notificationChannelName: 'Lokasi trip',
      setOngoing: true,
      // Wajib izin WAKE_LOCK di AndroidManifest: tanpa itu GPS gagal
      // total (ditemukan di HP 2026-12-24); izin ditambah 2026-12-24.
      enableWakeLock: true,
    ),
  ),
).map(positionFromGps);

/// Arah hanya dipakai saat bergerak (≥1 m/dtk). Tanpa data arah plugin
/// mengisi 0 = utara: mobil dan peta berputar sendiri saat berhenti (bug).
@visibleForTesting
TripPosition positionFromGps(Position p) => (
  at: p.timestamp,
  lat: p.latitude,
  lng: p.longitude,
  accuracyM: p.accuracy,
  speedKmh: p.speed < 0 ? null : p.speed * 3.6,
  heading: p.hasHeading && p.speed >= 1 ? p.heading : null,
  mocked: p.isMocked,
);

Future<void> _serverSend(String trip, List<TripPosition> batch) async {
  if (session.driver == null) throw Session.endedError;
  await session.authed(
    'POST',
    '/app/trips/$trip/positions',
    json: {
      'positions': [for (final p in batch.take(500)) positionJson(p)],
    },
  );
}

TripTracker tripTracker = TripTracker();

Future<bool> Function() openLocationAppSettings = Geolocator.openAppSettings;
Future<bool> Function() openLocationServiceSettings =
    Geolocator.openLocationSettings;
