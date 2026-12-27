import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/core/themes/theme.dart';
import 'package:moover/ui/core/widgets/widgets.dart';

import 'design_system_test.dart' show contrast;

Widget _app(Widget child, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Center(child: child),
  ),
);

Animation<double> _anim(WidgetTester tester) =>
    (tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(MooverMascot),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as MascotPainter)
        .t;

void main() {
  testWidgets('semua ekspresi tergambar, ukuran sesuai, tanpa semantik', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final mood in MascotMood.values) {
      await tester.pumpWidget(_app(MooverMascot(mood: mood, size: 90)));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: mood.name);
      expect(
        tester.getSize(find.byType(MooverMascot)),
        const Size(90, 90 * MooverMascot.aspect),
      );
    }
    expect(tester.getSemantics(find.byType(MooverMascot)).label, isEmpty);
    handle.dispose();
  });

  testWidgets('bergerak beberapa putaran lalu berhenti (hemat baterai); '
      'memuat terus bergerak; reduced motion = diam', (tester) async {
    await tester.pumpWidget(_app(const MooverMascot(mood: MascotMood.happy)));
    final a = _anim(tester).value;
    await tester.pump(const Duration(milliseconds: 600));
    expect(_anim(tester).value, isNot(a));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(MooverMascot.period * (MooverMascot.cycles + 1));
    expect(tester.hasRunningAnimations, isFalse, reason: 'berhenti');

    await tester.pumpWidget(_app(const MooverMascot(mood: MascotMood.loading)));
    await tester.pump(MooverMascot.period * (MooverMascot.cycles + 2));
    expect(tester.hasRunningAnimations, isTrue, reason: 'memuat');

    await tester.pumpWidget(
      _app(const MooverMascot(mood: MascotMood.happy), reduce: true),
    );
    final still = _anim(tester).value;
    await tester.pump(const Duration(milliseconds: 600));
    expect(_anim(tester).value, still);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('showSuccess (2026-12-24): maskot Berhasil, judul diumumkan, '
      'Oke terlihat dan menutup (320dp, teks 200%)', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: mooverTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSuccess(
              context,
              title: 'Clock-in berhasil',
              message: 'Clock-in 07.31 WIB tercatat.',
            ),
            child: const Text('buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      tester.widget<MooverMascot>(find.byType(MooverMascot)).mood,
      MascotMood.success,
    );
    expect(
      tester.getSemantics(find.text('Clock-in berhasil')),
      isSemantics(
        label: 'Clock-in berhasil',
        isHeader: true,
        isLiveRegion: true,
      ),
    );
    expect(find.text('Clock-in 07.31 WIB tercatat.'), findsOneWidget);
    expect(
      contrast(MooverColors.textMuted, MooverColors.surface),
      greaterThanOrEqualTo(4.5),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    expect(tester.takeException(), isNull);
    expect(find.text('Oke').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Oke'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(MooverMascot), findsNothing);
    handle.dispose();
  });
}
