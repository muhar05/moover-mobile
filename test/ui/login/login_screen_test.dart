import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:moover/ui/core/widgets/widgets.dart';
import 'package:moover/ui/login/login_screen.dart';
import 'package:moover/ui/login/session.dart';
import 'package:moover/ui/main_menu/main_menu_screen.dart';

import '../../fake_api.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

/// Seperti pumpAndSettle, tetapi selesai walau maskot Main Menu (jadwal
/// kosong) beranimasi terus.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const wrongCredentials = 'Personal Number (PN) atau password salah.';

Widget app({double textScale = 1}) => MaterialApp(
  theme: mooverTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: const LoginScreen(),
);

void main() {
  testWidgets('Login dengan field kosong menampilkan validasi per field', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Login'));
    await tester.pump();
    expect(find.text('Personal Number (PN) wajib diisi.'), findsOneWidget);
    expect(find.text('Kata sandi wajib diisi.'), findsOneWidget);
    expect(find.text(wrongCredentials), findsNothing);

    await tester.enterText(find.byType(TextFormField).first, 'DRV001');
    await tester.pump();
    expect(find.text('Personal Number (PN) wajib diisi.'), findsNothing);
    expect(find.text('Kata sandi wajib diisi.'), findsOneWidget);
  });

  late FakeApi api;
  late MemoryStore store;
  setUp(() {
    api = FakeApi();
    store = MemoryStore();
    session = Session(http: api.call, store: store.store);
  });

  Future<void> login(WidgetTester tester, String pn, String pw) async {
    await tester.enterText(find.byType(TextFormField).first, pn);
    await tester.enterText(find.byType(TextFormField).last, pw);
    await tester.tap(find.text('Login'));
    await settle(tester);
  }

  testWidgets('kredensial salah: pesan server (401), tetap di Login', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    for (final (pn, pw) in [(fakePn, 'salah'), ('DRV999', fakePassword)]) {
      await login(tester, pn, pw);
      expect(find.text(wrongCredentials), findsOneWidget, reason: '$pn/$pw');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(MainMenuScreen), findsNothing);
    }
    expect(store.value, isNull, reason: 'tidak ada sesi tersimpan');
  });

  testWidgets('PN + sandi benar: POST /app/auth/login, sesi tersimpan, ke '
      'Main Menu', (tester) async {
    await tester.pumpWidget(app());
    // Spasi di PN diabaikan (trim), sama dengan validator.
    await login(tester, ' $fakePn ', fakePassword);
    expect(find.byType(MainMenuScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    final (method, path, json, token) = api.calls.first;
    expect((method, path, token), ('POST', '/app/auth/login', null));
    expect(json, {'employee_id': fakePn, 'password': fakePassword});
    expect(session.driver?.employeeId, fakePn);
    expect(store.value, contains('"refresh_token":"segar-1"'));
    // Kata sandi tidak ikut disimpan.
    expect(store.value, isNot(contains(fakePassword)));
  });

  testWidgets('akun bukan driver ditolak (pemilik project 2026-12-08)', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await login(tester, fakeEmployeePn, fakePassword);
    expect(
      find.text('Akun ini bukan akun driver. Masuk dengan akun driver.'),
      findsOneWidget,
    );
    expect(find.byType(MainMenuScreen), findsNothing);
    expect(session.driver, isNull);
    expect(store.value, isNull);
    // Token pegawai langsung diakhiri di server.
    expect(api.calls.map((c) => c.$2), contains('/app/auth/logout'));
  });

  testWidgets('validasi server (422): pesan di bawah isian', (tester) async {
    api.overrides['/app/auth/login'] = (_) =>
        err(422, 'VALIDATION', 'Data tidak valid.', [
          {'field': 'employee_id', 'message': 'Format PN tidak valid'},
        ]);
    await tester.pumpWidget(app());
    await login(tester, 'x', fakePassword);
    expect(find.text('Format PN tidak valid'), findsOneWidget);
    expect(find.text('Data tidak valid.'), findsNothing);
  });

  testWidgets('offline: pesan koneksi, tetap di Login', (tester) async {
    api.offline = true;
    await tester.pumpWidget(app());
    await login(tester, fakePn, fakePassword);
    expect(
      find.text('Tidak dapat terhubung. Periksa koneksi internet.'),
      findsOneWidget,
    );
    expect(find.byType(MainMenuScreen), findsNothing);
  });

  testWidgets('saat memproses: tombol busy, isian terkunci, sekali kirim', (
    tester,
  ) async {
    final gate = Completer<void>();
    api.overrides['/app/auth/login'] = (_) => (status: 200, body: null);
    session = Session(
      http: (m, u, {json, token, form}) async {
        await gate.future;
        return api.call(m, u, json: json, token: token);
      },
      store: store.store,
    );
    api.overrides.clear();
    await tester.pumpWidget(app());
    await tester.enterText(find.byType(TextFormField).first, fakePn);
    await tester.enterText(find.byType(TextFormField).last, fakePassword);
    await tester.tap(find.text('Login'));
    await tester.pump();
    expect(
      tester.widget<PrimaryButton>(find.byType(PrimaryButton)).busy,
      isTrue,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).first).enabled,
      isFalse,
    );
    await tester.tap(find.byType(PrimaryButton), warnIfMissed: false);
    gate.complete();
    await settle(tester);
    expect(api.calls.where((c) => c.$2 == '/app/auth/login'), hasLength(1));
    expect(find.byType(MainMenuScreen), findsOneWidget);
  });

  testWidgets('kata sandi bisa ditampilkan dan disembunyikan', (tester) async {
    await tester.pumpWidget(app());
    bool obscured() =>
        tester.widget<TextField>(find.byType(TextField).last).obscureText;
    expect(obscured(), isTrue);
    await tester.tap(find.byTooltip('Tampilkan kata sandi'));
    await tester.pump();
    expect(obscured(), isFalse);
    await tester.tap(find.byTooltip('Sembunyikan kata sandi'));
    await tester.pump();
    expect(obscured(), isTrue);
  });

  testWidgets('tidak overflow di layar 320x568dp, teks 200%, dengan error', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(textScale: 2));
    await tester.tap(find.text('Login'), warnIfMissed: false);
    await tester.pump();
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -2000),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('label field ≥4,5:1 terhadap kartu putih (hitungan WCAG)', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    const bg = MooverColors.surface;
    Future<void> check(String state) async {
      await tester.pumpAndSettle();
      for (final label in ['Personal Number (PN)', 'Kata sandi']) {
        final fg = tester
            .widget<RichText>(
              find.descendant(
                of: find.text(label),
                matching: find.byType(RichText),
              ),
            )
            .text
            .style!
            .color!;
        expect(
          contrast(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$label $state $fg',
        );
      }
    }

    await check('normal');
    await tester.tap(find.byType(TextFormField).first);
    await check('fokus (PN), normal (Kata sandi)');
    await tester.enterText(find.byType(TextFormField).first, 'DRV001');
    await tester.tap(find.byType(TextFormField).last);
    await check('mengambang tanpa fokus (PN), fokus (Kata sandi)');
    await tester.enterText(find.byType(TextFormField).first, '');
    await tester.tap(find.text('Login'));
    await check('error');
  });

  testWidgets('"Isi akun demo" dihapus: kredensial asli tidak di kode '
      '(2026-12-08)', (tester) async {
    await tester.pumpWidget(app());
    expect(find.text('Isi akun demo'), findsNothing);
  });

  testWidgets('V2.1: header navy, watermark, judul, Login di footer', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    final header = find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == MooverColors.navy,
    );
    expect(header, findsOneWidget);
    final mark = tester.widget<MooverMark>(find.byType(MooverMark));
    expect(mark.opacity, 0.14);
    expect(
      find.descendant(of: header, matching: find.byType(MooverMark)),
      findsOneWidget,
    );
    expect(
      tester.getRect(find.byType(MooverMark)).bottom,
      greaterThan(tester.getRect(header).bottom),
    );
    expect(
      tester.getSemantics(find.text('Selamat datang kembali')),
      isSemantics(label: 'Selamat datang kembali', isHeader: true),
    );
    final card = find
        .ancestor(of: find.byType(Form), matching: find.byType(Container))
        .first;
    expect(
      tester.getRect(card).top,
      moreOrLessEquals(tester.getRect(header).bottom - 36),
    );
    // Login di footer tetap (tidak digulir), di tepi bawah.
    expect(
      find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.text('Login'),
      ),
      findsNothing,
    );
    expect(tester.getRect(find.byType(PrimaryButton)).bottom, 600 - 20);
    expect(find.byTooltip('Kembali'), findsNothing);
    handle.dispose();
  });

  testWidgets('tombol Kembali tampil bila bisa kembali', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: mooverTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
            ),
            child: const Text('buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('target sentuh ≥48dp dan kontrol berlabel', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
