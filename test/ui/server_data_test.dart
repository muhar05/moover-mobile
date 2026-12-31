import 'dart:io';

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moover/ui/attendance/attendance_api.dart';
import 'package:moover/ui/attendance/attendance_screen.dart';
import 'package:moover/ui/core/widgets/widgets.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:moover/ui/login/app_data.dart';
import 'package:moover/ui/login/login_screen.dart';
import 'package:moover/ui/login/session.dart';
import 'package:moover/ui/main_menu/main_menu_screen.dart';
import 'package:moover/ui/main_menu/mock_data.dart';
import 'package:moover/ui/reimburse/reimburse_form_screen.dart';
import 'package:moover/ui/reimburse/reimburse_store.dart';
import 'package:moover/ui/time_log/time_log_screen.dart';
import 'package:moover/ui/trip/trip_detail_screen.dart';
import 'package:moover/ui/trip/trip_store.dart';

import '../fake_api.dart';
import 'attendance/attendance_screen_test.dart' show fakeCamera;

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
    currentPoint = () async =>
        (point: const LatLng(-6.2, 106.8), mocked: false);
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
        addTearDown(() => photo.existsSync() ? photo.deleteSync() : null);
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
          point: (point: const LatLng(-6.2, 106.8), mocked: true),
        );
        final (method, path, form, _) = api.calls.last;
        expect((method, path), ('POST', '/app/attendance/clock-in'));
        final f = form! as Multipart;
        expect(f.files, [('photo', photo.path)]);
        // Lokasi tiruan ikut dikirim apa adanya; server yang menilai.
        expect(f.fields, {'lat': '-6.2', 'lng': '106.8', 'is_mocked': 'true'});
        expect(
          clockIn.value?.at,
          DateTime.parse('2030-01-02T07:31:00+07:00').toLocal(),
        );
        expect(photo.existsSync(), isFalse, reason: 'selfie dihapus');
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

    test('ditolak validasi: alasan per field ikut tampil', () {
      final e = ApiException.fromBody(422, {
        'status': 422,
        'code': 'VALIDATION',
        'message': 'Data tidak valid.',
        'field_errors': [
          {'field': 'photo', 'message': 'Foto selfie wajib diunggah'},
        ],
      });
      expect(e.detail, 'Data tidak valid. Foto selfie wajib diunggah.');
      expect(
        const ApiException(409, 'ALREADY', 'Sudah clock-in.').detail,
        'Sudah clock-in.',
      );
      expect(
        ApiException.fromBody(500, {
          'status': 500,
          'code': 'INTERNAL',
          'message': 'Terjadi kesalahan pada server.',
          'request_id': 'abc123',
        }).detail,
        'Terjadi kesalahan pada server. (Kode: abc123)',
      );
    });

    test('Lengkap mengikuti jam tutup server (17.00), bukan 16.30', () async {
      TimeLog day(int h, int m) => (
        clockIn: (at: DateTime(2030, 1, 2, 7), photo: null, point: null),
        clockOut: (at: DateTime(2030, 1, 2, h, m), photo: null, point: null),
      );
      expect(isComplete(day(16, 45)), isTrue, reason: 'jam belum diketahui');
      await appData.load();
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

  group('paginasi', () {
    test('riwayat trip: semua halaman dimuat (100 per halaman)', () async {
      final asked = <String>[];
      api.overrides['/app/trips/today'] = (_) => (status: 200, body: []);
      api.overrides['/app/trips'] = (_) {
        final q = Uri.parse(api.lastUri!).queryParameters;
        asked.add('${q['page']}/${q['page_size']}');
        final page = int.parse(q['page']!);
        final n = page < 3 ? 100 : 5;
        return (
          status: 200,
          body: {
            'items': [
              for (var i = 0; i < n; i++)
                tripJson(number: 'TRP-UJI-$page-$i', status: 'completed'),
            ],
            'page': page,
            'page_size': 100,
            'total': 205,
          },
        );
      };
      await loadServerTrips();
      expect(asked, ['1/100', '2/100', '3/100']);
      expect(pastTrips(), hasLength(205));
    });
  });

  group('reimburse', () {
    Map<String, Object?> summary({String status = 'submitted'}) => {
      'id': 'RMB-00001',
      'number': 'RMB-203001-0001',
      'expense_date': '2030-01-02',
      'category': 'CAT-UJI',
      'category_label': 'Makan Uji',
      'amount': 54500,
      'status': status,
    };

    setUp(reimburseStore.reset);

    test('daftar dari server; kategori bebas (CAT-*) tetap tampil', () async {
      api.overrides['/app/reimbursements'] = (_) => (
        status: 200,
        body: {
          'items': [summary()],
          'page': 1,
          'page_size': 100,
          'total': 1,
        },
      );
      await reimburseStore.load();
      final r = reimburseStore.items!.single;
      expect((r.id, r.number), ('RMB-00001', 'RMB-203001-0001'));
      expect(
        (r.draft.category, r.draft.categoryLabel),
        ('CAT-UJI', 'Makan Uji'),
      );
      expect(r.draft.amount, 54500);
      expect(reimburseStore.isDetailed(r.id), isFalse);
    });

    test('detail: timeline, catatan tolak, transfer, nota URL', () async {
      api.overrides['/app/reimbursements'] = (_) => (
        status: 200,
        body: {
          'items': [summary(status: 'paid')],
          'page': 1,
          'total': 1,
        },
      );
      api.overrides['/app/reimbursements/RMB-00001'] = (_) => (
        status: 200,
        body: {
          ...summary(status: 'paid'),
          'description': 'Makan siang uji',
          'trip_number': 'TRP-UJI-0001',
          'receipt_photo_url': 'https://s3.uji.example/nota-1.jpg',
          'receipt_photo_urls': [
            'https://s3.uji.example/nota-1.jpg',
            'https://s3.uji.example/nota-2.jpg',
          ],
          'rejection_note': 'Nota buram',
          'transfer': {
            'transfer_date': '2030-01-05',
            'transfer_amount': 54500,
            'proof_url': 'https://s3.uji.example/bukti.png',
            'proof_mime': 'image/png',
          },
          'timeline': [
            {
              'status': 'submitted',
              'at': '2030-01-02T19:15:00+07:00',
              'actor_name': 'Driver Uji',
              'actor_role': 'driver',
              'note': null,
            },
            {
              'status': 'rejected',
              'at': '2030-01-03T08:00:00+07:00',
              'actor_name': 'Approver Uji',
              'actor_role': 'approver',
              'note': 'Nota buram',
            },
          ],
        },
      );
      await reimburseStore.load();
      expect(await reimburseStore.loadDetail('RMB-00001'), isNull);
      final r = reimburseStore.byId('RMB-00001')!;
      expect(reimburseStore.isDetailed(r.id), isTrue);
      expect(r.draft.description, 'Makan siang uji');
      expect(r.draft.receiptPhotos, [
        'https://s3.uji.example/nota-1.jpg',
        'https://s3.uji.example/nota-2.jpg',
      ]);
      expect(r.transfer?.proofMime, 'image/png');
      expect(r.timeline.map((e) => e.actor), [driverActor, 'Approver Uji']);
      expect(rejectionNote(r), 'Nota buram');
      expect(r.transfer?.amount, 54500);
    });

    test(
      'ajukan: multipart (foto + kode kategori), lalu daftar dimuat ulang',
      () async {
        final photo = File('${Directory.systemTemp.path}/nota-uji.jpg')
          ..writeAsBytesSync([1, 2, 3]);
        final photo2 = File('${Directory.systemTemp.path}/nota-uji-2.jpg')
          ..writeAsBytesSync([4, 5]);
        addTearDown(() => photo.existsSync() ? photo.deleteSync() : null);
        addTearDown(() => photo2.existsSync() ? photo2.deleteSync() : null);
        api.overrides['/app/reimbursements'] = (form) => form == null
            ? (
                status: 200,
                body: {
                  'items': [summary()],
                  'page': 1,
                  'total': 1,
                },
              )
            : (status: 201, body: summary());
        final number = await reimburseStore.submit((
          date: DateTime(2030, 1, 2),
          category: 'CAT-UJI',
          categoryLabel: 'Makan Uji',
          amount: 54500,
          description: 'Makan siang uji',
          tripNumber: null,
          receiptPhotos: [photo.path, photo2.path],
        ));
        expect(number, 'RMB-203001-0001');
        final post = api.calls.firstWhere(
          (c) => c.$1 == 'POST' && c.$2 == '/app/reimbursements',
        );
        final f = post.$3! as Multipart;
        expect(f.fields, {
          'expense_date': '2030-01-02',
          'category': 'CAT-UJI',
          'amount': '54500',
          'description': 'Makan siang uji',
        });
        expect(f.files, [
          ('receipt_photo', photo.path),
          ('receipt_photo', photo2.path),
        ]);
        expect(reimburseStore.items, hasLength(1));
        expect(
          [photo, photo2].any((f) => f.existsSync()),
          isFalse,
          reason: 'foto nota dihapus setelah diterima',
        );
      },
    );

    test(
      'ajukan ulang tanpa foto baru: nota lama (URL) tidak dikirim',
      () async {
        api.overrides['/app/reimbursements/RMB-00001/resubmit'] = (_) =>
            (status: 200, body: {...summary(), 'timeline': <Object?>[]});
        await reimburseStore.resubmit('RMB-00001', (
          date: DateTime(2030, 1, 2),
          category: 'CAT-UJI',
          categoryLabel: 'Makan Uji',
          amount: 54500,
          description: 'Diperbaiki',
          tripNumber: 'TRP-UJI-0001',
          receiptPhotos: const ['https://s3.uji.example/nota.jpg'],
        ));
        final f = api.calls.last.$3! as Multipart;
        expect(f.files, isEmpty);
        expect(f.fields['trip_number'], 'TRP-UJI-0001');
      },
    );

    test('kategori form dari /app/reference saat login', () async {
      await appData.load();
      expect(appData.reimburseCategoryList, [('CAT-TOL', 'Tol')]);
    });
  });

  testWidgets('clock-in diterima server → maskot Berhasil (D10); ditolak → '
      'pesan server, tanpa berhasil', (tester) async {
    final photo = File('${Directory.systemTemp.path}/selfie-alur.jpg')
      ..writeAsBytesSync(List.filled(500, 1));
    addTearDown(() => photo.existsSync() ? photo.deleteSync() : null);
    fakeCamera(tester, photo: photo.path);
    api.overrides['/app/attendance/clock-in'] = (_) =>
        err(409, 'ALREADY', 'Anda sudah clock-in hari ini.');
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
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tap(find.byTooltip('Clock-in'));
    await settle();
    await tester.tap(find.byTooltip('Ambil foto'));
    await settle();
    await tester.ensureVisible(find.text('Kirim clock-in'));
    await tester.pump();
    await tester.tap(find.text('Kirim clock-in'));
    await settle();
    expect(find.text('Anda sudah clock-in hari ini.'), findsOneWidget);
    Finder success() => find.byWidgetPredicate(
      (w) => w is MooverMascot && w.mood == MascotMood.success,
    );
    expect(success(), findsNothing, reason: 'tanpa berhasil');

    api.overrides['/app/attendance/clock-in'] = (_) => (
      status: 201,
      body: {
        'date': '2030-01-02',
        'clock_in': punchJson('2030-01-02T07:31:00+07:00'),
        'clock_out': null,
      },
    );
    await tester.tap(find.text('Kirim clock-in'));
    await settle();
    expect(find.text('Clock-in berhasil'), findsOneWidget);
    expect(success(), findsOneWidget);
  });

  testWidgets('jadwal & riwayat kosong (2026-12-26): maskot + teks DESIGN '
      'S03, bukan layar kosong', (tester) async {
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
    await tester.runAsync(loadServerTrips);
    await tester.pump();
    final empty = find.widgetWithText(EmptyView, 'Belum ada jadwal hari ini');
    expect(empty, findsOneWidget);
    expect(
      find.descendant(of: empty, matching: find.byType(MooverMascot)),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(
        EmptyView,
        'Belum ada riwayat trip',
        skipOffstage: false,
      ),
      findsOneWidget,
    );
  });

  testWidgets('Menunggu Feedback: "Tampilkan QR feedback" membuka QR dari '
      'feedback_qr server; Tutup kembali ke ringkasan', (tester) async {
    api.overrides['/app/trips/today'] = (_) => (status: 200, body: []);
    api.overrides['/app/trips'] = (_) => (
      status: 200,
      body: {
        'items': [
          {
            ...tripJson(status: 'waiting_feedback'),
            'feedback_qr': 'https://feedback.uji.example/TRP-UJI-0001',
          },
        ],
        'page': 1,
        'total': 1,
      },
    );
    await loadServerTrips();
    final t = pastTrips().single;
    await tester.pumpWidget(
      MaterialApp(
        theme: mooverTheme(),
        home: TripSummaryScreen(trip: t),
      ),
    );
    await tester.tap(find.text('Tampilkan QR feedback'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      find.byKey(
        const ValueKey('qr:https://feedback.uji.example/TRP-UJI-0001'),
      ),
      findsOneWidget,
      reason: 'isi QR = feedback_qr server, bukan nomor trip',
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is MooverMascot && w.mood == MascotMood.success,
      ),
      findsNothing,
      reason: 'dibuka ulang: bukan momen berhasil',
    );
    await tester.tap(find.text('Tutup'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(TripSummaryScreen), findsOneWidget);
    expect(feedbackQrOf(t), 'https://feedback.uji.example/TRP-UJI-0001');
  });

  testWidgets('sudah ada feedback / Selesai: tanpa tombol QR', (tester) async {
    api.overrides['/app/trips/today'] = (_) => (status: 200, body: []);
    api.overrides['/app/trips'] = (_) => (
      status: 200,
      body: {
        'items': [
          {
            ...tripJson(status: 'completed'),
            'feedback': {
              'rating': 5,
              'comment': null,
              'submitted_at': '2030-01-02T14:00:00+07:00',
            },
          },
        ],
        'page': 1,
        'total': 1,
      },
    );
    await loadServerTrips();
    await tester.pumpWidget(
      MaterialApp(
        theme: mooverTheme(),
        home: TripSummaryScreen(trip: pastTrips().single),
      ),
    );
    expect(find.text('Tampilkan QR feedback'), findsNothing);
  });

  test('jadwal hari ini tampil sebelum riwayat selesai dimuat', () async {
    final gate = Completer<void>();
    api.overrides['/app/trips/today'] = (_) =>
        (status: 200, body: [tripJson()]);
    final real = session;
    session = Session(
      http: (m, u, {json, token, form}) async {
        if (u.path.endsWith('/app/trips')) await gate.future;
        return api.call(m, u, json: json, token: token, form: form);
      },
      store: MemoryStore().store,
    );
    await session.login(fakePn, fakePassword);
    addTearDown(() => session = real);
    final done = loadServerTrips();
    await pumpEventQueue();
    expect(todayTrips().single.number, 'TRP-UJI-0001', reason: 'tanpa tunggu');
    expect(pastTrips().where((t) => t.number == 'TRP-UJI-0001'), isEmpty);
    gate.complete();
    await done;
  });

  testWidgets('tarik layar = muat ulang; kembali ke app (>1 mnt) = muat '
      'ulang (2026-12-27)', (tester) async {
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
    int todayCalls() =>
        api.calls.where((c) => c.$2 == '/app/trips/today').length;
    final before = todayCalls();
    await tester.fling(find.byType(ListView).first, const Offset(0, 400), 1000);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    expect(todayCalls(), greaterThan(before), reason: 'tarik layar');

    // Kembali ke app segera: tidak memanggil server lagi (hemat).
    final afterPull = todayCalls();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(todayCalls(), afterPull, reason: '<1 menit');
  });

  group('perbaikan bug (2026-12-31)', () {
    Widget menu() => MaterialApp(
      theme: mooverTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: const MainMenuScreen(),
    );

    testWidgets('sesi berakhir: ke Login + pesan, data contoh tidak pernah '
        'terlihat', (tester) async {
      await tester.pumpWidget(menu());
      await tester.runAsync(loadServerTrips);
      await tester.pump();
      ApiResponse denied(Object? _) => err(401, 'UNAUTHENTICATED', 'x');
      api.overrides['/app/me'] = denied;
      api.overrides['/app/auth/refresh'] = denied;
      await tester.runAsync(
        () => session.authed('GET', '/app/me').catchError((_) => null),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.textContaining('(contoh)'), findsNothing);
      }
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(MainMenuScreen), findsNothing);
      expect(find.text(Session.endedError.message), findsOneWidget);
    });

    testWidgets('rating Akun hanya dari trip server, bukan contoh', (
      tester,
    ) async {
      await tester.pumpWidget(menu());
      await tester.runAsync(loadServerTrips);
      await tester.tap(find.byTooltip('Akun'));
      await tester.pump();
      expect(find.text('Belum ada feedback'), findsOneWidget);

      api.overrides['/app/trips'] = (_) => (
        status: 200,
        body: {
          'items': [
            {
              ...tripJson(status: 'completed'),
              'feedback': {'rating': 5, 'comment': null},
            },
          ],
          'page': 1,
          'total': 1,
        },
      );
      await tester.runAsync(loadServerTrips);
      await tester.pump();
      expect(find.text('5,0'), findsOneWidget);
      expect(find.text('dari 1 feedback penumpang'), findsOneWidget);
    });

    test('filter tanggal memakai jadwal, bukan nomor trip', () {
      for (final number in ['TRP-20260928-0019', 'TRP-202612-0001']) {
        final t = applyTrip({
          ...tripJson(number: number),
          'scheduled_at': '2026-10-01T15:03:00+07:00',
        });
        expect(tripDay(t), DateTime(2026, 10));
        DateTimeRange on(int m, int d) => DateTimeRange(
          start: DateTime(2026, m, d),
          end: DateTime(2026, m, d),
        );
        expect(filterTrips([t], range: on(10, 1)), [t]);
        expect(filterTrips([t], range: on(9, 28)), isEmpty);
      }
    });

    testWidgets('riwayat kosong: filter tanggal nonaktif', (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: mooverTheme(), home: const TripHistoryScreen()),
      );
      await tester.tap(find.text('Semua tanggal'), warnIfMissed: false);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(DateRangePickerDialog), findsNothing);
    });

    testWidgets('selfie yang diulang dan yang batal dikirim dihapus', (
      tester,
    ) async {
      final photo = File('${Directory.systemTemp.path}/selfie-ulang.jpg');
      addTearDown(() => photo.existsSync() ? photo.deleteSync() : null);
      fakeCamera(tester, photo: photo.path);
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(
        MaterialApp(theme: mooverTheme(), home: const AttendanceScreen()),
      );
      await settle();
      for (final leave in [false, true]) {
        photo.writeAsBytesSync([1, 2, 3]);
        await tester.ensureVisible(find.byTooltip('Ambil foto'));
        await tester.tap(find.byTooltip('Ambil foto'));
        await settle();
        expect(photo.existsSync(), isTrue);
        if (leave) {
          await tester.pumpWidget(const SizedBox());
        } else {
          await tester.ensureVisible(find.text('Ulangi'));
          await tester.tap(find.text('Ulangi'));
        }
        await settle();
        expect(photo.existsSync(), isFalse, reason: 'keluar=$leave');
      }
    });

    testWidgets('nota: file asli kamera, yang dihapus, dan form yang batal '
        'tidak tertinggal', (tester) async {
      tester.view
        ..physicalSize = const Size(1200, 4000)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final cam = Directory.systemTemp.createTempSync('cam_uji');
      final kept = Directory.systemTemp.createTempSync('nota_uji');
      receiptDir = kept.path;
      var n = 0;
      final original = takeReceiptPhoto;
      takeReceiptPhoto = () async =>
          (File('${cam.path}/${n++}.jpg')..writeAsBytesSync([1])).path;
      addTearDown(() {
        takeReceiptPhoto = original;
        receiptDir = null;
        cam.deleteSync(recursive: true);
        kept.deleteSync(recursive: true);
      });
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
      }

      await tester.pumpWidget(
        MaterialApp(theme: mooverTheme(), home: const ReimburseFormScreen()),
      );
      await tester.tap(find.text('Ambil foto nota'));
      await settle();
      await tester.tap(find.text('Tambah foto (1/5)'));
      await settle();
      expect(kept.listSync(), hasLength(2));
      expect(cam.listSync(), isEmpty, reason: 'file asli kamera');
      await tester.tap(find.byTooltip('Hapus foto nota 1'));
      await settle();
      expect(kept.listSync(), hasLength(1));
      await tester.pumpWidget(const SizedBox());
      await settle();
      expect(kept.listSync(), isEmpty, reason: 'form ditutup');
    });
  });

  group('gagal dimuat (2026-12-31)', () {
    Widget screen(Widget home) => MaterialApp(
      theme: mooverTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: home,
    );
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('offline: jadwal, riwayat, kendaraan, kontak, FAQ bukan '
        'contoh; Coba lagi memuat data server', (tester) async {
      tester.view
        ..physicalSize = const Size(1200, 4000)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      api.offline = true;
      await tester.pumpWidget(screen(const MainMenuScreen()));
      await settle(tester);
      expect(find.text('Jadwal hari ini belum bisa dimuat.'), findsOneWidget);
      expect(find.text('Belum ada jadwal hari ini'), findsNothing);
      expect(
        find.text('Riwayat trip belum bisa dimuat.', skipOffstage: false),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Akun'));
      await settle(tester);
      expect(find.text('Kendaraan belum dimuat'), findsOneWidget);
      expect(find.text(vehicle.plate), findsNothing);

      for (final (menu, ok) in [
        ('Kendaraan', 'Mobil Uji Zenix'),
        ('Bantuan & FAQ', 'Pertanyaan uji?'),
        (
          'Hubungi support',
          'Kontak support belum tersedia. Hubungi admin kantor.',
        ),
      ]) {
        appData.clear();
        api.offline = true;
        await settle(tester);
        await tester.tap(find.text(menu));
        await settle(tester);
        expect(find.text('$menu belum bisa dimuat.'), findsOneWidget);
        expect(find.text(ok), findsNothing);
        api.offline = false;
        await tester.tap(find.text('Coba lagi'));
        await settle(tester);
        expect(find.text(ok), findsOneWidget, reason: menu);
        await tester.pageBack();
        await settle(tester);
      }

      await tester.tap(find.byTooltip('Beranda'));
      await settle(tester);
      await tester.tap(find.text('Coba lagi'));
      await settle(tester);
      expect(find.text('Belum ada jadwal hari ini'), findsOneWidget);
    });

    testWidgets('internet kembali: data dimuat ulang sendiri', (tester) async {
      final net = StreamController<List<ConnectivityResult>>.broadcast();
      addTearDown(net.close);
      connection = Connection(
        changes: () => net.stream,
        check: () async => const [ConnectivityResult.none],
      )..start();
      api.offline = true;
      await tester.pumpWidget(screen(const MainMenuScreen()));
      await settle(tester);
      expect(connection.online, isFalse);
      api.offline = false;
      api.overrides['/app/trips/today'] = (_) =>
          (status: 200, body: [tripJson()]);
      net.add(const [ConnectivityResult.mobile]);
      await settle(tester);
      expect(find.text('Kantor Tujuan Uji'), findsWidgets);
      expect(find.text('Jadwal hari ini belum bisa dimuat.'), findsNothing);

      api.overrides['/app/trips/today'] = (_) => (status: 200, body: []);
      await tester.runAsync(loadServerTrips);
      await tester.pump();
      expect(
        find.text('Belum ada jadwal hari ini'),
        findsOneWidget,
        reason: 'trip dihapus admin ikut hilang',
      );
      expect(find.text('dari 0 trip hari ini'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      connection.dispose();
    });

    testWidgets('kategori reimburse gagal: coba lagi, form tidak terkirim', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(1200, 4000)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(screen(const ReimburseFormScreen()));
      final retry = find.text('Kategori belum bisa dimuat. Coba lagi');
      expect(retry, findsOneWidget);
      final dir = Directory.systemTemp.createTempSync('kat_uji');
      final original = takeReceiptPhoto;
      receiptDir = dir.path;
      takeReceiptPhoto = () async =>
          (File('${dir.path}/a.jpg')..writeAsBytesSync([1])).path;
      addTearDown(() {
        takeReceiptPhoto = original;
        receiptDir = null;
        dir.deleteSync(recursive: true);
      });
      await tester.tap(find.text('Ambil foto nota'));
      await settle(tester);
      Finder field(String label) => find.descendant(
        of: find.widgetWithText(MooverField, label),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(field('Nominal'), '1000');
      await tester.enterText(field('Keterangan'), 'Uji');
      await tester.tap(find.text('Kirim pengajuan'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(api.calls.where((c) => c.$2 == '/app/reimbursements'), isEmpty);
      await tester.tap(retry);
      await settle(tester);
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      expect(find.text('Pilih kategori'), findsOneWidget);
    });
  });

  test(
    'Time Log: status Lengkap mengikuti server, bukan hitungan HP',
    () async {
      Map<String, Object?> day(String date, String status) => {
        'date': date,
        'clock_in': punchJson('${date}T07:00:00+07:00'),
        'clock_out': punchJson('${date}T16:45:00+07:00'),
        'status': status,
      };
      api.overrides['/app/attendance'] = (_) => (
        status: 200,
        body: {
          'items': [
            day('2030-01-03', 'completed'),
            day('2030-01-02', 'incomplete'),
          ],
          'page': 1,
          'total': 2,
        },
      );
      await loadAttendance();
      expect(timeLogs().map(isComplete), [
        true,
        false,
      ], reason: 'jam tak dikenal');
      await appData.load();
      expect(timeLogs().map(isComplete), [true, false], reason: 'tutup 17.00');
    },
  );

  testWidgets('Beranda tanpa referensi: "–" dan tanpa target karangan', (
    tester,
  ) async {
    api.offline = true;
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
    await tester.pump();
    expect(find.text('Jam operasional –'), findsOneWidget);
    expect(find.text('0 trip'), findsWidgets);
    expect(find.textContaining('/30 trip'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
