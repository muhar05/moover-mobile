import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:moover/ui/login/app_data.dart';
import 'package:moover/ui/login/session.dart';
import 'package:moover/ui/main_menu/mock_data.dart';

import '../../fake_api.dart';

void main() {
  late FakeApi api;
  late AppData data;
  late MemoryStore reference;

  setUp(() async {
    api = FakeApi();
    session = Session(http: api.call, store: MemoryStore().store);
    await session.login(fakePn, fakePassword);
    api.calls.clear();
    reference = MemoryStore();
    data = AppData(referenceStore: reference.store);
  });

  test('login, belum dimuat: tanpa kendaraan/kontak/FAQ/kategori contoh '
      '(2026-12-31)', () {
    expect((data.vehicleReady, data.supportReady), (false, false));
    expect(data.myVehicle, isNull);
    expect(data.contactList, isEmpty);
    expect(data.faqList, isEmpty);
    expect(data.reimburseCategoryList, isEmpty);
    expect((data.operatingHours, data.closingTime), ('–', null));
    expect((data.shiftEndMinutes, data.tripTarget), (null, null));
  });

  test(
    'jam operasional & target terakhir dipakai saat dibuka offline',
    () async {
      await data.load();
      final reopened = AppData(referenceStore: reference.store);
      api.offline = true;
      await reopened.load();
      expect(reopened.operatingHours, '08.00–17.00');
      expect(reopened.closingTime, '17.00');
      expect((reopened.shiftEndMinutes, reopened.tripTarget), (17 * 60, 2));
      expect(reopened.reimburseCategoryList, [('CAT-TOL', 'Tol')]);
      expect(reopened.vehicleReady, isFalse, reason: 'hanya referensi');

      api.offline = false;
      api.overrides['/app/reference'] = (_) =>
          (status: 200, body: {...fakeReferenceJson, 'daily_trip_target': 7});
      final again = AppData(referenceStore: reference.store);
      await again.load();
      expect(again.tripTarget, 7, reason: 'server menang atas simpanan');

      reference.value = '{rusak';
      api.offline = true;
      final broken = AppData(referenceStore: reference.store);
      await broken.load();
      expect(broken.operatingHours, '–');
    },
  );

  test('tanpa sesi (tes): nilai demo', () async {
    await session.logout();
    expect((data.vehicleReady, data.supportReady), (true, true));
    expect(data.myVehicle, vehicle);
    expect(data.operatingHours, '07.30–16.30');
    expect(data.tripTarget, dailyTripTarget);
    expect(data.faqList, faqs);
    expect(data.contactList, supportContacts);
  });

  test('load: 4 endpoint dengan token, nilai server dipakai', () async {
    await data.load();
    expect(
      {for (final c in api.calls) (c.$1, c.$2, c.$4)},
      {
        ('GET', '/app/me', 'akses-1'),
        ('GET', '/app/me/vehicle', 'akses-1'),
        ('GET', '/app/reference', 'akses-1'),
        ('GET', '/app/support', 'akses-1'),
      },
    );
    expect(
      (data.myVehicle!.model, data.myVehicle!.plate, data.myVehicle!.capacity),
      ('Mobil Uji Zenix', 'B 1111 UJI', '7 kursi'),
    );
    expect(data.operatingHours, '08.00–17.00');
    expect(data.shiftEndMinutes, 17 * 60);
    expect(data.tripTarget, 2);
    expect(data.cancelReasonList, ['Alasan uji A', 'Alasan uji B']);
    expect(data.reportCategoryList, ['Kategori uji 1', 'Kategori uji 2']);
    expect(data.faqList, [
      (question: 'Pertanyaan uji?', answer: 'Jawaban uji.'),
    ]);
    expect(data.contactList, isEmpty, reason: 'server: belum ada kontak');
    expect(data.phone, '081200000000');
  });

  test('kendaraan 404: tidak ada kendaraan (bukan demo)', () async {
    api.overrides['/app/me/vehicle'] = (_) =>
        err(404, 'NOT_FOUND', 'Data tidak ditemukan.');
    await data.load();
    expect(data.myVehicle, isNull);
    expect(data.tripTarget, 2, reason: 'endpoint lain tetap dimuat');
    expect(data.vehicleReady, isTrue);
    api.overrides.remove('/app/me/vehicle');
    await data.load();
    expect(data.myVehicle?.plate, 'B 1111 UJI', reason: 'baru ditugaskan');
  });

  test('offline: belum siap, bukan contoh; data lama bertahan', () async {
    api.offline = true;
    await data.load();
    expect(
      (data.vehicleReady, data.supportReady, data.loading),
      (false, false, false),
    );
    expect(data.myVehicle, isNull);
    api.offline = false;
    await data.load();
    api.offline = true;
    await data.load();
    expect(data.myVehicle?.plate, 'B 1111 UJI');
    data.clear();
    expect(data.operatingHours, '–');
  });

  test('kontak server → ikon + cara buka (wa.me / mailto / tel)', () async {
    api.overrides['/app/support'] = (_) => (
      status: 200,
      body: {
        'faqs': <Object?>[],
        'contacts': [
          {
            'type': 'whatsapp',
            'label': 'WhatsApp',
            'value': '+62 812-1111-2222',
          },
          {'type': 'email', 'label': 'Email', 'value': 'bantuan@uji.example'},
          {'type': 'phone', 'label': 'Telepon', 'value': '(021) 111-2222'},
          {'type': 'fax', 'label': 'Fax', 'value': '1'},
        ],
      },
    );
    await data.load();
    final c = data.contactList;
    expect([for (final x in c) x.label], ['WhatsApp', 'Email', 'Telepon']);
    expect(c[0].uri.toString(), 'https://wa.me/6281211112222');
    expect(c[0].icon, LucideIcons.messageCircle);
    expect(c[1].uri.toString(), 'mailto:bantuan@uji.example');
    expect(c[2].uri.toString(), 'tel:0211112222');
  });

  test('clear (logout): data akun lama hilang', () async {
    await data.load();
    data.clear();
    expect(data.myVehicle, isNull);
    expect(data.tripTarget, isNull);
  });
}
