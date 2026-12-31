import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../login/session.dart';
import '../main_menu/mock_data.dart';
import '../reimburse/reimburse_store.dart' show deleteLocalPhotos;

const maxPhotoBytes = 1024 * 1024;

/// Lokasi + tanda lokasi tiruan (fake GPS) untuk absensi.
typedef GpsPoint = ({LatLng point, bool mocked});

Future<GpsPoint?> Function() currentPoint = () async {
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
    return (point: LatLng(p.latitude, p.longitude), mocked: p.isMocked);
  } on Exception {
    return null;
  }
};

Future<void> loadAttendance() async {
  try {
    final [today, history] = await Future.wait([
      session.authed('GET', '/app/attendance/today'),
      session.authed('GET', '/app/attendance?page_size=60'),
    ]);
    applyAttendanceDay(today);
    final logs = <TimeLog>[];
    for (final d in (history! as Map)['items'] as List) {
      if (_day(d) case (final i?, final o?)) {
        logs.add((clockIn: i, clockOut: o));
        if ((d as Map)['status'] case final String status) {
          serverComplete[i.at] = status == 'completed';
        }
      }
    }
    serverTimeLogs.value = logs;
  } on ApiException catch (e) {
    debugPrint('Absensi belum dimuat: ${e.code}');
  }
}

Future<void> punch({
  required bool out,
  required String photoPath,
  GpsPoint? point,
}) async {
  final j = await session.authed(
    'POST',
    '/app/attendance/${out ? 'clock-out' : 'clock-in'}',
    form: (
      fields: {
        if (point != null) ...{
          'lat': '${point.point.latitude}',
          'lng': '${point.point.longitude}',
          'is_mocked': '${point.mocked}',
        },
      },
      files: [('photo', photoPath)],
    ),
  );
  await deleteLocalPhotos([photoPath]);
  applyAttendanceDay(j);
  if (out) unawaited(loadAttendance());
}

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
