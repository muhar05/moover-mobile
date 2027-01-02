import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:moover/ui/core/widgets/widgets.dart';
import 'package:moover/ui/login/session.dart';
import 'package:moover/ui/main_menu/main_menu_screen.dart';
import 'package:moover/ui/onboarding/onboarding_screen.dart';
import 'package:moover/ui/trip/trip_tracker.dart' show openLocationAppSettings;

import '../../fake_api.dart';
import '../core/design_system_test.dart' show contrast;

Widget app(Widget home, {double textScale = 1}) => MaterialApp(
  theme: mooverTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      disableAnimations: true,
      textScaler: TextScaler.linear(textScale),
    ),
    child: child!,
  ),
  home: home,
);

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late MemoryStore seen;

  setUp(() async {
    seen = MemoryStore();
    onboardingStore = seen.store;
    session = Session(http: FakeApi().call, store: MemoryStore().store);
    await session.login(fakePn, fakePassword);
  });

  final screen = find.byType(OnboardingScreen);

  testWidgets('login pertama: 4 halaman bermaskot, lalu tidak muncul lagi', (
    tester,
  ) async {
    await tester.pumpWidget(app(const MainMenuScreen()));
    await settle(tester);
    expect(screen, findsOneWidget);
    expect(find.text('Halo, Driver Uji!'), findsOneWidget);
    for (final (i, mood) in [
      MascotMood.happy,
      MascotMood.success,
      MascotMood.loading,
      MascotMood.alert,
    ].indexed) {
      expect(find.bySemanticsLabel('Halaman ${i + 1} dari 4'), findsOneWidget);
      expect(tester.widget<MooverMascot>(find.byType(MooverMascot)).mood, mood);
      await tester.tap(find.text(i == 3 ? 'Mulai pakai Moover' : 'Lanjut'));
      await settle(tester);
    }
    expect(screen, findsNothing);
    expect(seen.value, isNotNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(const MainMenuScreen()));
    await settle(tester);
    expect(screen, findsNothing);
  });

  testWidgets('Lewati = sudah dilihat; dibuka lagi dari Akun', (tester) async {
    await tester.pumpWidget(app(const MainMenuScreen()));
    await settle(tester);
    await tester.tap(find.text('Lewati'));
    await settle(tester);
    expect(screen, findsNothing);
    expect(seen.value, isNotNull);
    await tester.tap(find.byTooltip('Akun'));
    await settle(tester);
    await tester.ensureVisible(find.text('Panduan aplikasi'));
    await tester.pump();
    await tester.tap(find.text('Panduan aplikasi'));
    await settle(tester);
    expect(screen, findsOneWidget);
  });

  testWidgets('tanpa sesi: tidak muncul', (tester) async {
    await tester.runAsync(session.logout);
    await tester.pumpWidget(app(const MainMenuScreen()));
    await settle(tester);
    expect(screen, findsNothing);
  });

  testWidgets('320dp teks 200%: semua halaman tanpa overflow; geser jalan; '
      'tombol pengaturan; tap target & label', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    var opened = 0;
    final original = openLocationAppSettings;
    openLocationAppSettings = () async {
      opened++;
      return true;
    };
    addTearDown(() => openLocationAppSettings = original);
    await tester.pumpWidget(app(const OnboardingScreen(), textScale: 2));
    for (var i = 0; i < 4; i++) {
      expect(tester.takeException(), isNull, reason: 'halaman ${i + 1}');
      expect(find.bySemanticsLabel('Halaman ${i + 1} dari 4'), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      if (i < 3) {
        await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
        await tester.pumpAndSettle();
      }
    }
    expect(find.text('Lewati').hitTestable(), findsNothing);
    final settings = find.text('Buka pengaturan aplikasi');
    await tester.ensureVisible(settings);
    await tester.pumpAndSettle();
    await tester.tap(settings);
    expect(opened, 1);
    for (final c in [MooverColors.primary, MooverColors.textMuted]) {
      expect(contrast(c, MooverColors.surface), greaterThanOrEqualTo(3));
    }
    handle.dispose();
  });
}
