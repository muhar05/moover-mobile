import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moover/ui/attendance/attendance_api.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:moover/ui/login/app_data.dart';
import 'package:moover/ui/login/session.dart';
import 'package:moover/ui/main_menu/main_menu_screen.dart';
import 'package:moover/ui/main_menu/mock_data.dart';
import 'package:moover/ui/time_log/time_log_screen.dart';
import 'package:moover/ui/trip/trip_store.dart';

import '../fake_api.dart';

// Absensi + trip dari server (pemilik project 2026-12-24, staging). Bentuk
// respons = server asli 2026-12-24 (nilai fiktif).

Map<String, Object?> tripJson({
  String number = 'TRP-UJI-0001',
  String status = 'scheduled',
  String? startedAt,
  List<Map<String, Object?>>? stops,
}) => {
  'number': number,
  'type': null,
  'request_number': null,
  'scheduled_at': '2030-01-02T09:30:00+07:00',
  'origin': 'Gedung Asal Uji',
  'origin_coords': {'lat': -6.24, 'lng': 106.84},
  'destination': 'Kantor Tujuan Uji',
  'destination_address': 'Jl. Uji No. 1',
  'destination_coords': {'lat': -6.25, 'lng': 106.83},
  'stops':
      stops ??
      [
        {
          'seq': 0,
          'name': 'Kantor Tujuan Uji',
          'address': 'Jl. Uji No. 1',
          'coords': {'lat': -6.25, 'lng': 106.83},
          'arrived_at': null,
        },
      ],
  'passengers': [
    {'name': 'Penumpang Uji', 'division': 'Divisi Uji'},
  ],
  'status': status,
  'started_at': startedAt,
  'ended_at': null,
  'cancel_reason': null,
  'feedback': null,
  'feedback_qr': null,
};

Map<String, Object?> punchJson(String at) => {
  'at': at,
  'photo_url': 'https://s3.uji.example/foto.jpg',
  'location': {'lat': -6.2406, 'lng': 106.8363, 'accuracy_m': null},
};

