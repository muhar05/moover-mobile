import 'dart:async';
import 'dart:math' show atan2, pi;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:moover/ui/attendance/attendance_screen.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:moover/ui/core/widgets/widgets.dart';
import 'package:moover/ui/faq/faq_screen.dart';
import 'package:moover/ui/landing/landing_screen.dart';
import 'package:moover/ui/login/app_data.dart';
import 'package:moover/ui/login/login_screen.dart';
import 'package:moover/ui/login/session.dart';
import 'package:moover/ui/main_menu/main_menu_screen.dart';
import 'package:moover/ui/profile/profile_screen.dart';
import 'package:moover/ui/reimburse/reimburse_form_screen.dart';
import 'package:moover/ui/reimburse/reimburse_store.dart';
import 'package:moover/ui/reimburse/reimburse_detail_screen.dart';
import 'package:moover/ui/support/support_screen.dart';
import 'package:moover/ui/time_log/time_log_screen.dart';
import 'package:moover/ui/trip/trip_detail_screen.dart'
    show RoadRoute, TripHistoryScreen, fetchRoute;
import 'package:moover/ui/vehicle/vehicle_screen.dart';
import 'package:moover/ui/main_menu/mock_data.dart'
    show
        clockIn,
        clockOut,
        demoDriverEmail,
        faqs,
        supportContacts,
        extraTrips,
        pastTrips,
        tripStatus,
        tripsToday,
        canceled,
        vehicle,
        waitingFeedback;

import '../../fake_api.dart';
import '../core/design_system_test.dart' show contrast;

const tabs = ['Beranda', 'Trip', 'Reimburse', 'Akun'];

/// [reduceMotion]: animasi trip berulang, pumpAndSettle tak selesai.
Widget app({
  Widget home = const MainMenuScreen(),
  double textScale = 1,
  bool reduceMotion = true,
}) => MaterialApp(
  theme: mooverTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: reduceMotion,
    ),
    child: child!,
  ),
  home: home,
);

/// Header navy (Beranda, Akun), termasuk tab yang tidak tampil.
Finder navyBox() => find.byElementPredicate(
  (e) =>
      e.widget is DecoratedBox &&
      (e.widget as DecoratedBox).decoration is BoxDecoration &&
      ((e.widget as DecoratedBox).decoration as BoxDecoration).color ==
          MooverColors.navy &&
      e
              .findAncestorWidgetOfExactType<
                AnnotatedRegion<SystemUiOverlayStyle>
              >() !=
          null,
  skipOffstage: false,
);

Future<void> openHistory(WidgetTester tester) async {
  await tester.tap(tab('Trip'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text('7 Okt 2026'),
    300,
    scrollable: find.byType(Scrollable).hitTestable().first,
  );
  await tester.pumpAndSettle();
}

/// Keluar di bawah menu Akun: gulir dulu.
Future<void> tapLogout(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Keluar').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Keluar').first);
  await tester.pumpAndSettle();
}

Finder tab(String label) => find.descendant(
  of: find.byType(MooverBottomNavigation),
  matching: find.text(label),
);

int selectedTab(WidgetTester tester) => tester
    .widget<MooverBottomNavigation>(find.byType(MooverBottomNavigation))
    .selectedIndex;

