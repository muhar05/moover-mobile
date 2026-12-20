import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:moover/ui/core/widgets/widgets.dart';

import 'design_system_test.dart' show contrast;

// Banner offline (pemilik project 2026-12-20): muncul di atas semua layar
// saat tidak ada jaringan, hilang saat tersambung lagi.

const msg = 'Tidak ada koneksi internet';

void main() {
  late StreamController<List<ConnectivityResult>> net;
  late List<ConnectivityResult> now;
  late List<String> said;

  setUp(() {
    said = [];
    MooverOfflineBanner.announce = (_, m) => said.add(m);
    net = StreamController.broadcast();
    now = [ConnectivityResult.wifi];
    connection = Connection(changes: () => net.stream, check: () async => now)
      ..start();
  });
  tearDown(() async {
    connection.dispose();
    await net.close();
  });

  Widget app({double textScale = 1, double top = 24}) => MaterialApp(
    theme: mooverTheme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        padding: EdgeInsets.only(top: top),
        disableAnimations: true,
      ),
      child: MooverOfflineBanner(child: child!),
    ),
    home: Scaffold(
      body: Builder(builder: (c) => Text('isi ${MediaQuery.paddingOf(c).top}')),
    ),
  );

  testWidgets('online: tanpa banner; layar tetap pakai padding status bar', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text(msg), findsNothing);
    expect(find.text('isi 24.0'), findsOneWidget);
  });

  testWidgets('Wi-Fi & data mati → banner; tersambung lagi → hilang', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    net.add([ConnectivityResult.none]);
    await tester.pump();
    expect(find.text(msg), findsOneWidget);
    // Banner memakai ruang status bar: isi tidak menambah padding atas.
    expect(find.text('isi 0.0'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(msg)).dy,
      greaterThanOrEqualTo(24),
      reason: 'di bawah status bar',
    );
    // TalkBack diberi tahu saat status berubah (banner di luar Navigator
    // tidak masuk pohon semantik).
    expect(said, [msg]);
    expect(
      contrast(MooverColors.surface, MooverOfflineBanner.background),
      greaterThanOrEqualTo(4.5),
    );
    net.add([ConnectivityResult.mobile]);
    await tester.pump();
    await tester.pump();
    expect(find.text(msg), findsNothing);
    expect(said, [msg, 'Koneksi internet tersambung kembali']);
    // Status sama berulang: tidak diumumkan lagi.
    net.add([ConnectivityResult.wifi]);
    await tester.pump();
    expect(said, hasLength(2));
  });

  testWidgets('dibuka saat sudah offline: banner langsung tampil', (
    tester,
  ) async {
    connection.dispose();
    now = [ConnectivityResult.none];
    connection = Connection(changes: () => net.stream, check: () async => now)
      ..start();
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text(msg), findsOneWidget);
  });

  testWidgets('kembali dari latar: status dicek ulang (Android 8+)', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    now = [ConnectivityResult.none]; // berubah saat app di latar
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(find.text(msg), findsOneWidget);
  });

  testWidgets('VPN / jaringan lain = online', (tester) async {
    await tester.pumpWidget(app());
    net.add([ConnectivityResult.vpn]);
    await tester.pump();
    expect(find.text(msg), findsNothing);
  });

  testWidgets('320 dp, teks 200%: tanpa overflow', (tester) async {
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(textScale: 2));
    net.add([ConnectivityResult.none]);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text(msg), findsOneWidget);
  });
}
