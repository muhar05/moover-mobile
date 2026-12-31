import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/login/session.dart';

import '../../fake_api.dart';

void main() {
  late FakeApi api;
  late MemoryStore store;
  Session make() => Session(http: api.call, store: store.store);

  setUp(() {
    api = FakeApi();
    store = MemoryStore();
  });

  test(
    'login menyimpan sesi; dibuka ulang = tetap login tanpa server',
    () async {
      await make().login(fakePn, fakePassword);
      final reopened = make();
      api.calls.clear();
      await reopened.restore();
      expect(reopened.driver?.employeeId, fakePn);
      expect(api.calls, isEmpty, reason: 'token masih berlaku');
    },
  );

  test('tanpa sesi tersimpan: tetap logout', () async {
    final s = make();
    await s.restore();
    expect(s.driver, isNull);
  });

  test(
    'token kedaluwarsa saat dibuka: refresh lalu simpan pasangan baru',
    () async {
      store.value = jsonEncode(
        fakeSessionJson(valid: const Duration(hours: -1)),
      );
      final s = make();
      await s.restore();
      expect(api.calls.single.$2, '/app/auth/refresh');
      expect(api.calls.single.$3, {'refresh_token': 'segar-1'});
      expect(s.driver, isNotNull);
      expect(store.value, contains('segar-2'), reason: 'refresh lama hangus');
    },
  );

  test('refresh ditolak (401): sesi dihapus, harus login ulang', () async {
    store.value = jsonEncode(fakeSessionJson(valid: const Duration(hours: -1)));
    api.overrides['/app/auth/refresh'] = (_) =>
        err(401, 'UNAUTHENTICATED', 'Sesi berakhir, silakan login kembali.');
    final s = make();
    await s.restore();
    expect(s.driver, isNull);
    expect(store.value, isNull);
  });

  test('offline saat refresh: sesi tetap (coba lagi nanti)', () async {
    store.value = jsonEncode(fakeSessionJson(valid: const Duration(hours: -1)));
    api.offline = true;
    final s = make();
    await s.restore();
    expect(s.driver?.employeeId, fakePn);
    expect(store.value, isNotNull);
  });

  test('sesi tersimpan rusak: dihapus, tanpa crash', () async {
    store.value = '{bukan json';
    final s = make();
    await s.restore();
    expect(s.driver, isNull);
    expect(store.value, isNull);
  });

  test('request 401: refresh sekali lalu diulang dengan token baru', () async {
    final s = make();
    await s.login(fakePn, fakePassword);
    var first = true;
    api.overrides['/app/me'] = (_) {
      if (first) {
        first = false;
        return err(401, 'UNAUTHENTICATED', 'Sesi berakhir.');
      }
      return (status: 200, body: fakeDriverJson());
    };
    api.calls.clear();
    final me = await s.authed('GET', '/app/me');
    expect((me! as Map)['employee_id'], fakePn);
    expect(
      [for (final c in api.calls) (c.$2, c.$4)],
      [
        ('/app/me', 'akses-1'),
        ('/app/auth/refresh', null),
        ('/app/me', 'akses-2'),
      ],
    );
  });

  test('logout: hapus sesi + POST /app/auth/logout dengan token', () async {
    final s = make();
    await s.login(fakePn, fakePassword);
    await s.logout();
    expect(s.driver, isNull);
    expect(store.value, isNull);
    expect(api.calls.last, ('POST', '/app/auth/logout', null, 'akses-1'));
  });

  test('logout offline: tetap keluar di HP', () async {
    final s = make();
    await s.login(fakePn, fakePassword);
    api.offline = true;
    await s.logout();
    expect(s.driver, isNull);
    expect(store.value, isNull);
  });

  test('pesan error aman ditampilkan: toString tanpa data pengguna', () {
    final e = ApiException.fromBody(401, {
      'status': 401,
      'code': 'INVALID_CREDENTIALS',
      'message': 'Personal Number (PN) atau password salah.',
    });
    expect(e.message, 'Personal Number (PN) atau password salah.');
    expect(e.toString(), 'ApiException(401 INVALID_CREDENTIALS)');
    expect(
      ApiException.fromBody(502, '<html>').message,
      'Terjadi kesalahan. Coba lagi.',
    );
  });

  test('base URL bawaan = server backend (dapat diganti --dart-define)', () {
    expect(apiBase, 'https://moover-api.dinulfatahryan.my.id/api/v1');
  });

  test(
    'multipart (foto absensi, 2026-12-24): format terbaca server HTTP',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      String? type, body, auth;
      server.listen((r) async {
        type = r.headers.contentType?.mimeType;
        auth = r.headers.value(HttpHeaders.authorizationHeader);
        body = latin1.decode(await r.expand((b) => b).toList());
        r.response
          ..statusCode = 201
          ..write('{"ok":true}');
        await r.response.close();
      });
      final photo = File('${Directory.systemTemp.path}/mp-uji.jpg')
        ..writeAsBytesSync([0xFF, 0xD8, 0xFF]);
      addTearDown(photo.deleteSync);
      final res = await ioCall(
        'POST',
        Uri.parse('http://127.0.0.1:${server.port}/x'),
        token: 'tkn',
        form: (fields: {'lat': '-6.2'}, files: [('photo', photo.path)]),
      );
      expect(res.status, 201);
      expect(type, 'multipart/form-data');
      expect(auth, 'Bearer tkn');
      expect(body, contains('name="lat"\r\n\r\n-6.2\r\n'));
      expect(
        body,
        contains(
          'name="photo"; filename="mp-uji.jpg"\r\n'
          'Content-Type: image/jpeg\r\n\r\n\u00ff\u00d8\u00ff\r\n',
        ),
      );
      expect(body, endsWith('--\r\n'));
      expect(body, isNot(contains(Directory.systemTemp.path)));
    },
  );

  group('token habis (2026-12-31)', () {
    late int refreshes;

    /// Refresh token sekali pakai, seperti server asli.
    Future<Session> expired() async {
      final used = <Object?>{};
      refreshes = 0;
      api.overrides['/app/auth/refresh'] = (json) {
        refreshes++;
        if (!used.add((json! as Map)['refresh_token'])) {
          return err(401, 'UNAUTHENTICATED', 'Sesi berakhir.');
        }
        return (
          status: 200,
          body: fakeSessionJson(access: 'akses-2', refresh: 'segar-2'),
        );
      };
      store.value = jsonEncode(
        fakeSessionJson(valid: const Duration(seconds: 61)),
      );
      final s = make();
      await s.restore();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      api.calls.clear();
      return s;
    }

    test(
      'request bersamaan: satu refresh, semua berhasil, tetap login',
      () async {
        final s = await expired();
        await Future.wait([
          for (final p in ['/app/me', '/app/trips/today', '/app/reference'])
            s.authed('GET', p),
        ]);
        expect(refreshes, 1);
        expect(s.driver, isNotNull);
        expect(store.value, contains('segar-2'));
        expect(s.ended, isFalse);
      },
    );

    test('server error 5xx saat refresh: sesi tetap', () async {
      final s = await expired();
      api.overrides['/app/auth/refresh'] = (_) => err(500, 'INTERNAL', 'x');
      await expectLater(s.authed('GET', '/app/me'), throwsA(anything));
      expect(s.driver, isNotNull);
      expect(store.value, isNotNull);
    });

    test('refresh ditolak: sesi ditandai berakhir; logout tidak', () async {
      final s = await expired();
      api.overrides['/app/auth/refresh'] = (_) =>
          err(401, 'UNAUTHENTICATED', 'x');
      await expectLater(s.authed('GET', '/app/me'), throwsA(anything));
      expect((s.driver, s.ended), (null, true));
      await s.login(fakePn, fakePassword);
      expect(s.ended, isFalse);
      await s.logout();
      expect((s.driver, s.ended), (null, false));
    });
  });
}
