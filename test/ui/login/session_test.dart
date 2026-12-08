import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/login/session.dart';

import '../../fake_api.dart';

// Sesi login API (pemilik project 2026-12-08): simpan, pulihkan, refresh,
// logout. Server palsu = bentuk respons server asli.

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
}