void main() {
  late FakeApi api;

  setUp(() async {
    api = FakeApi();
    session = Session(http: api.call, store: MemoryStore().store);
    await session.login(fakePn, fakePassword);
    serverTrips.value = null;
    serverTimeLogs.value = null;
    clockIn.value = clockOut.value = null;
    currentPoint = () async => const LatLng(-6.2, 106.8);
  });
  tearDown(() {
    clearServerTrips();
    clockIn.value = clockOut.value = null;
    serverTimeLogs.value = null;
  });

  group('absensi', () {
    test('hari ini + riwayat dari server; hari tanpa clock-out tidak masuk '
        'Time Log', () async {
      api.overrides['/app/attendance/today'] = (_) => (
        status: 200,
        body: {
          'date': '2030-01-02',
          'clock_in': punchJson('2030-01-02T07:27:00+07:00'),
          'clock_out': null,
        },
      );
      api.overrides['/app/attendance'] = (_) => (
        status: 200,
        body: {
          'items': [
            {
              'date': '2030-01-01',
              'clock_in': punchJson('2030-01-01T07:25:00+07:00'),
              'clock_out': punchJson('2030-01-01T17:05:00+07:00'),
              'status': 'completed',
              'work_minutes': 580,
            },
            {
              'date': '2029-12-31',
              'clock_in': punchJson('2029-12-31T07:25:00+07:00'),
              'clock_out': null,
              'status': 'incomplete',
            },
          ],
          'page': 1,
          'page_size': 60,
          'total': 2,
        },
      );
      await loadAttendance();
      expect(
        clockIn.value?.at,
        DateTime.parse('2030-01-02T07:27:00+07:00').toLocal(),
      );
      expect(clockIn.value?.point, const LatLng(-6.2406, 106.8363));
      expect(clockOut.value, isNull);
      final logs = timeLogs();
      expect(logs, hasLength(1), reason: 'tanpa contoh demo saat login');
      expect(logs.single.clockOut.photo, startsWith('https://'));
    });

    test(
      'clock-in: multipart foto + lokasi; diterima = status dari server',
      () async {
        final photo = File('${Directory.systemTemp.path}/selfie-uji.jpg')
          ..writeAsBytesSync(List.filled(1000, 1));
        addTearDown(photo.deleteSync);
        api.overrides['/app/attendance/clock-in'] = (_) => (
          status: 201,
          body: {
            'date': '2030-01-02',
            'clock_in': punchJson('2030-01-02T07:31:00+07:00'),
            'clock_out': null,
          },
        );
        await punch(
          out: false,
          photoPath: photo.path,
          point: const LatLng(-6.2, 106.8),
        );
        final (method, path, form, _) = api.calls.last;
        expect((method, path), ('POST', '/app/attendance/clock-in'));
        final f = form! as Multipart;
        expect(f.files, {'photo': photo.path});
        expect(f.fields, {'lat': '-6.2', 'lng': '106.8'});
        // Waktu = jam server, bukan jam HP.
        expect(
          clockIn.value?.at,
          DateTime.parse('2030-01-02T07:31:00+07:00').toLocal(),
        );
      },
    );

    test(
      'ditolak server (409): status tidak berubah, pesan diteruskan',
      () async {
        api.overrides['/app/attendance/clock-in'] = (_) =>
            err(409, 'ALREADY', 'Anda sudah clock-in hari ini.');
        await expectLater(
          punch(out: false, photoPath: '/tidak/ada.jpg'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              'Anda sudah clock-in hari ini.',
            ),
          ),
        );
        expect(clockIn.value, isNull);
      },
    );

    test('Lengkap mengikuti jam tutup server (17.00), bukan 16.30', () async {
      TimeLog day(int h, int m) => (
        clockIn: (at: DateTime(2030, 1, 2, 7), photo: null, point: null),
        clockOut: (at: DateTime(2030, 1, 2, h, m), photo: null, point: null),
      );
      expect(isComplete(day(16, 45)), isTrue, reason: 'demo 16.30');
      await appData.load(); // fakeReferenceJson: 08:00–17:00
      expect(isComplete(day(16, 45)), isFalse);
      expect(isComplete(day(17, 0)), isTrue);
    });
  });

  group('trip', () {
    test('hari ini + riwayat dari server menggantikan data contoh', () async {
      api.overrides['/app/trips/today'] = (_) =>
          (status: 200, body: [tripJson()]);
      api.overrides['/app/trips'] = (_) => (
        status: 200,
        body: {
          'items': [
            {...tripJson(number: 'TRP-UJI-0000', status: 'completed')},
          ],
          'page': 1,
          'page_size': 100,
          'total': 1,
        },
      );
      expect(todayTrips(), isEmpty, reason: 'login, belum dimuat: kosong');
      await loadServerTrips();
      final t = todayTrips().single;
      expect(t.number, 'TRP-UJI-0001');
      expect(t.time, '09.30 WIB');
      expect(tripOrigin(t), 'Gedung Asal Uji');
      expect(tripDestination(t), 'Kantor Tujuan Uji');
      expect(statusOf(t).$1, 'Terjadwal');
      expect(tripPoints[t.number]?.$1, const LatLng(-6.24, 106.84));
      expect(tripPassengers[t.number]?.single.name, 'Penumpang Uji');
      expect(pastTrips().map((t) => t.number), ['TRP-UJI-0000']);
      // Trip hari ini yang selesai muncul juga di riwayat server: sekali saja.
      api.overrides['/app/trips/today'] = (_) =>
          (status: 200, body: [tripJson(status: 'completed')]);
      api.overrides['/app/trips'] = (_) => (
        status: 200,
        body: {
          'items': [tripJson(status: 'completed')],
          'page': 1,
          'total': 1,
        },
      );
      await loadServerTrips();
      expect(pastTrips().map((t) => t.number), ['TRP-UJI-0001']);
      expect(statusOf(pastTrips().single).$1, 'Selesai');
    });

    test(
      'trip on_trip di server = trip berjalan di app (pulih saat dibuka)',
      () async {
        api.overrides['/app/trips/today'] = (_) => (
          status: 200,
          body: [
            tripJson(status: 'on_trip', startedAt: '2030-01-02T09:35:00+07:00'),
          ],
        );
        api.overrides['/app/trips'] = (_) =>
            (status: 200, body: {'items': <Object?>[], 'page': 1, 'total': 0});
        await loadServerTrips();
        expect(activeTrip.value?.trip.number, 'TRP-UJI-0001');
        expect(
          activeTrip.value?.startedAt,
          DateTime.parse('2030-01-02T09:35:00+07:00').toLocal(),
        );
      },
    );

    test(
      'Start → POST /start; ditolak (belum clock-in) = tetap Terjadwal',
      () async {
        api.overrides['/app/trips/today'] = (_) =>
            (status: 200, body: [tripJson()]);
        api.overrides['/app/trips'] = (_) =>
            (status: 200, body: {'items': <Object?>[], 'page': 1, 'total': 0});
        await loadServerTrips();
        final t = todayTrips().single;
        api.overrides['/app/trips/TRP-UJI-0001/start'] = (_) =>
            err(403, 'NOT_CLOCKED_IN', 'Clock-in dulu sebelum memulai trip.');
        await expectLater(tripAction(t, 'start'), throwsA(isA<ApiException>()));
        expect(statusOf(t).$1, 'Terjadwal');
        expect(activeTrip.value, isNull);

        api.overrides['/app/trips/TRP-UJI-0001/start'] = (_) => (
          status: 200,
          body: tripJson(
            status: 'on_trip',
            startedAt: '2030-01-02T09:40:00+07:00',
          ),
        );
        await tripAction(t, 'start');
        expect(statusOf(t), onTrip);
        expect(activeTrip.value?.trip.number, t.number);
        expect(todayTrips().single.status, onTrip.$1);
      },
    );

    test('End → Menunggu Feedback, trip berjalan selesai', () async {
      api.overrides['/app/trips/today'] = (_) => (
        status: 200,
        body: [tripJson(status: 'on_trip', startedAt: '2030-01-02T09:35:00Z')],
      );
      api.overrides['/app/trips'] = (_) =>
          (status: 200, body: {'items': <Object?>[], 'page': 1, 'total': 0});
      await loadServerTrips();
      final t = todayTrips().single;
      api.overrides['/app/trips/TRP-UJI-0001/end'] = (_) =>
          (status: 200, body: tripJson(status: 'waiting_feedback'));
      await tripAction(t, 'end');
      expect(statusOf(t), waitingFeedback);
      expect(activeTrip.value, isNull);
    });

    testWidgets('Beranda saat login: jadwal dari server, bukan contoh', (
      tester,
    ) async {
      api.overrides['/app/trips/today'] = (_) =>
          (status: 200, body: [tripJson()]);
      api.overrides['/app/trips'] = (_) =>
          (status: 200, body: {'items': <Object?>[], 'page': 1, 'total': 0});
      api.overrides['/app/attendance/today'] = (_) => (
        status: 200,
        body: {'date': '2030-01-02', 'clock_in': null, 'clock_out': null},
      );
      api.overrides['/app/attendance'] = (_) =>
          (status: 200, body: {'items': <Object?>[], 'page': 1, 'total': 0});
      await tester.pumpWidget(
        MaterialApp(
          theme: mooverTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const MainMenuScreen(),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.runAsync(loadServerTrips);
      await tester.pump();
      expect(find.text('Kantor Tujuan Uji'), findsWidgets);
      expect(find.textContaining('(contoh)'), findsNothing);
      expect(
        api.calls.map((c) => c.$2),
        containsAll(['/app/attendance/today', '/app/trips/today']),
      );
    });
  });
}
