import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../login/session.dart';

/// Posisi saat trip berjalan (U25, KAK §5.3.2). Keputusan pemilik project
/// 2026-12-04: tiap 5 menit selama on_trip, juga saat layar mati (Android
/// foreground service + notifikasi tetap, izin "saat app digunakan" saja);
/// izin ditolak = trip tetap jalan + banner. Kontrak: POST
/// /trips/{number}/positions (docs/openapi.json).
///
/// ponytail: belum ada backend; [send] demo hanya mencatat jumlah titik.
/// Antrean di memori, hilang bila app ditutup paksa (Q-T5). iOS belum
/// (Info.plist belum diubah, pemilik project 2026-12-04: Android saja).
typedef TripPosition = ({
  DateTime at,
  double lat,
  double lng,
  double? accuracyM,
  double? speedKmh,
  double? heading,
});

/// JSON kontrak `TripPosition`.
Map<String, Object?> positionJson(TripPosition p) => {
  'at': p.at.toIso8601String(),
  'lat': p.lat,
  'lng': p.lng,
  'accuracy_m': p.accuracyM,
  'speed_kmh': p.speedKmh,
  'heading': p.heading,
};

/// Status berbagi lokasi untuk banner S08.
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

  /// Interval kirim ke server (pemilik project 2026-12-04).
  static const interval = Duration(minutes: 5);

  /// Baca GPS untuk marker S08 agar bergerak mulus (pemilik project
  /// 2026-12-04), hanya saat layar trip tampil di depan (hemat baterai,
  /// 2026-12-17); selain itu cukup tiap [interval]. Kirim tetap tiap
  /// [interval].
  static const readEvery = Duration(seconds: 3);

  final Future<LocationPermission> Function() _ensurePermission;
  final Future<bool> Function() _serviceEnabled;
  final Stream<TripPosition> Function(Duration every) _positions;
  final Future<void> Function(String, List<TripPosition>) _send;

  final state = ValueNotifier(TrackingState.off);

  /// Posisi terakhir untuk marker S08; null = belum ada / berhenti.
  final position = ValueNotifier<TripPosition?>(null);
  final _queue = <TripPosition>[];
  StreamSubscription<TripPosition>? _sub;
  String? _trip;
  DateTime? _lastSent;

  /// Layar trip (S08) tampil dan app di depan: baca tiap [readEvery].
  bool _watching = false;

  /// Interval baca GPS saat ini.
  Duration get readInterval => _watching ? readEvery : interval;

  /// Titik belum terkirim (gagal kirim / sinyal hilang).
  @visibleForTesting
  List<TripPosition> get pending => List.unmodifiable(_queue);

  /// Mulai saat Start Trip atau saat trip berjalan dipulihkan.
  Future<void> start(String trip) async {
    if (_trip == trip && _sub != null) return;
    await stop();
    _trip = trip;
    state.value = TrackingState.starting;
    final permission = await _ensurePermission();
    if (_trip != trip) return; // dihentikan saat menunggu izin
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
    if (trip == null || old == null) return; // berlaku saat start
    old.cancel();
    _listen(trip);
  }

  /// Ulangi setelah driver mengubah izin atau menyalakan GPS.
  Future<void> retry() async {
    final trip = _trip;
    if (trip == null) return;
    _trip = null;
    await start(trip);
  }

  /// Saat End/Cancel Trip atau logout: kirim sisa antrean lalu berhenti.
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
    // Titik pertama langsung; berikutnya tiap [interval].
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
      // Tetap di antrean; ikut terkirim bersama titik berikutnya.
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

/// GPS Android sebagai foreground service: tetap jalan saat layar mati.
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
          // ponytail: true butuh izin WAKE_LOCK (tidak ada di manifest);
          // tanpa izin, GPS gagal total dan marker mobil tidak pernah muncul
          // (ditemukan di HP 2026-12-24). Foreground service tetap menerima
          // lokasi saat layar mati. Bila titik layar-mati jarang/terlambat:
          // tambah WAKE_LOCK di AndroidManifest (perlu persetujuan) lalu true.
          enableWakeLock: false,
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

/// POST /app/trips/{trip}/positions (idempoten per titik; maks 500).
/// Tanpa sesi: tidak dikirim. Tidak mencatat koordinat ke log.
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

/// Satu tracker untuk app; tes menggantinya dengan GPS/kirim palsu.
TripTracker tripTracker = TripTracker();

/// Buka pengaturan izin app / GPS (tes menggantinya).
Future<bool> Function() openLocationAppSettings = Geolocator.openAppSettings;
Future<bool> Function() openLocationServiceSettings =
    Geolocator.openLocationSettings;
