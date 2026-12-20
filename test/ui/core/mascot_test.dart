import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/core/widgets/widgets.dart';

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
    // Dekoratif: pesan ada di teks layar, maskot tidak dibaca TalkBack.
    expect(tester.getSemantics(find.byType(MooverMascot)).label, isEmpty);
    handle.dispose();
  });

  testWidgets('bergerak berulang; reduced motion = diam', (tester) async {
    await tester.pumpWidget(_app(const MooverMascot(mood: MascotMood.happy)));
    final a = _anim(tester).value;
    await tester.pump(const Duration(milliseconds: 600));
    expect(_anim(tester).value, isNot(a));
    await tester.pump(MooverMascot.period * 3); // berulang, tidak berhenti
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(
      _app(const MooverMascot(mood: MascotMood.happy), reduce: true),
    );
    final still = _anim(tester).value;
    await tester.pump(const Duration(milliseconds: 600));
    expect(_anim(tester).value, still);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