void main() {
  // Status clock-in simulasi global (ValueNotifier): reset tiap tes.
  setUp(() => clockIn.value = clockOut.value = null);

  testWidgets('tepat empat tab dengan label yang ditentukan; awal Beranda', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    final bar = tester.widget<MooverBottomNavigation>(
      find.byType(MooverBottomNavigation),
    );
    expect(bar.items, hasLength(4));
    expect([for (final d in bar.items) d.label], tabs);
    expect(bar.selectedIndex, 0);
    expect(
      find.descendant(
        of: find.byType(MooverBottomNavigation),
        matching: find.byType(InkWell),
      ),
      findsNWidgets(5), // 4 tab + tombol Clock-in tengah (2026-11-29)
    );
  });

  testWidgets('keempat tab bisa dibuka dan menampilkan isinya', (tester) async {
    await tester.pumpWidget(app());
    final content = {
      'Beranda': 'Jadwal hari ini',
      'Trip': 'Riwayat',
      'Reimburse': 'Rp 300.000',
      'Akun': 'PN $demoEmployeeId',
    };
    for (final (i, label) in tabs.indexed) {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
      expect(selectedTab(tester), i);
      expect(find.text(content[label]!), findsOneWidget, reason: label);
      // Banner MOCK/DEMO dihapus (2026-10-10), termasuk tab tak tampil.
      expect(
        find.byWidgetPredicate(
          (w) =>
              (w is Container && w.color == StatusTone.warn.background) ||
              (w is DecoratedBox &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).color ==
                      StatusTone.warn.background),
          skipOffstage: false,
        ),
        findsNothing,
        reason: label,
      );
      expect(
        find.byIcon(Icons.info_outline, skipOffstage: false),
        findsNothing,
        reason: label,
      );
      expect(
        find.textContaining('Data contoh', skipOffstage: false),
        findsNothing,
      );
    }
  });

  testWidgets('state tab dipertahankan saat berpindah tab', (tester) async {
    await tester.pumpWidget(app());
    // Segmen Hari ini/Riwayat dihapus (2026-10-10).
    await openHistory(tester);
    expect(find.text('Selesai'), findsOneWidget);
    double offset() => tester
        .state<ScrollableState>(find.byType(Scrollable).hitTestable().first)
        .position
        .pixels;
    final before = offset();
    expect(before, greaterThan(0));

    await tester.tap(tab('Beranda'));
    await tester.pumpAndSettle();
    await tester.tap(tab('Trip'));
    await tester.pumpAndSettle();
    expect(offset(), before, reason: 'posisi gulir di-reset');
    expect(find.text('Selesai'), findsOneWidget);
  });

  testWidgets('Landing → Login → Main Menu; Back tidak kembali ke Login', (
    tester,
  ) async {
    await tester.pumpWidget(app(home: const LandingScreen()));
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, fakePn);
    await tester.enterText(find.byType(TextFormField).last, fakePassword);
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(find.byType(MainMenuScreen), findsOneWidget);

    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    expect(nav.canPop(), isFalse, reason: 'Login/Landing masih di stack');
    // Back sistem: tanpa route di bawah, app ditutup OS.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(LandingScreen), findsNothing);
    expect(find.byType(MainMenuScreen), findsOneWidget);
  });

  testWidgets('logout dengan konfirmasi kembali ke Login tanpa Back', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();

    await tapLogout(tester);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.byType(MainMenuScreen), findsOneWidget);

    await tapLogout(tester);
    await tester.tap(find.text('Keluar').last); // tombol di sheet
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainMenuScreen), findsNothing);
    expect(
      tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
      isFalse,
    );
  });

  testWidgets('item trip: data, kartu sendiri, riwayat per tanggal', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    final home = tester
        .widgetList<MooverTripItem>(find.byType(MooverTripItem))
        .map(
          (t) =>
              (t.time, t.origin, t.destination, t.passengers, t.status, t.tone),
        )
        .toList();
    // Kartu ringkas (2026-11-29): tujuan saja, alamat di S07.
    expect(home, [
      (
        '09.30 WIB',
        null,
        'Kantor Cabang (contoh)',
        '2 penumpang',
        'Terjadwal',
        StatusTone.neutral,
      ),
      (
        '13.00 WIB',
        null,
        'Kantor Pusat (contoh)',
        '1 penumpang',
        'Terjadwal',
        StatusTone.neutral,
      ),
    ]);
    expect(
      find.ancestor(
        of: find.byType(MooverTripItem),
        matching: find.byType(Card),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(MooverTripItem),
        matching: find.byType(Card),
      ),
      findsNWidgets(2),
    );
    expect(
      tester
          .widgetList<MooverTripItem>(find.byType(MooverTripItem))
          .map((t) => t.next),
      [true, false],
    );

    await openHistory(tester);
    // Item milik header tanggal terdekat di atasnya (urutan vertikal).
    final headers = {
      for (final d in ['8 Okt 2026', '7 Okt 2026'])
        d: tester.getTopLeft(find.text(d)).dy,
    };
    final grouped = <String, List<String>>{};
    for (final e in find.byType(MooverTripItem).evaluate()) {
      final t = e.widget as MooverTripItem;
      final y = tester.getTopLeft(find.byWidget(t)).dy;
      final date =
          (headers.entries.where((h) => h.value < y).toList()
                ..sort((a, b) => b.value.compareTo(a.value)))
              .first
              .key;
      (grouped[date] ??= []).add(
        '${t.time} ${t.status} ${t.origin}/${t.destination}',
      );
    }
    expect(grouped, {
      '8 Okt 2026': [
        '14.00 WIB Selesai Kantor Pusat/Bandara (contoh)',
        '08.00 WIB Menunggu Feedback Kantor Pusat/Kantor Cabang (contoh)',
      ],
      '7 Okt 2026': [
        '10.00 WIB Dibatalkan Kantor Cabang/Kantor Pusat (contoh)',
      ],
    });
    expect(find.text('2 trip'), findsWidgets);
    expect(find.text('1 trip'), findsOneWidget);
    expect(find.textContaining('penumpang').hitTestable(), findsNothing);
  });

  testWidgets('rute tampil sebagai timeline, bukan teks dengan "→"', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    // Termasuk tab tak tampil (IndexedStack).
    expect(find.textContaining('→', skipOffstage: false), findsNothing);
    await openHistory(tester);
    expect(find.textContaining('→', skipOffstage: false), findsNothing);
    await tester.tap(tab('Beranda'));
    await tester.pumpAndSettle();

    // V2.1 (2026-10-10): timeline hanya di Riwayat.
    expect(find.byType(MooverRouteTimeline), findsNothing);
    expect(
      tester.getSemantics(find.byType(MooverTripItem).first),
      isSemantics(
        label:
            '09.30 WIB\nKe Kantor Cabang (contoh)\n'
            'Berikutnya\nTerjadwal\n2 penumpang',
      ),
    );
    await openHistory(tester);
    expect(find.byType(MooverRouteTimeline), findsNWidgets(3));
    expect(
      tester
          .widgetList<MooverRouteTimeline>(
            find.descendant(
              of: find.byType(MooverTripItem),
              matching: find.byType(MooverRouteTimeline),
            ),
          )
          .map((r) => r.onDark),
      everyElement(isFalse),
    );
    expect(
      tester.getSemantics(find.byType(MooverTripItem).first),
      isSemantics(
        label:
            // Urutan baca = urutan visual (rute lalu status, 2026-11-29).
            '14.00 WIB\n'
            'Dari Kantor Pusat ke Bandara (contoh)\nSelesai',
      ),
    );
    handle.dispose();
  });

  testWidgets('kartu agenda: data, di header navy, kontras, tanpa aksi', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    final agenda = find.byType(MooverAgendaCard);
    expect(agenda, findsOneWidget);
    Finder inAgenda(Finder f) => find.descendant(of: agenda, matching: f);

    // Jam besar dihapus, dobel dengan status bar HP (2026-11-24).
    expect(
      inAgenda(
        find.byWidgetPredicate(
          (w) => w is Text && RegExp(r'^\d\d\.\d\d').hasMatch(w.data!),
        ),
      ),
      findsNothing,
    );
    final today = formatDate(DateTime.now());
    for (final t in [
      'Agenda hari ini',
      today,
      'Belum clock-in hari ini.',
      'Jam operasional 07.30–16.30',
      '0/30 trip', // progres target harian dummy (2026-11-29)
    ]) {
      expect(inAgenda(find.text(t)), findsOneWidget, reason: t);
    }
    expect(
      tester
          .widget<FractionallySizedBox>(
            inAgenda(find.byType(FractionallySizedBox)),
          )
          .widthFactor,
      0,
    );
    // Jumlah trip terjadwal hanya di Jadwal hari ini (2026-11-29).
    expect(find.text('2 trip'), findsOneWidget);
    expect(inAgenda(find.byType(MooverRouteTimeline)), findsNothing);
    expect(inAgenda(find.text('Berikutnya')), findsNothing);
    double y(String t) => tester.getTopLeft(inAgenda(find.text(t))).dy;
    final barY = tester.getTopLeft(inAgenda(find.byType(ClipRRect))).dy;
    expect(y('Agenda hari ini'), lessThan(barY));
    expect(y('Belum clock-in hari ini.'), lessThan(barY));
    expect(barY, lessThan(y('Jam operasional 07.30–16.30')));

    // V2.1: kartu putih 8% di header navy, radius 20.
    final card =
        tester
                .widget<DecoratedBox>(inAgenda(find.byType(DecoratedBox)).first)
                .decoration
            as BoxDecoration;
    expect(card.color, MooverAgendaCard.fill);
    expect(card.borderRadius, BorderRadius.circular(MooverRadius.card));
    final agendaRect = tester.getRect(agenda);
    expect(tester.getRect(navyBox().first).intersect(agendaRect), agendaRect);

    // Kontras di navy dan kartu: teks ≥4,5, indikator ≥3.
    Color textColor(String t) =>
        tester.widget<Text>(inAgenda(find.text(t))).style!.color!;
    final cardBg = Color.alphaBlend(MooverAgendaCard.fill, MooverColors.navy);
    for (final stop in [MooverColors.navy, cardBg]) {
      for (final t in [
        'Agenda hari ini',
        today,
        'Belum clock-in hari ini.',
        'Jam operasional 07.30–16.30',
        '0/30 trip',
      ]) {
        expect(
          contrast(textColor(t), stop),
          greaterThanOrEqualTo(4.5),
          reason: '$t / $stop',
        );
      }
      // Isi bar progres (nonteks) ≥3.
      expect(contrast(MooverColors.cyan, stop), greaterThanOrEqualTo(3));
    }
    // Pill amber: warna garis = teks (sudah ≥4,5 di atas).
    final pill = tester.widget<DecoratedBox>(
      find
          .ancestor(
            of: find.text('Belum clock-in hari ini.'),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final pillShape =
        (pill.decoration as ShapeDecoration).shape as StadiumBorder;
    expect(pillShape.side.color, MooverColors.amber);
    expect(textColor('Belum clock-in hari ini.'), MooverColors.amber);

    // Clock-in pindah ke tengah navigasi (2026-11-29): kartu tanpa aksi.
    expect(
      inAgenda(find.byWidgetPredicate((w) => w is ButtonStyleButton)),
      findsNothing,
    );
    expect(find.textContaining('berhasil'), findsNothing);
    handle.dispose();
  });

  testWidgets('header navy Beranda: sudut bawah 32, sapaan, status bar', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    expect(navyBox(), findsNWidgets(2));
    final home = navyBox().first;
    expect(
      (tester.widget<DecoratedBox>(home).decoration as BoxDecoration)
          .borderRadius,
      const BorderRadius.vertical(bottom: Radius.circular(32)),
    );
    expect(tester.getTopLeft(home), Offset.zero);
    expect(tester.getSize(home).width, 800);
    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find
          .ancestor(
            of: home,
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .first,
    );
    expect(region.value, SystemUiOverlayStyle.light);

    Color color(String t) => tester.widget<Text>(find.text(t)).style!.color!;
    final greet = '${greeting(DateTime.now().hour)},';
    expect(color(greet), MooverColors.sky);
    expect(color(demoDriverName), MooverColors.surface);
    for (final t in [greet, demoDriverName]) {
      expect(contrast(color(t), MooverColors.navy), greaterThanOrEqualTo(4.5));
    }
    expect(
      tester.getSemantics(find.text(greet)),
      isSemantics(label: '$greet\n$demoDriverName', isHeader: true),
    );

    // Lonceng notifikasi menggantikan avatar (2026-11-29); Q-T2 belum
    // diputuskan: "belum tersedia", tanpa badge.
    final inHeader = find.descendant(
      of: find.ancestor(of: home, matching: find.byType(Stack)).first,
      matching: find.byType(MooverAvatar),
    );
    expect(inHeader, findsNothing);
    final bell = find.byTooltip('Notifikasi');
    expect(bell, findsOneWidget);
    expect(tester.getSize(bell), const Size(48, 48));
    expect(
      tester.getCenter(bell).dy,
      closeTo(tester.getCenter(find.text(demoDriverName)).dy, 24),
    );
    expect(
      tester.getCenter(bell).dx,
      greaterThan(tester.getCenter(find.text(demoDriverName)).dx),
    );
    final bellIcon = tester.widget<Icon>(
      find.descendant(of: bell, matching: find.byType(Icon)),
    );
    expect(bellIcon.icon, LucideIcons.bell);
    expect(
      tester.getSemantics(bell),
      isSemantics(tooltip: 'Notifikasi', isButton: true, hasTapAction: true),
    );
    expect(find.byType(Badge), findsNothing);
    await tester.tap(bell);
    await tester.pump();
    expect(find.text('Notifikasi belum tersedia.'), findsOneWidget);

    // Watermark 10% (V2.1), di-Clip navy, tanpa semantik.
    final marks = find.descendant(
      of: navyBox(),
      matching: find.byType(MooverMark, skipOffstage: false),
      skipOffstage: false,
    );
    expect(marks, findsNWidgets(2));
    expect(find.byType(MooverMark, skipOffstage: false), findsNWidgets(3));
    for (final m in tester.widgetList<MooverMark>(marks)) {
      expect(m.opacity, 0.10);
    }
    for (final box in [home, navyBox().last]) {
      final clip = find.ancestor(
        of: find.descendant(
          of: box,
          matching: find.byType(MooverMark, skipOffstage: false),
          skipOffstage: false,
        ),
        matching: find.byType(Container, skipOffstage: false),
      );
      expect(tester.widget<Container>(clip.first).clipBehavior, Clip.antiAlias);
    }
    final markRect = tester.getRect(marks.first);
    expect(markRect.right, greaterThan(800), reason: 'terpotong di kanan');
    handle.dispose();
  });

  testWidgets('Akun: header navy, kartu profil menumpang, Keluar tone err', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();

    final header = navyBox().last;
    final title = find.text('Akun').first;
    expect(
      find.descendant(of: find.byType(MooverBottomNavigation), matching: title),
      findsNothing,
    );
    final titleColor = tester.widget<Text>(title).style!.color!;
    expect(contrast(titleColor, MooverColors.navy), greaterThanOrEqualTo(4.5));

    final profile = find.ancestor(
      of: find.text('PN $demoEmployeeId'),
      matching: find.byType(Card),
    );
    expect(
      (tester.widget<Card>(profile).shape as RoundedRectangleBorder)
          .borderRadius,
      const BorderRadius.all(Radius.circular(MooverRadius.lg)),
    );
    final navyBottom = tester.getBottomLeft(header).dy;
    expect(tester.getTopLeft(profile).dy, lessThan(navyBottom));
    expect(tester.getBottomLeft(profile).dy, greaterThan(navyBottom));

    final logout = find.ancestor(
      of: find.text('Keluar'),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    final style = tester.widget<ButtonStyleButton>(logout).style!;
    final bg = style.backgroundColor!.resolve({})!;
    final fg = style.foregroundColor!.resolve({})!;
    expect((bg, fg), (StatusTone.err.background, StatusTone.err.foreground));
    expect(contrast(fg, bg), greaterThanOrEqualTo(4.5));
    expect(tester.getSize(logout).height, greaterThanOrEqualTo(52));
  });

  testWidgets('Akun (2026-12-01): kartu ID + nopol, rating, grup Kerja/'
      'Bantuan, footer versi', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(800, 4000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();

    // Kartu: Employee ID + nomor polisi; email pindah ke S18 (2026-12-01).
    const id = 'PN $demoEmployeeId';
    // Tidak dipotong (dipakai untuk login/support).
    expect(tester.widget<Text>(find.text(id)).maxLines, isNull);
    expect(find.text(demoDriverEmail), findsNothing);
    expect(find.textContaining(vehicle.model), findsNothing);
    final chipText = tester.widget<Text>(find.text(vehicle.plate));
    expect(chipText.style!.color, StatusTone.live.foreground);
    expect(
      contrast(StatusTone.live.foreground, StatusTone.live.background),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      tester.getSemantics(find.text(demoDriverName).last),
      isSemantics(
        label: '$demoDriverName\n$id\nNomor polisi ${vehicle.plate}',
        isButton: true,
        hasTapAction: true,
      ),
    );

    // Rating rata-rata (KAK §7.1) dari feedback demo: satu trip, rating 4.
    String? tile(String t) => tester
        .getSemantics(
          find
              .descendant(
                of: find.byType(MergeSemantics),
                matching: find.text(t),
              )
              .first,
        )
        .label;
    expect(
      tile('Rating layanan'),
      'Rating layanan\n4,0\ndari 1 feedback penumpang',
    );
    // Riwayat demo: Selesai + Menunggu Feedback (Dibatalkan tidak).
    expect(tile('Trip selesai'), 'Trip selesai\n2\ntotal di riwayat');

    final logo = find.bySemanticsLabel('Moover');
    expect(logo, findsOneWidget);
    expect(
      tester.getCenter(logo).dx,
      greaterThan(tester.getCenter(find.text('Akun').first).dx),
    );

    // Urutan menu (2026-12-01): Informasi profil (dobel kartu) dan Ubah
    // kata sandi (belum ada) dihapus; grup Akun jadi Kerja.
    for (final gone in ['Informasi profil', 'Ubah kata sandi', 'AKUN']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    const groups = {
      'Kerja': ['Kendaraan', 'Time Log'],
      'Bantuan': ['Bantuan & FAQ', 'Hubungi support'],
    };
    expect(
      tester.getTopLeft(find.text('Rating layanan')).dy,
      lessThan(tester.getTopLeft(find.text('KERJA')).dy),
    );
    double y(Finder f) => tester.getTopLeft(f).dy;
    final order = <Finder>[];
    for (final MapEntry(key: group, value: menus) in groups.entries) {
      final header = find.text(group.toUpperCase());
      expect(
        tester.getSemantics(header),
        isSemantics(label: group, isHeader: true),
      );
      order.add(header);
      for (final m in menus) {
        order.add(find.text(m).last);
      }
    }
    for (var i = 1; i < order.length; i++) {
      expect(y(order[i]), greaterThan(y(order[i - 1])), reason: '$i');
    }
    expect(y(find.text('Keluar')), greaterThan(y(order.last)));
    expect(y(find.text('Moover v0.1.0')), greaterThan(y(find.text('Keluar'))));

    Color iconColor(String m) => tester
        .widget<Icon>(
          find
              .descendant(
                of: find.ancestor(
                  of: find.text(m).last,
                  matching: find.byType(InkWell),
                ),
                matching: find.byType(Icon),
              )
              .first,
        )
        .color!;
    expect(iconColor('Time Log'), StatusTone.info.foreground);
    expect(iconColor('Hubungi support'), StatusTone.live.foreground);

    // Semua menu punya layar (S05, S19–S21 dites terpisah); tidak ada
    // lagi menu "belum tersedia" di Akun.
    for (final m in [...groups.values.expand((m) => m)]) {
      final row = find.text(m).last;
      expect(
        tester.getSemantics(row),
        isSemantics(isButton: true, hasTapAction: true),
        reason: m,
      );
      expect(tester.getSemantics(row).label, startsWith(m));
    }
    expect(find.byType(MainMenuScreen), findsOneWidget);

    final footer = tester.widget<Text>(find.text('Moover v0.1.0'));
    expect(
      contrast(footer.style!.color!, MooverColors.background),
      greaterThanOrEqualTo(4.5),
    );
    expect(tester.getSize(find.byType(MooverMark).last).height, 14);
    handle.dispose();
  });

  testWidgets('sheet logout V2.1: judul, pesan clock-out, tombol merah', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();
    await tapLogout(tester);

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      tester.getSemantics(find.text('Keluar dari Moover?')),
      isSemantics(label: 'Keluar dari Moover?', isHeader: true),
    );
    final body = tester.widget<Text>(
      find.textContaining('Pastikan Anda sudah clock-out'),
    );
    expect(
      contrast(body.style!.color!, MooverColors.surface),
      greaterThanOrEqualTo(4.5),
    );
    final confirm = find.ancestor(
      of: find.text('Keluar').last,
      matching: find.byType(FilledButton),
    );
    final style = tester.widget<FilledButton>(confirm).style!;
    final bg = style.backgroundColor!.resolve({})!;
    final fg = style.foregroundColor!.resolve({})!;
    expect((bg, fg), (StatusTone.err.foreground, MooverColors.surface));
    expect(contrast(fg, bg), greaterThanOrEqualTo(4.5));
    final cancel = find.widgetWithText(OutlinedButton, 'Batal');
    for (final b in [confirm, cancel]) {
      expect(tester.getSize(b).height, 54);
    }
    expect(
      tester.getTopLeft(cancel).dy,
      tester.getTopLeft(confirm).dy,
      reason: 'berdampingan',
    );
    expect(
      tester.getTopLeft(cancel).dx,
      lessThan(tester.getTopLeft(confirm).dx),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();

    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(textScale: 2));
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();
    await tapLogout(tester);
    expect(tester.takeException(), isNull);
    // Isi > 9/16 layar: sheet lebih tinggi, sisanya digulir.
    expect(
      tester.getSize(find.byType(BottomSheet)).height,
      greaterThan(568 * 9 / 16),
    );
    await tester.ensureVisible(find.text('Batal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('tab Trip (2026-12-01): status clock-in, petunjuk ringkas, '
      'Riwayat di layar pertama; tanpa kendaraan dan tips', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(tab('Trip'));
    await tester.pumpAndSettle();

    expect(find.byType(SegmentedButton<bool>), findsNothing);
    expect(find.text('Hari ini'), findsNothing);

    // Available = sudah clock-in (2026-10-10); mock belum clock-in.
    expect(clockIn.value, isNull);
    expect(find.text('Belum clock-in hari ini.'), findsNothing);
    expect(find.byType(Switch), findsNothing);
    final badge = tester.widget<StatusBadge>(find.byType(StatusBadge).first);
    expect((badge.label, badge.tone), ('Tidak bertugas', StatusTone.neutral));
    expect(find.text('Status Available aktif setelah clock-in.'), findsOne);
    final card = tester.widget<MooverExtraTripCard>(
      find.byType(MooverExtraTripCard),
    );
    expect(card.available, isFalse);
    expect(find.text('Tambah trip baru'), findsNothing);
    expect(
      find.text('Clock-in untuk menambah trip di luar jadwal.'),
      findsOneWidget,
    );

    // Dihapus (2026-12-01): kendaraan (ada di S19) dan tips statis.
    for (final t in [
      'Kendaraan Anda',
      vehicle.model,
      'Tips berkendara',
      'Patuhi rambu lalu lintas.',
    ]) {
      expect(find.text(t, skipOffstage: false), findsNothing, reason: t);
    }

    // Riwayat + trip pertama terlihat tanpa menggulir (layar 800×600).
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final firstTrip = find
        .descendant(
          of: find.byType(IndexedStack),
          matching: find.byType(MooverTripItem),
        )
        .first;
    expect(
      tester.getRect(find.text('Riwayat')).bottom,
      lessThan(screen.height),
    );
    expect(tester.getRect(firstTrip).top, lessThan(screen.height));
    double y(String t) => tester
        .getTopLeft(
          find.descendant(
            of: find.byType(IndexedStack),
            matching: find.text(t),
          ),
        )
        .dy;
    expect(y('Trip'), lessThan(y('Riwayat')));
  });

  testWidgets('Riwayat tab Trip: maks. 5 trip terbaru + "Lihat semua" ke S12 '
      '(2026-12-01)', (tester) async {
    // 3 riwayat mock + 3 trip hari ini yang selesai/dibatalkan = 6.
    final extra = [
      for (final (i, t) in tripsToday.indexed)
        (
          number: 'TRP-20301231-000${i + 7}',
          date: t.date,
          time: t.time,
          route: t.route,
          address: t.address,
          passengers: t.passengers,
          status: t.status,
          tone: t.tone,
        ),
    ];
    extraTrips.value = [extra.first];
    tripStatus.value = {
      for (final t in [...tripsToday, extra.first]) t.number: waitingFeedback,
    };
    addTearDown(() => tripStatus.value = {});
    await tester.pumpWidget(app());
    await tester.tap(tab('Trip'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ListView).hitTestable().first,
      const Offset(0, -3000),
    );
    await tester.pumpAndSettle();
    expect(pastTrips(), hasLength(6));
    expect(
      find.descendant(
        of: find.byType(IndexedStack),
        matching: find.byType(MooverTripItem, skipOffstage: false),
      ),
      findsNWidgets(5),
    );
    final more = find.widgetWithText(OutlinedButton, 'Lihat semua riwayat (6)');
    expect(more, findsOneWidget);
    expect(tester.getSize(more).height, greaterThanOrEqualTo(48));
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.byType(TripHistoryScreen), findsOneWidget);
  });

  testWidgets('Riwayat tab Trip: ≤5 trip tanpa tombol "Lihat semua"', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(tab('Trip'));
    await tester.pumpAndSettle();
    expect(pastTrips(), hasLength(3));
    expect(find.textContaining('Lihat semua riwayat'), findsNothing);
  });

  testWidgets('tab Reimburse: Ajukan ringkas, filter status, kartu', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(800, 4000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.tap(tab('Reimburse'));
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(
        find.descendant(
          of: find.byType(ListView).hitTestable(),
          matching: find.text('Reimburse'),
        ),
      ),
      isSemantics(label: 'Reimburse', isHeader: true),
    );
    final sub = find.text('Pengajuan biaya tol, parkir, BBM, dan lainnya.');
    final subColor = tester.widget<Text>(sub).style!.color!;
    expect(subColor, MooverColors.textMuted);
    expect(
      contrast(subColor, MooverColors.background),
      greaterThanOrEqualTo(4.5),
    );

    // Ajukan membuka S15 (2026-10-14); kartu ringkas satu baris
    // (2026-12-01): tombol di kanan teks, tinggi ≤100 dp.
    final ajukan = find.text('Ajukan reimburse');
    expect(
      tester.getTopLeft(ajukan).dy,
      lessThan(tester.getTopLeft(find.text('Pengajuan')).dy),
    );
    expect(
      tester.getCenter(ajukan).dx,
      greaterThan(tester.getCenter(find.text('Ada biaya perjalanan?')).dx),
    );
    final submitCard = find
        .ancestor(of: ajukan, matching: find.byType(DecoratedBox))
        .last;
    expect(tester.getSize(submitCard).height, lessThanOrEqualTo(100));
    expect(
      tester
          .getSize(find.widgetWithText(FilledButton, 'Ajukan reimburse'))
          .height,
      greaterThanOrEqualTo(48),
    );
    for (final (t, bg) in [
      ('Ada biaya perjalanan?', MooverColors.navy),
      ('Ajukan dengan foto nota.', MooverColors.navy),
      ('Ajukan reimburse', MooverColors.cyan),
    ]) {
      // Label mewarisi foregroundColor.
      final c = tester
          .widget<RichText>(
            find.descendant(of: find.text(t), matching: find.byType(RichText)),
          )
          .text
          .style!
          .color!;
      expect(contrast(c, bg), greaterThanOrEqualTo(4.5), reason: t);
    }
    await tester.tap(ajukan);
    await tester.pumpAndSettle();
    expect(find.byType(ReimburseFormScreen), findsOneWidget);
    expect(find.text('Form reimburse belum tersedia.'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    final cards = find.ancestor(
      of: find.byType(MooverReimburseItem),
      matching: find.byType(Card),
    );
    expect(find.byType(MooverReimburseItem), findsNWidgets(4));
    expect(
      find.descendant(
        of: find.byType(MooverReimburseItem),
        matching: find.byType(Card),
      ),
      findsNWidgets(4),
    );
    expect(cards, findsNothing, reason: 'tidak dibungkus satu kartu');
    expect(
      tester.getSemantics(find.text('Rp 45.000')),
      isSemantics(
        label: 'Tol\nRp 45.000\nRMB-202610-0004\n8 Okt 2026\nDiajukan',
        hasTapAction: true,
      ),
    );

    // Filter satu baris digeser, jumlah per status (2026-12-01).
    final chips = find.byType(ChoiceChip);
    expect(
      [
        for (final c in tester.widgetList<ChoiceChip>(chips))
          (c.label as Text).data,
      ],
      ['Semua 4', 'Diajukan 1', 'Disetujui 1', 'Ditolak 1', 'Dibayar 1'],
    );
    expect(
      {
        for (final e in chips.evaluate())
          tester.getCenter(find.byWidget(e.widget)).dy,
      },
      hasLength(1),
      reason: 'satu baris',
    );
    expect(
      find.ancestor(
        of: chips.first,
        matching: find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal,
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('4 item'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Ditolak 1'));
    await tester.pumpAndSettle();
    expect(find.text('1 item'), findsOneWidget);
    expect(find.byType(MooverReimburseItem), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MooverReimburseItem),
        matching: find.text('Rp 75.000'),
      ),
      findsOneWidget,
    );
    final selected = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, 'Ditolak 1'),
    );
    expect(selected.selected, isTrue);
    expect(
      contrast(selected.labelStyle!.color!, selected.selectedColor!),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      tester.getSemantics(find.widgetWithText(ChoiceChip, 'Ditolak 1')),
      isSemantics(label: 'Ditolak 1', isSelected: true, isButton: true),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Semua 4'));
    await tester.pumpAndSettle();
    expect(find.byType(MooverReimburseItem), findsNWidgets(4));
    handle.dispose();
  });

  testWidgets('tab Reimburse (2026-12-01): ringkasan nominal, banner '
      'Ditolak → S16, daftar per bulan dengan total', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(800, 4000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.tap(tab('Reimburse'));
    await tester.pumpAndSettle();

    // Seed: Diajukan 45.000, Disetujui 300.000, Dibayar 20.000, Ditolak.
    // Judul petak (judul "Dibayar" juga ada di chip "Dibayar 1").
    String? read(String title) => tester
        .getSemantics(
          find
              .descendant(
                of: find.byType(MergeSemantics),
                matching: find.text(title),
              )
              .first,
        )
        .label;
    expect(read('Diproses'), 'Diproses\nRp 345.000\n2 pengajuan menunggu');
    expect(read('Dibayar'), 'Dibayar\nRp 20.000\n1 pengajuan ditransfer');
    // Ringkasan di atas filter dan daftar.
    expect(
      tester.getTopLeft(find.text('Diproses')).dy,
      lessThan(tester.getTopLeft(find.text('Pengajuan')).dy),
    );

    // Banner Ditolak: di atas daftar, kontras, satu item → S16.
    const banner = '1 pengajuan ditolak, perlu diperbaiki';
    expect(find.text(banner), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(banner)).dy,
      lessThan(tester.getTopLeft(find.text('Pengajuan')).dy),
    );
    final c = tester.widget<Text>(find.text(banner)).style!.color!;
    expect(contrast(c, StatusTone.err.background), greaterThanOrEqualTo(4.5));
    await tester.tap(find.text(banner));
    await tester.pumpAndSettle();
    expect(find.byType(ReimburseDetailScreen), findsOneWidget);
    expect(find.text('RMB-202610-0001'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Per bulan: judul "Okt 2026" + total nominal bulan itu.
    expect(find.text('Okt 2026'), findsOneWidget);
    expect(find.text('Rp 440.000'), findsOneWidget); // 45+300+20+75 ribu
    expect(
      tester.getTopLeft(find.text('Okt 2026')).dy,
      lessThan(tester.getTopLeft(find.byType(MooverReimburseItem).first).dy),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('tab Reimburse: tanpa Ditolak tidak ada banner', (tester) async {
    await reimburseStore.load();
    reimburseStore.items = [
      for (final r in reimburseStore.items!)
        if (r.status != ReimburseStatus.rejected) r,
    ];
    await tester.pumpWidget(app());
    await tester.tap(tab('Reimburse'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ditolak, perlu diperbaiki'), findsNothing);
  });

  testWidgets('"Trip tambahan untuk" dihapus dari tab Trip (2026-11-29)', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(tab('Trip'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ListView).hitTestable().first,
      const Offset(0, -3000),
    );
    await tester.pumpAndSettle();
    for (final t in [
      'Trip tambahan untuk',
      'Antar-jemput mendadak',
      'Permintaan trip baru',
      'Perubahan jadwal atau shift',
    ]) {
      expect(find.text(t, skipOffstage: false), findsNothing, reason: t);
    }
    // Kartu tambah trip tetap ada.
    expect(find.byType(MooverExtraTripCard, skipOffstage: false), findsOne);
  });

  testWidgets('ikon Lucide (gaya garis V2.1), tanpa Material Icons', (
    tester,
  ) async {
    Future<void> expectLucide(String screen) async {
      final icons = tester
          .widgetList<Icon>(find.byType(Icon, skipOffstage: false))
          .map((i) => i.icon!)
          .toList();
      expect(icons, isNotEmpty, reason: screen);
      for (final icon in icons) {
        expect(
          icon.fontPackage,
          'lucide_icons_flutter',
          reason: '$screen: ${icon.fontFamily} ${icon.codePoint}',
        );
      }
    }

    await tester.pumpWidget(app());
    // Gulir semua tab: isi ListView lazy terbangun.
    for (final label in tabs) {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(Scrollable).hitTestable().first,
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      await expectLucide(label);
    }
    final nav = tester.widget<MooverBottomNavigation>(
      find.byType(MooverBottomNavigation),
    );
    for (final item in nav.items) {
      expect(item.selectedIcon.fontFamily, isNot(item.icon.fontFamily));
    }

    await tester.pumpWidget(app(home: const LoginScreen()));
    await tester.pumpAndSettle();
    await expectLucide('Login');

    await tester.pumpWidget(
      app(
        home: Scaffold(
          body: Column(
            children: [
              const EmptyView(message: 'x'),
              ErrorView(message: 'y', onRetry: () {}),
            ],
          ),
        ),
      ),
    );
    // Ikon state view diganti maskot (2026-12-20): tanpa ikon sama sekali.
    expect(find.byType(Icon), findsNothing);
    expect(find.byType(MooverMascot), findsNWidgets(2));
  });

  testWidgets('semantik tab: tombol, label, status terpilih', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    for (final (i, label) in tabs.indexed) {
      expect(
        tester.getSemantics(tab(label)),
        isSemantics(
          label: label,
          isButton: true,
          hasTapAction: true,
          hasSelectedState: true,
          isSelected: i == 0,
          isInMutuallyExclusiveGroup: true,
        ),
        reason: label,
      );
    }
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(tab('Akun')),
      isSemantics(label: 'Akun', isSelected: true),
    );
    expect(
      tester.getSemantics(tab('Beranda')),
      isSemantics(label: 'Beranda', isSelected: false),
    );
    handle.dispose();
  });

  testWidgets('isi tab terlihat di balik navigasi mengambang (2026-11-29); '
      'isi terakhir tetap bisa digulir ke atas navigasi', (tester) async {
    await tester.pumpWidget(app());
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.extendBody, isTrue);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    // Daftar tab sampai bawah layar, bukan berhenti di atas navigasi.
    expect(
      tester.getRect(find.byType(ListView).hitTestable().first).bottom,
      screen.height,
    );
    final navTop = tester
        .getRect(
          find
              .descendant(
                of: find.byType(MooverBottomNavigation),
                matching: find.byType(Material),
              )
              .first,
        )
        .top;
    for (final label in tabs) {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(ListView).hitTestable().first,
        const Offset(0, -5000),
      );
      await tester.pumpAndSettle();
      final list = find.byType(ListView).hitTestable().first;
      final last = find.descendant(of: list, matching: find.byType(Text)).last;
      expect(
        tester.getRect(last).bottom,
        lessThanOrEqualTo(navTop),
        reason: label,
      );
    }
  });

  testWidgets('pindah tab langsung tanpa animasi (2026-12-03), posisi '
      'gulir terjaga', (tester) async {
    await tester.pumpWidget(app(reduceMotion: false));
    await tester.pump();
    // Tanpa transisi antara Main Menu dan isi tab (fade-through dihapus);
    // transisi rute di atas Main Menu bukan urusan tab.
    for (final t in [FadeTransition, ScaleTransition]) {
      expect(
        find.descendant(
          of: find.byType(MainMenuScreen),
          matching: find.ancestor(
            of: find.byType(IndexedStack),
            matching: find.byType(t),
          ),
        ),
        findsNothing,
        reason: '$t',
      );
    }
    // Gulir Beranda, pindah ke Trip: tampil di frame berikutnya.
    await tester.drag(
      find.byType(ListView).hitTestable().first,
      const Offset(0, -200),
    );
    await tester.pump(const Duration(seconds: 1)); // gulir berhenti
    final y = tester.getTopLeft(find.text('Jadwal hari ini')).dy;
    await tester.tap(tab('Trip'));
    await tester.pump();
    expect(selectedTab(tester), 1);
    // Satu frame setelah ketuk: isi Trip sudah utuh (tanpa pudar/skala).
    expect(find.text('Riwayat').hitTestable(), findsOneWidget);
    for (final o in tester.widgetList<Opacity>(
      find.ancestor(of: find.text('Riwayat'), matching: find.byType(Opacity)),
    )) {
      expect(o.opacity, 1);
    }
    // Kembali ke Beranda: posisi gulir tetap.
    await tester.tap(tab('Beranda'));
    await tester.pump();
    expect(tester.getTopLeft(find.text('Jadwal hari ini')).dy, y);
  });

  testWidgets('Jarak memuat rute: skeleton, bukan teks (D10, 2026-12-03)', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final route = Completer<RoadRoute?>();
    fetchRoute = (_) => route.future;
    tripStatus.value = {tripsToday[0].number: waitingFeedback};
    addTearDown(() => tripStatus.value = {});
    await tester.pumpWidget(app());
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Jarak'),
      200,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    final distanceTile = find.ancestor(
      of: find.text('Jarak'),
      matching: find.byType(MergeSemantics),
    );
    expect(
      find.descendant(of: distanceTile, matching: find.byType(SkeletonBox)),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(find.text('Jarak')),
      isSemantics(label: 'Jarak\nMemuat\nMenghitung rute…'),
    );
    expect(find.text('…'), findsNothing);
    route.complete((line: const <LatLng>[], meters: 12437.5, seconds: 1490));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: distanceTile, matching: find.byType(SkeletonBox)),
      findsNothing,
    );
    expect(find.text('12,4 km'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('tidak overflow di layar 320x568dp, teks 200%, semua tab', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(textScale: 2));
    for (final label in tabs) {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(ListView).hitTestable(),
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
    }
  });

  testWidgets('target sentuh ≥48dp dan kontrol berlabel', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    for (final label in tabs) {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
    handle.dispose();
  });

  test('sapaan menurut jam (V2.1: <11 pagi, <15 siang, <19 sore)', () {
    expect(
      {
        for (final h in [0, 10, 11, 14, 15, 18, 19, 23]) h: greeting(h),
      },
      {
        0: 'Selamat pagi',
        10: 'Selamat pagi',
        11: 'Selamat siang',
        14: 'Selamat siang',
        15: 'Selamat sore',
        18: 'Selamat sore',
        19: 'Selamat malam',
        23: 'Selamat malam',
      },
    );
  });

  test('format jam dan tanggal (D4)', () {
    expect(formatClock(DateTime(2026, 10, 9, 9, 5, 7)), '09.05.07');
    expect(formatClock(DateTime(2026, 10, 9, 23, 59, 59)), '23.59.59');
    expect(formatDate(DateTime(2026, 10, 9)), 'Jumat, 9 Okt 2026');
    expect(formatDate(DateTime(2026, 10, 11)), 'Minggu, 11 Okt 2026');
    expect(formatDate(DateTime(2027, 1, 4)), 'Senin, 4 Jan 2027');
  });

  testWidgets('simulasi clock-in: Beranda → S04 → status, Trip Available', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Clock-in'));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceScreen), findsOneWidget);

    await tester.tap(find.text('Simulasi tanpa kamera'));
    await tester.pump();
    await tester.ensureVisible(find.text('Kirim clock-in'));
    await tester.pump();
    await tester.tap(find.text('Kirim clock-in'));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(find.byType(AttendanceScreen), findsNothing);
    final at = clockIn.value!.at;
    final hhmm = formatClock(at).substring(0, 5);
    final agenda = find.byType(MooverAgendaCard);
    expect(
      find.descendant(of: agenda, matching: find.text('Clock-in $hhmm WIB')),
      findsOneWidget,
    );
    // Sudah clock-in: tombol tengah jadi Clock-out, pill cyan (2026-10-13).
    expect(find.byTooltip('Clock-in'), findsNothing);
    expect(find.byTooltip('Clock-out'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Clock-in $hhmm WIB')).style!.color,
      MooverColors.cyan,
    );
    // D10: simulasi, bukan berhasil.
    expect(find.textContaining('simulasi'), findsOneWidget);
    expect(find.textContaining('berhasil'), findsNothing);

    await tester.tap(tab('Trip'));
    await tester.pumpAndSettle();
    final badge = tester.widget<StatusBadge>(find.byType(StatusBadge).first);
    expect((badge.label, badge.tone), ('Available', StatusTone.ok));
    expect(find.text('Tambah trip baru'), findsOneWidget);
  });

  testWidgets('clock-in dibatalkan (Kembali): status tetap belum', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Clock-in'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(clockIn.value, isNull);
    expect(find.text('Belum clock-in hari ini.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('simulasi clock-out: kartu ringkasan, Time Log, Trip berhenti', (
    tester,
  ) async {
    clockIn.value = (at: DateTime(2030, 1, 2, 7, 5), photo: null, point: null);
    await tester.pumpWidget(app());
    final agenda = find.byType(MooverAgendaCard);
    await tester.tap(find.byTooltip('Clock-out'));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceScreen), findsOneWidget);
    expect(find.text('Clock-out'), findsOneWidget); // judul S04

    await tester.tap(find.text('Simulasi tanpa kamera'));
    await tester.pump();
    await tester.ensureVisible(find.text('Kirim clock-out'));
    await tester.pump();
    await tester.tap(find.text('Kirim clock-out'));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    final out = clockOut.value!.at;
    expect(clockIn.value!.at, DateTime(2030, 1, 2, 7, 5)); // tetap
    expect(agenda, findsNothing);
    expect(find.text('Anda sudah clock-out'), findsOneWidget);
    expect(find.text('07.05'), findsOneWidget);
    expect(find.text(formatHm(out)), findsOneWidget);
    final (status, _) = attendanceStatus((
      clockIn: clockIn.value!,
      clockOut: clockOut.value!,
    ));
    expect(find.widgetWithText(StatusBadge, status), findsOneWidget);
    // D10: simulasi, bukan berhasil.
    expect(
      find.text(
        'Clock-out ${formatHm(out)} WIB tercatat di simulasi '
        '(belum dikirim ke server).',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('berhasil'), findsNothing);

    // Total jam kerja hanya di kartu header, bukan di ringkasan (2026-11-29).
    await tester.scrollUntilVisible(
      find.text('Penumpang'),
      300,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Jam kerja'), findsNothing);
    expect(find.text('Trip selesai'), findsOneWidget);
    // Petak ganjil tetap setengah lebar.
    Finder tileOf(String t) =>
        find.ancestor(of: find.text(t), matching: find.byType(MergeSemantics));
    expect(
      tester.getSize(tileOf('Penumpang')).width,
      closeTo(tester.getSize(tileOf('Jarak')).width, 0.5),
    );
    await tester.scrollUntilVisible(
      find.text('Lihat time log'),
      -300,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat time log'));
    await tester.pumpAndSettle();
    expect(find.byType(TimeLogScreen), findsOneWidget);
    expect(find.byType(Card), findsWidgets);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    await tester.tap(tab('Trip'));
    await tester.pumpAndSettle();
    final badge = tester.widget<StatusBadge>(find.byType(StatusBadge).first);
    expect((badge.label, badge.tone), ('Tidak bertugas', StatusTone.neutral));
  });

  testWidgets('tombol Clock-in bulat di tengah navigasi (2026-11-29): '
      'menonjol, kontras, semua tab, nonaktif setelah clock-out', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    final nav = find.byType(MooverBottomNavigation);
    final button = find.byTooltip('Clock-in');
    final rect = tester.getRect(button);
    final bar = tester.getRect(
      find.descendant(of: nav, matching: find.byType(Material)).first,
    );
    // Bulat, di tengah, menonjol di atas bar.
    expect(rect.width, rect.height);
    expect(rect.width, greaterThanOrEqualTo(56));
    expect(rect.center.dx, closeTo(bar.center.dx, 0.5));
    expect(rect.top, lessThan(bar.top));
    // Label di slot tengah, sebaris dengan label tab.
    final label = find.descendant(of: nav, matching: find.text('Clock-in'));
    expect(
      tester.getCenter(label).dy,
      closeTo(tester.getCenter(tab('Beranda')).dy, 1),
    );
    expect(tester.getCenter(label).dx, closeTo(bar.center.dx, 0.5));
    expect(
      tester.getCenter(tab('Trip')).dx,
      lessThan(tester.getCenter(label).dx),
    );
    expect(
      tester.getCenter(tab('Reimburse')).dx,
      greaterThan(tester.getCenter(label).dx),
    );
    // Ikon putih di primary 7,59:1; TalkBack: satu tombol berlabel.
    final style = tester
        .widget<IconButton>(
          find.descendant(of: nav, matching: find.byType(IconButton)),
        )
        .style!;
    expect(
      contrast(
        style.foregroundColor!.resolve({})!,
        style.backgroundColor!.resolve({})!,
      ),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      tester.getSemantics(button),
      isSemantics(tooltip: 'Clock-in', isButton: true, hasTapAction: true),
    );

    // Tampil di semua tab; label tengah juga membuka S04.
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();

    // Setelah clock-out: nonaktif (sekali sehari, mengikuti Beranda).
    clockIn.value = (at: DateTime(2030, 1, 2, 7, 5), photo: null, point: null);
    clockOut.value = (
      at: DateTime(2030, 1, 2, 16, 30),
      photo: null,
      point: null,
    );
    await tester.pumpAndSettle();
    final done = tester.widget<IconButton>(
      find.descendant(of: nav, matching: find.byType(IconButton)),
    );
    expect(done.onPressed, isNull);
    await tester.tap(
      find.descendant(of: nav, matching: find.text('Clock-out')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceScreen), findsNothing);
    handle.dispose();
  });

  group('Ringkasan hari ini (2026-11-29)', () {
    setUp(() => tripStatus.value = {});
    tearDown(() => tripStatus.value = {});

    Future<void> showSummary(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Jam kerja'),
        300,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await tester.pumpAndSettle();
    }

    Finder tile(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byType(MergeSemantics),
    );
    String? semantics(WidgetTester tester, String title) =>
        tester.getSemantics(find.text(title)).label;

    testWidgets('awal: 0 trip, 0 km, belum clock-in; tanpa Reimburse '
        'terakhir (2026-11-29)', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(app());
      await showSummary(tester);
      expect(find.text('Ringkasan hari ini'), findsOneWidget);
      expect(
        semantics(tester, 'Trip selesai'),
        'Trip selesai\n0\ndari 2 trip hari ini',
      );
      expect(semantics(tester, 'Jarak'), 'Jarak\n0 km\nEstimasi rute jalan');
      expect(semantics(tester, 'Penumpang'), 'Penumpang\n0\ndiantar hari ini');
      expect(semantics(tester, 'Jam kerja'), 'Jam kerja\n–\nBelum clock-in');
      // Di atas Jadwal hari ini (pemilik project 2026-11-29).
      expect(
        tester.getTopLeft(find.text('Ringkasan hari ini')).dy,
        lessThan(tester.getTopLeft(find.text('Jadwal hari ini')).dy),
      );
      // Reimburse terakhir dihapus dari Beranda (konflik KAK §5.1.3).
      await tester.drag(
        find.byType(Scrollable).hitTestable().first,
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(find.text('Reimburse terakhir'), findsNothing);
      expect(find.byType(MooverReimburseItem), findsNothing);
      handle.dispose();
    });

    testWidgets('trip selesai: jumlah, penumpang, km rute jalan, jam kerja', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final calls = <int>[];
      fetchRoute = (p) async {
        calls.add(p.length);
        return (line: p, meters: 12437.5, seconds: 1490);
      };
      tripStatus.value = {
        tripsToday[0].number: waitingFeedback,
        tripsToday[1].number: waitingFeedback,
      };
      final inAt = DateTime.now().subtract(
        const Duration(hours: 2, minutes: 5),
      );
      clockIn.value = (at: inAt, photo: null, point: null);
      await tester.pumpWidget(app());
      await showSummary(tester);
      expect(
        semantics(tester, 'Trip selesai'),
        'Trip selesai\n2\ndari 2 trip hari ini',
      );
      expect(semantics(tester, 'Penumpang'), 'Penumpang\n3\ndiantar hari ini');
      // 2 × 12,4375 km; satu rute jalan per trip.
      expect(semantics(tester, 'Jarak'), 'Jarak\n24,9 km\nEstimasi rute jalan');
      expect(calls, [2, 2]);
      expect(
        semantics(tester, 'Jam kerja'),
        'Jam kerja\n2j 05m\nSejak clock-in ${formatHm(inAt)}',
      );
      // Rebuild (tab lain) tidak mengambil rute ulang.
      await tester.tap(tab('Trip'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Beranda'));
      await tester.pumpAndSettle();
      expect(calls, hasLength(2));
      handle.dispose();
    });

    testWidgets('offline: km "Belum tersedia", bukan angka kecil', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      tripStatus.value = {tripsToday[0].number: waitingFeedback};
      await tester.pumpWidget(app()); // fetchRoute → null (offline)
      await showSummary(tester);
      expect(
        semantics(tester, 'Trip selesai'),
        'Trip selesai\n1\ndari 2 trip hari ini',
      );
      expect(semantics(tester, 'Jarak'), 'Jarak\n–\nBelum tersedia (offline)');
      expect(find.textContaining('km'), findsNothing);
      handle.dispose();
    });

    testWidgets('bar Agenda = trip selesai / target 30 (dummy, 2026-11-29)', (
      tester,
    ) async {
      tripStatus.value = {
        tripsToday[0].number: waitingFeedback,
        tripsToday[1].number: canceled,
      };
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final agenda = find.byType(MooverAgendaCard);
      expect(
        find.descendant(of: agenda, matching: find.text('1/30 trip')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FractionallySizedBox>(
              find.descendant(
                of: agenda,
                matching: find.byType(FractionallySizedBox),
              ),
            )
            .widthFactor,
        closeTo(1 / 30, 1e-9),
      );
    });

    testWidgets('dibatalkan tidak dihitung selesai', (tester) async {
      final handle = tester.ensureSemantics();
      tripStatus.value = {tripsToday[0].number: canceled};
      await tester.pumpWidget(app());
      await showSummary(tester);
      expect(
        semantics(tester, 'Trip selesai'),
        'Trip selesai\n0\ndari 2 trip hari ini',
      );
      handle.dispose();
    });

    testWidgets('gaya kartu web: petak pertama gradien, ikon 3D miring '
        'dekoratif, kontras; 320dp teks 200%', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(app());
      await showSummary(tester);
      BoxDecoration box(String title) =>
          tester
                  .widget<Container>(
                    find
                        .descendant(
                          of: tile(title),
                          matching: find.byType(Container),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      final hi = box('Trip selesai').gradient! as LinearGradient;
      expect(hi.colors, [MooverColors.blue700, MooverColors.navy]);
      expect(box('Jarak').gradient, isNull);
      expect(box('Jarak').color, MooverColors.surface);

      Color color(String text) => tester
          .widget<Text>(
            find
                .descendant(
                  of: find.byType(MergeSemantics),
                  matching: find.text(text),
                )
                .first,
          )
          .style!
          .color!;
      // Teks di setiap stop gradien dan di petak putih ≥4,5.
      for (final stop in hi.colors) {
        for (final t in ['Trip selesai', '0', 'dari 2 trip hari ini']) {
          expect(
            contrast(color(t), stop),
            greaterThanOrEqualTo(4.5),
            reason: '$t / $stop',
          );
        }
      }
      for (final t in ['Jarak', '0 km', 'Estimasi rute jalan']) {
        expect(
          contrast(color(t), MooverColors.surface),
          greaterThanOrEqualTo(4.5),
          reason: t,
        );
      }
      // Ikon 3D: miring −8°, Lucide, di kanan angka; tidak dibaca.
      for (final t in ['Trip selesai', 'Jarak', 'Penumpang', 'Jam kerja']) {
        final rotate = find.descendant(
          of: tile(t),
          matching: find.byType(Transform),
        );
        expect(rotate, findsOneWidget, reason: t);
        // Miring −8° seperti web (rotate-[-8deg]).
        final m = tester.widget<Transform>(rotate).transform;
        expect(
          atan2(m.entry(1, 0), m.entry(0, 0)),
          closeTo(-8 * pi / 180, 1e-6),
        );
        final icon = tester.widget<Icon>(
          find.descendant(of: rotate, matching: find.byType(Icon)),
        );
        expect(icon.icon!.fontPackage, 'lucide_icons_flutter');
        expect(
          find.descendant(of: tile(t), matching: find.byType(ExcludeSemantics)),
          findsWidgets,
        );
      }
      expect(
        tester
            .getCenter(
              find.descendant(
                of: tile('Jarak'),
                matching: find.byType(Transform),
              ),
            )
            .dx,
        greaterThan(tester.getCenter(find.text('0 km')).dx),
      );
      // Ikon putih di petak biru (art-tile), navy di petak terang (inv).
      Color iconColor(String t) => tester
          .widget<Icon>(
            find.descendant(of: tile(t), matching: find.byType(Icon)),
          )
          .color!;
      expect(iconColor('Jarak'), MooverColors.surface);
      expect(iconColor('Trip selesai'), MooverColors.navy);
      handle.dispose();

      tester.view
        ..physicalSize = const Size(960, 1704)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(textScale: 2));
      await showSummary(tester);
      expect(tester.takeException(), isNull);
      // Sempit: satu kolom.
      expect(
        tester.getTopLeft(tile('Jarak')).dx,
        tester.getTopLeft(tile('Trip selesai')).dx,
      );
    });
  });

  testWidgets('Akun → Time Log membuka S05', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Time Log'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Time Log'));
    await tester.pumpAndSettle();
    expect(find.byType(TimeLogScreen), findsOneWidget);
    expect(find.text('Time Log belum tersedia.'), findsNothing);
  });

  testWidgets('Akun → Kendaraan membuka S19 dengan kendaraan driver', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Kendaraan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kendaraan'));
    await tester.pumpAndSettle();
    expect(find.byType(VehicleScreen), findsOneWidget);
    expect(find.text(vehicle.plate), findsOneWidget);
    expect(find.text('Kendaraan belum tersedia.'), findsNothing);
  });

  testWidgets('Akun → Bantuan & FAQ membuka S20 dengan FAQ', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Bantuan & FAQ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bantuan & FAQ'));
    await tester.pumpAndSettle();
    expect(find.byType(FaqScreen), findsOneWidget);
    expect(find.text(faqs.first.question), findsOneWidget);
    expect(find.text('Bantuan & FAQ belum tersedia.'), findsNothing);
  });

  testWidgets('Akun → Hubungi support membuka S21 dengan kontak', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Hubungi support'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hubungi support'));
    await tester.pumpAndSettle();
    expect(find.byType(SupportScreen), findsOneWidget);
    expect(find.text(supportContacts.first.value), findsOneWidget);
    expect(find.text('Hubungi support belum tersedia.'), findsNothing);
  });

  testWidgets('setelah login (2026-12-17): Beranda, Akun, Kendaraan, FAQ, '
      'support, profil memakai data API', (tester) async {
    final api = FakeApi();
    session = Session(http: api.call, store: MemoryStore().store);
    await tester.runAsync(() => session.login(fakePn, fakePassword));
    appData = AppData();
    addTearDown(() => appData = AppData());
    await tester.pumpWidget(app());
    // Main Menu memuat data sendiri saat dibuka (ada sesi).
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.runAsync(() => appData.load());
    await tester.pumpAndSettle();
    // Beranda: jam operasional + target dari /app/reference.
    expect(find.text('Jam operasional 08.00–17.00'), findsOneWidget);
    expect(find.text('0/2 trip'), findsOneWidget);
    expect(find.text('Driver Uji'), findsWidgets); // nama dari sesi

    // Data server berubah lalu dimuat ulang: layar ikut tanpa dibuka ulang.
    api.overrides['/app/reference'] = (_) =>
        (status: 200, body: {...fakeReferenceJson, 'daily_trip_target': 5});
    await tester.runAsync(() => appData.load());
    await tester.pump();
    expect(find.text('0/5 trip'), findsOneWidget);

    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();
    expect(find.text('B 1111 UJI'), findsOneWidget); // nopol dari API
    expect(find.text('PN $fakePn'), findsOneWidget);

    await tester.tap(find.text('Kendaraan').last);
    await tester.pumpAndSettle();
    expect(find.text('Mobil Uji Zenix'), findsOneWidget);
    expect(find.text('7 kursi'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Bantuan & FAQ').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bantuan & FAQ').last);
    await tester.pumpAndSettle();
    expect(find.byType(FaqScreen), findsOneWidget);
    expect(find.text('Pertanyaan uji?'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Hubungi support').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hubungi support').last);
    await tester.pumpAndSettle();
    expect(find.byType(SupportScreen), findsOneWidget);
    expect(
      find.text('Kontak support belum tersedia. Hubungi admin kantor.'),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();

    final card = find.text('PN $fakePn', skipOffstage: false);
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('081200000000'), findsOneWidget); // Nomor HP
    expect(find.text('Belum diisi'), findsOneWidget); // email kosong
  });

  testWidgets('Akun → kartu profil membuka S18 (email di sana)', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(tab('Akun'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PN $demoEmployeeId'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text(demoEmployeeId), findsOneWidget);
    expect(find.text(demoDriverEmail), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
  });
}
