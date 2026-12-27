import 'package:flutter/material.dart';

abstract final class MooverColors {
  static const navy = Color(0xFF06275C);
  static const blue700 = Color(0xFF0550AE);
  static const blue500 = Color(0xFF0A84D8);
  static const cyan = Color(0xFF08DCF3);
  static const cyanTint = Color(0xFFDDF8FD);
  static const blueTint = Color(0xFFE8F1FD);
  static const sky = Color(0xFFBFD3F5);
  static const amber = Color(0xFFFFD27A);

  static const primary = blue700;
  static const text = Color(0xFF0B1730);
  static const textMuted = Color(0xFF56627A);
  static const background = Color(0xFFF3F6FB);
  static const surface = Color(0xFFFFFFFF);
  static const hairline = Color(0xFFE2E8F2);
}

enum StatusTone {
  ok(Color(0xFF187A48), Color(0xFFE4F5EC)),
  warn(Color(0xFF8A4B00), Color(0xFFFFF0D6)),
  err(Color(0xFFB3261E), Color(0xFFFCE8E6)),
  info(MooverColors.blue700, MooverColors.blueTint),
  live(Color(0xFF04607A), MooverColors.cyanTint),
  indigo(Color(0xFF4F46E5), Color(0xFFECEBFD)),
  neutral(MooverColors.textMuted, Color(0xFFEEF2F8));

  const StatusTone(this.foreground, this.background);
  final Color foreground;
  final Color background;
}

abstract final class MooverSpace {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0;
  static const screen = 20.0;
}

abstract final class MooverRadius {
  static const sm = 12.0, input = 14.0, md = 16.0, card = 20.0, lg = 24.0;
}

const mooverFontFamily = 'PlusJakartaSans';

const tabularFigures = [FontFeature.tabularFigures()];

ThemeData mooverTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: MooverColors.primary).copyWith(
    primary: MooverColors.primary,
    onPrimary: MooverColors.surface,
    primaryContainer: MooverColors.blueTint,
    onPrimaryContainer: MooverColors.primary,
    secondary: MooverColors.navy,
    onSecondary: MooverColors.surface,
    secondaryContainer: MooverColors.blueTint,
    onSecondaryContainer: MooverColors.primary,
    surface: MooverColors.surface,
    surfaceContainer: MooverColors.background,
    onSurface: MooverColors.text,
    onSurfaceVariant: MooverColors.textMuted,
    outline: MooverColors.textMuted,
    outlineVariant: MooverColors.hairline,
    error: StatusTone.err.foreground,
  );
  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(MooverRadius.md)),
  );
  const buttonSize = Size(64, 56);
  // fontFamily wajib: textStyle tombol mengganti gaya tema (jadi Roboto).
  const buttonLabel = TextStyle(
    fontFamily: mooverFontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w800,
  );
  OutlineInputBorder inputBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(MooverRadius.input),
    borderSide: BorderSide(color: color, width: 1.5),
  );

  return ThemeData(
    colorScheme: scheme,
    fontFamily: mooverFontFamily,
    textTheme: const TextTheme(
      headlineMedium: TextStyle(fontWeight: FontWeight.w700),
      titleLarge: TextStyle(fontWeight: FontWeight.w700),
      titleMedium: TextStyle(fontWeight: FontWeight.w700),
      titleSmall: TextStyle(fontWeight: FontWeight.w700),
    ),
    scaffoldBackgroundColor: MooverColors.background,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    cardTheme: const CardThemeData(
      elevation: 0,
      color: MooverColors.surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(MooverRadius.card)),
        side: BorderSide(color: MooverColors.hairline),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: MooverColors.background,
      scrolledUnderElevation: 0,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: MooverColors.surface),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        shape: buttonShape,
        textStyle: buttonLabel,
        disabledBackgroundColor: MooverColors.hairline,
        disabledForegroundColor: MooverColors.textMuted,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        shape: buttonShape,
        textStyle: buttonLabel.copyWith(fontSize: 15),
        side: const BorderSide(color: MooverColors.textMuted, width: 1.5),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MooverColors.surface,
      enabledBorder: inputBorder(MooverColors.textMuted),
      focusedBorder: inputBorder(MooverColors.primary),
      errorBorder: inputBorder(StatusTone.err.foreground),
      focusedErrorBorder: inputBorder(StatusTone.err.foreground),
      errorStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: StatusTone.err.foreground,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: MooverColors.surface,
        foregroundColor: MooverColors.text,
        selectedBackgroundColor: MooverColors.primary,
        selectedForegroundColor: MooverColors.surface,
        side: const BorderSide(color: MooverColors.textMuted),
      ),
    ),
  );
}
