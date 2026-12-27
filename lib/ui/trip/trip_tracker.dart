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
});

Map<String, Object?> positionJson(TripPosition p) => {
  'at': p.at.toIso8601String(),
  'lat': p.lat,
  'lng': p.lng,
  'accuracy_m': p.accuracyM,
  'speed_kmh': p.speedKmh,
  'heading': p.heading,
};

enum TrackingState { off, starting, sharing, denied, serviceOff }

class TripTracker {
  TripTracker({
    Future<LocationPermission> Function()? ensurePermission,
    Future<bool> Function()? serviceEnabled,
    Stream<TripPosition> Function(Duration every)? positions,
    Future<void> Function(String trip, List<TripPosition> batch)? send,
  }) : _ensurePermission = ensurePermission ?? _requestPermission,
       _serviceEnabled = serviceEnabled ?? Geolocator.isLocationServiceEnabled,
       _positions = positions ?? _gpsStream,
       _send = send ?? _serverSend;

  static const interval = Duration(minutes: 5);

  static const readEvery = Duration(seconds: 3);

  final Future<LocationPermission> Function() _ensurePermission;
  final Future<bool> Function() _serviceEnabled;
  final Stream<TripPosition> Function(Duration every) _positions;
  final Future<void> Function(String, List<TripPosition>) _send;

  final state = ValueNotifier(TrackingState.off);

  final position = ValueNotifier<TripPosition?>(null);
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
    await sub?.cancel();
    if (trip != null) await _flush(trip);
    _queue.clear();
  }

  void _onPosition(String trip, TripPosition p) {
    if (_trip != trip) return;
    position.value = p;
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
  }
}

Future<LocationPermission> _requestPermission() async {
  final now = await Geolocator.checkPermission();
  return now == LocationPermission.denied
      ? Geolocator.requestPermission()
      : now;
}

Stream<TripPosition> _gpsStream(Duration every) =>
    Geolocator.getPositionStream(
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
    ).map(
      (p) => (
        at: p.timestamp,
        lat: p.latitude,
        lng: p.longitude,
        accuracyM: p.accuracy,
        speedKmh: p.speed < 0 ? null : p.speed * 3.6,
        heading: p.heading < 0 ? null : p.heading,
      ),
    );

Future<void> _serverSend(String trip, List<TripPosition> batch) async {
  if (session.driver == null) {
    debugPrint('Posisi trip $trip: ${batch.length} titik (tanpa sesi)');
    return;
  }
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
