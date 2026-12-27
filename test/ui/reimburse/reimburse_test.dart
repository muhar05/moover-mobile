import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:moover/ui/core/widgets/widgets.dart';
import 'package:moover/ui/reimburse/reimburse_detail_screen.dart';
import 'package:moover/ui/reimburse/reimburse_form_screen.dart';
import 'package:moover/ui/reimburse/reimburse_store.dart';

import 'package:moover/ui/support/support_screen.dart' show openExternal;

import '../core/design_system_test.dart' show contrast;
import '../trip/trip_flow_test.dart' show app, tap;

Future<void> openTab(WidgetTester tester, {double textScale = 1}) async {
  await tester.pumpWidget(app(textScale: textScale));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Reimburse'));
  await tester.pumpAndSettle();
}

Finder item(String number) =>
    find.widgetWithText(MooverReimburseItem, number, skipOffstage: false);

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.single;
    view
      ..physicalSize = const Size(1200, 4000)
      ..devicePixelRatio = 2;
  });
  tearDown(
    () => TestWidgetsFlutterBinding.instance.platformDispatcher.views.single
        .reset(),
  );

  test('format Rupiah D4', () {
    expect(formatRupiah(5), 'Rp 5');
    expect(formatRupiah(45000), 'Rp 45.000');
    expect(formatRupiah(1234567), 'Rp 1.234.567');
  });

  testWidgets('S15 gaya isian = Login: label di atas, ikon kiri, tanpa '
      'label mengambang (2026-11-24)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: mooverTheme(), home: const ReimburseFormScreen()),
    );
    await tester.pumpAndSettle();
    final decorations = [
      for (final f in tester.widgetList<TextField>(
        find.byType(TextField, skipOffstage: false),
      ))
        f.decoration!,
      for (final d in tester.widgetList<InputDecorator>(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is DropdownButtonFormField),
          matching: find.byType(InputDecorator),
          skipOffstage: false,
        ),
      ))
        d.decoration,
    ];
    expect(decorations, hasLength(5));
    for (final d in decorations) {
      expect(d.labelText, isNull);
      expect(d.prefixIcon, isNotNull);
    }
    expect(find.byType(MooverField, skipOffstage: false), findsNWidgets(5));
  });

  testWidgets('S14: seed SQLite, nomor, urutan terbaru, filter', (
    tester,
  ) async {
    await openTab(tester);
    final numbers = [
      for (final w in tester.widgetList<MooverReimburseItem>(
        find.byType(MooverReimburseItem, skipOffstage: false),
      ))
        w.number,
    ];
    expect(numbers, [
      'RMB-202610-0004',
      'RMB-202610-0003',
      'RMB-202610-0002',
      'RMB-202610-0001',
    ]);
    await tap(tester, find.widgetWithText(ChoiceChip, 'Diproses 2'));
    expect(find.text('2 item'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MooverReimburseItem),
        matching: find.text('Rp 300.000'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('S15: validasi per field, simpan → nomor baru di S14', (
    tester,
  ) async {
    await openTab(tester);
    await tap(tester, find.text('Ajukan reimburse'));
    expect(find.byType(ReimburseFormScreen), findsOneWidget);

    await tap(tester, find.text('Kirim pengajuan'));
    for (final e in [
      'Pilih kategori.',
      'Isi nominal lebih dari 0.',
      'Isi keterangan.',
      'Ambil foto nota.',
    ]) {
      expect(find.text(e), findsOneWidget, reason: e);
    }
    final err = tester
        .widget<Text>(find.text('Ambil foto nota.'))
        .style!
        .color!;
    expect(contrast(err, MooverColors.surface), greaterThanOrEqualTo(4.5));
    expect(find.byType(ReimburseFormScreen), findsOneWidget);

    await tap(
      tester,
      find.byWidgetPredicate((w) => w is DropdownButtonFormField<String>),
    );
    await tap(tester, find.text('BBM').last);
    Finder labeled(String label) => find.descendant(
      of: find.widgetWithText(MooverField, label),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(labeled('Nominal'), '1a5000');
    await tester.enterText(labeled('Keterangan'), 'Isi bensin uji');
    await tap(tester, find.text('Simulasi tanpa kamera'));
    expect(find.text('Foto nota contoh'), findsOneWidget);
    await tap(tester, find.text('Kirim pengajuan'));

    expect(find.byType(ReimburseFormScreen), findsNothing);
    final now = DateTime.now();
    final number =
        'RMB-${now.year}${now.month.toString().padLeft(2, '0')}-'
        '${now.year == 2026 && now.month == 10 ? '0005' : '0001'}';
    expect(
      find.text('$number disimpan di perangkat (belum dikirim ke server).'),
      findsOneWidget,
    );
    expect(find.textContaining('berhasil'), findsNothing);
    expect(item(number), findsWidgets);
    expect(find.text('Rp 15.000'), findsWidgets);

    await reimburseStore.load();
    final saved = reimburseStore.items!.firstWhere((r) => r.number == number);
    expect(saved.draft.amount, 15000);
    expect(saved.draft.category, ReimburseCategory.fuel.name);
    expect(saved.status, ReimburseStatus.submitted);
    expect(saved.timeline.single.actor, driverActor);
  });

  testWidgets('S16 Dibayar: rincian, bukti transfer, timeline', (tester) async {
    await openTab(tester);
    await tap(tester, item('RMB-202610-0002').last);
    expect(find.byType(ReimburseDetailScreen), findsOneWidget);
    expect(find.text('Parkir di Kantor Cabang (contoh)'), findsOneWidget);
    expect(find.text('Bukti transfer'), findsOneWidget);
    expect(find.text('Nominal transfer'), findsOneWidget);
    final labels = find.descendant(
      of: find.byType(ListView),
      matching: find.textContaining(RegExp(r'^(Diajukan|Disetujui|Dibayar)$')),
    );
    expect(
      [for (final t in tester.widgetList<Text>(labels)) t.data],
      ['Dibayar', 'Dibayar', 'Disetujui', 'Diajukan'],
    );
    expect(
      find.text('6 Okt 2026, 11.00 WIB · Finance (contoh)'),
      findsOneWidget,
    );
    expect(find.text('Perbaiki & ajukan ulang'), findsNothing);
  });

  testWidgets('S16 Ditolak → ajukan ulang: catatan tampil, riwayat tetap', (
    tester,
  ) async {
    const note =
        'Foto nota buram, nominal tidak terbaca. Unggah ulang foto nota.';
    await openTab(tester);
    await tap(tester, item('RMB-202610-0001').last);
    expect(find.text(note), findsNWidgets(2));
    await tap(tester, find.text('Perbaiki & ajukan ulang'));

    expect(find.text('Ajukan ulang'), findsOneWidget);
    expect(find.text(note), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(note)).dy,
      lessThan(tester.getTopLeft(find.text('Tanggal')).dy),
    );
    expect(find.text('75000'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, '75000'),
      '70000',
    );
    await tap(tester, find.text('Kirim ulang'));

    expect(find.byType(ReimburseDetailScreen), findsOneWidget);
    expect(find.text('Rp 70.000'), findsOneWidget);
    expect(find.text('Perbaiki & ajukan ulang'), findsNothing);
    expect(find.text(note), findsOneWidget, reason: 'di timeline');
    expect(find.text('Diajukan ulang setelah diperbaiki.'), findsOneWidget);
    expect(
      find.text(
        'Pengajuan ulang disimpan di perangkat (belum dikirim ke '
        'server).',
      ),
      findsOneWidget,
    );
    final r = reimburseStore.items!.firstWhere(
      (r) => r.number == 'RMB-202610-0001',
    );
    expect(
      [for (final e in r.timeline) e.status],
      [
        ReimburseStatus.submitted,
        ReimburseStatus.rejected,
        ReimburseStatus.submitted,
      ],
    );
  });

  testWidgets('S14 kosong: "Belum ada pengajuan" + Ajukan → S15', (
    tester,
  ) async {
    await reimburseStore.load();
    reimburseStore.items = [];
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Reimburse'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada pengajuan'), findsOneWidget);
    expect(find.text('Reimburse terakhir', skipOffstage: false), findsNothing);
    await tap(tester, find.widgetWithText(OutlinedButton, 'Ajukan'));
    expect(find.byType(ReimburseFormScreen), findsOneWidget);
  });

  testWidgets('320dp, teks 200%: S14, S15, S16 tanpa overflow; target sentuh', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    await openTab(tester, textScale: 2);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tap(tester, item('RMB-202610-0001').last);
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tap(tester, find.text('Perbaiki & ajukan ulang'));
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    for (
      var i = 0;
      i < 40 && find.text('Kirim ulang').evaluate().isEmpty;
      i++
    ) {
      await tester.dragFrom(const Offset(10, 400), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'gulir $i');
    }
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Kirim ulang'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  test('skema SQLite menolak nilai di luar kontrak', () async {
    await reimburseStore.load();
    final bad = (
      date: DateTime(2026, 10, 9),
      category: ReimburseCategory.toll.name,
      categoryLabel: ReimburseCategory.toll.label,
      amount: 0,
      description: 'x',
      tripNumber: null,
      receiptPhotos: const <String>[],
    );
    await expectLater(reimburseStore.submit(bad), throwsA(anything));
  });

  group('foto nota 1–5 + bukti transfer (2026-12-24)', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('nota_uji');
      receiptDir = dir.path;
    });
    tearDown(() {
      takeReceiptPhoto = () async => null;
      receiptDir = null;
      dir.deleteSync(recursive: true);
    });

    void camera({int bytes = 100}) {
      var n = 0;
      takeReceiptPhoto = () async {
        final f = File('${dir.path}/foto_${n++}.jpg')
          ..writeAsBytesSync(List.filled(bytes, 1));
        return f.path;
      };
    }

    Future<void> shoot(
      WidgetTester tester,
      String label,
      bool Function() done,
    ) async {
      await tester.tap(find.text(label));
      for (var i = 0; i < 100 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
    }

    int photos() => find.byType(ReceiptPhoto).evaluate().length;

    Future<void> openForm(WidgetTester tester) async {
      await tester.pumpWidget(app(home: const ReimburseFormScreen()));
      await tester.pumpAndSettle();
    }

    testWidgets('tambah sampai 5 foto, hapus satu, lalu tambah lagi', (
      tester,
    ) async {
      camera();
      await openForm(tester);
      await shoot(tester, 'Ambil foto nota', () => photos() == 1);
      for (var i = 1; i < maxReceiptPhotos; i++) {
        await shoot(
          tester,
          'Tambah foto ($i/$maxReceiptPhotos)',
          () => photos() == i + 1,
        );
      }
      expect(find.byType(ReceiptPhoto), findsNWidgets(5));
      expect(find.textContaining('Tambah foto'), findsNothing);
      expect(find.text('Maksimal 5 foto nota.'), findsOneWidget);

      await tap(tester, find.byTooltip('Hapus foto nota 2'));
      expect(find.byType(ReceiptPhoto), findsNWidgets(4));
      expect(find.text('Tambah foto (4/5)'), findsOneWidget);
    });

    testWidgets('foto >1 MB ditolak di HP, tidak masuk daftar', (tester) async {
      camera(bytes: maxReceiptBytes + 1);
      await openForm(tester);
      await shoot(
        tester,
        'Ambil foto nota',
        () => find.textContaining('lebih dari 1 MB').evaluate().isNotEmpty,
      );
      expect(
        find.text('Ukuran foto lebih dari 1 MB. Foto ulang.'),
        findsOneWidget,
      );
      expect(find.byType(ReceiptPhoto), findsNothing);
    });

    testWidgets('bukti transfer gambar: tampil + tombol buka; PDF: tombol', (
      tester,
    ) async {
      final opened = <Uri>[];
      openExternal = (u) async {
        opened.add(u);
        return true;
      };
      addTearDown(() => openExternal = (_) async => false);
      Reimbursement paid(String mime) => (
        id: 'RMB-UJI',
        number: 'RMB-203001-0009',
        draft: (
          date: DateTime(2030, 1, 2),
          category: 'CAT-UJI',
          categoryLabel: 'Uji',
          amount: 1000,
          description: 'Uji bukti',
          tripNumber: null,
          receiptPhotos: const <String>[],
        ),
        status: ReimburseStatus.paid,
        timeline: const [],
        transfer: (
          date: DateTime(2030, 1, 5),
          amount: 1000,
          proof: 'https://s3.uji.example/bukti',
          proofMime: mime,
        ),
      );
      reimburseStore.items = [paid('image/png')];
      await tester.pumpWidget(
        app(home: const ReimburseDetailScreen(id: 'RMB-UJI')),
      );
      await tester.pump();
      expect(find.byType(Image), findsOneWidget, reason: 'gambar bukti');
      await tap(tester, find.text('Buka ukuran penuh'));
      expect(opened, [Uri.parse('https://s3.uji.example/bukti')]);

      reimburseStore.items = [paid('application/pdf')];
      reimburseStore.notifyListeners();
      await tester.pump();
      expect(find.byType(Image), findsNothing, reason: 'PDF: tanpa gambar');
      await tap(tester, find.text('Buka bukti transfer'));
      expect(opened, hasLength(2));
    });
  });

  test('bukti transfer: hanya link https yang dibuka', () {
    expect(safeProofUrl('https://s3.uji.example/bukti.pdf'), isTrue);
    for (final bad in [
      'http://s3.uji.example/bukti.pdf',
      'intent://scan#Intent;end',
      'file:///sdcard/x',
      'javascript:alert(1)',
      'bukan url',
    ]) {
      expect(safeProofUrl(bad), isFalse, reason: bad);
    }
  });

  test('logout: semua salinan foto nota dihapus, file lain tidak', () async {
    final dir = Directory.systemTemp.createTempSync('nota_logout');
    addTearDown(() => dir.deleteSync(recursive: true));
    receiptDir = dir.path;
    addTearDown(() => receiptDir = null);
    final nota = File('${dir.path}/nota_1.jpg')..writeAsBytesSync([1]);
    final db = File('${dir.path}/moover.db')..writeAsBytesSync([1]);
    await deleteAllReceiptPhotos();
    expect(nota.existsSync(), isFalse);
    expect(db.existsSync(), isTrue, reason: 'DB tidak ikut terhapus');
  });

  testWidgets('filter ringkas (2026-12-27): banner "2 pengajuan ditolak" '
      'menampilkan yang Ditolak saja, chip Selesai terpilih', (tester) async {
    Reimbursement r(String id, ReimburseStatus st, int amount) => (
      id: id,
      number: 'RMB-203001-$id',
      draft: (
        date: DateTime(2030, 1, 2),
        category: 'CAT-UJI',
        categoryLabel: 'Uji',
        amount: amount,
        description: 'Uji',
        tripNumber: null,
        receiptPhotos: const <String>[],
      ),
      status: st,
      timeline: const [],
      transfer: null,
    );
    reimburseStore.items = [
      r('0001', ReimburseStatus.rejected, 11000),
      r('0002', ReimburseStatus.rejected, 22000),
      r('0003', ReimburseStatus.paid, 33000),
      r('0004', ReimburseStatus.submitted, 44000),
    ];
    await openTab(tester);
    await tap(tester, find.textContaining('2 pengajuan ditolak'));
    expect([
      for (final t in tester.widgetList<MooverReimburseItem>(
        find.byType(MooverReimburseItem),
      ))
        t.amount,
    ], unorderedEquals(['Rp 11.000', 'Rp 22.000']));
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Selesai 3'))
          .selected,
      isTrue,
    );
    await tap(tester, find.widgetWithText(ChoiceChip, 'Selesai 3'));
    expect(find.byType(MooverReimburseItem), findsNWidgets(3));
  });
}
