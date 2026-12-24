import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../login/session.dart';
import '../main_menu/mock_data.dart';

/// Absensi lewat API (pemilik project 2026-12-24, server staging):
/// GET /app/attendance/today, GET /app/attendance, POST clock-in/out
/// (multipart, selfie ≤1 MB). Waktu = jam server; "berhasil" hanya setelah
/// 201 (D10).

/// Batas foto server.
const maxPhotoBytes = 1024 * 1024;

/// Lokasi HP untuk absensi (izin "saat app digunakan", sama dengan trip);
/// null = izin ditolak / GPS mati / lewat 10 dtk: absensi tetap terkirim
/// tanpa lokasi (server: lat/lng opsional). Tes menggantinya.
Future<LatLng?> Function() currentPoint = () async {
  try {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 10),
      ),
    );
    return LatLng(p.latitude, p.longitude);
  } on Exception {
    return null;
  }
};

/// Status hari ini + riwayat ke [clockIn]/[clockOut]/[serverTimeLogs].
/// Gagal (offline): nilai lama tetap.
Future<void> loadAttendance() async {
  try {
    final [today, history] = await Future.wait([
      session.authed('GET', '/app/attendance/today'),
      session.authed('GET', '/app/attendance?page_size=60'),
    ]);
    applyAttendanceDay(today);
    serverTimeLogs.value = [
      for (final d in (history! as Map)['items'] as List)
        if (_day(d) case (final i?, final o?)) (clockIn: i, clockOut: o),
    ];
  } on ApiException catch (e) {
    debugPrint('Absensi belum dimuat: ${e.code}');
  }
}

/// POST clock-in/out. [photoPath] null = simulasi tanpa kamera (debug):
/// ditolak di sini, server mewajibkan foto. Gagal = [ApiException] dengan
/// pesan siap tampil.
Future<void> punch({
  required bool out,
  required String photoPath,
  LatLng? point,
}) async {
  final j = await session.authed(
    'POST',
    '/app/attendance/${out ? 'clock-out' : 'clock-in'}',
    form: (
      fields: {
        if (point != null) ...{
          'lat': '${point.latitude}',
          'lng': '${point.longitude}',
        },
      },
      files: [('photo', photoPath)],
    ),
  );
  applyAttendanceDay(j);
  // Riwayat Time Log ikut baru (hari ini setelah clock-out).
  if (out) unawaited(loadAttendance());
}

/// `MAttendanceDay` → [clockIn]/[clockOut].
@visibleForTesting
void applyAttendanceDay(Object? j) {
  final (i, o) = _day(j);
  clockIn.value = i;
  clockOut.value = o;
}

(Punch?, Punch?) _day(Object? j) => switch (j) {
  {'clock_in': final i, 'clock_out': final o} => (_punch(i), _punch(o)),
  _ => (null, null),
};

Punch? _punch(Object? j) => switch (j) {
  {'at': final String at} => (
    at: DateTime.parse(at).toLocal(),
    photo: j['photo_url'] as String?,
    point: switch (j['location']) {
      {'lat': final num lat, 'lng': final num lng} => LatLng(
        lat.toDouble(),
        lng.toDouble(),
      ),
      _ => null,
    },
  ),
  _ => null,
};
