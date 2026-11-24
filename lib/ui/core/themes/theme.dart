import 'package:flutter/material.dart';

// Token desain. Pemilik project 2026-10-10: V2.1 menggantikan D1 (#074A97)
// dan D5 (#6B7280); DESIGN.md belum diperbarui. Rasio kontras = WCAG,
// diuji di test/ui/core/design_system_test.dart.

abstract final class MooverColors {
  static const navy = Color(0xFF06275C); // header, permukaan gelap
  static const blue700 = Color(0xFF0550AE); // aksi utama, tautan
  // Nonteks saja: 3,96:1 di putih, 3,65:1 di latar.
  static const blue500 = Color(0xFF0A84D8);
  // Hanya di atas navy: 1,67:1 di putih; label navy di atasnya 8,63:1.
  static const cyan = Color(0xFF08DCF3);
  static const cyanTint = Color(0xFFDDF8FD); // chip "sedang trip"
  static const blueTint = Color(0xFFE8F1FD); // tile ikon, elemen terpilih
  // Teks sekunder di atas navy: 9,54:1 (5,01:1 di blue700).
  static const sky = Color(0xFFBFD3F5);
  // Pill "belum clock-in" hanya di navy (10,16:1) / blue700 (5,4:1).
  static const amber = Color(0xFFFFD27A);

  static const primary = blue700; // putih di atasnya 7,59:1
  static const text = Color(0xFF0B1730); // Ink; 16,4:1 di latar
  static const textMuted = Color(
    0xFF56627A,
  ); // Slate; 5,66:1 latar, 6,13:1 putih
  static const background = Color(0xFFF3F6FB); // Ground
  static const surface = Color(0xFFFFFFFF);
  // Line: dekoratif (divider, tepi kartu), tidak wajib 3:1.
  static const hairline = Color(0xFFE2E8F2);
}

/// Tone status. Disetujui (prinsip) D6; nilai V2.1 (2026-10-10), semua
/// ≥4,5:1. ok #1A7F4B → #187A48 (4,44 → 4,74:1); indigo dari palet lama.
enum StatusTone {
  ok(Color(0xFF187A48), Color(0xFFE4F5EC)),
  warn(Color(0xFF8A4B00), Color(0xFFFFF0D6)),
  err(Color(0xFFB3261E), Color(0xFFFCE8E6)),
  info(MooverColors.blue700, MooverColors.blueTint),
  // V2: trip yang sedang berjalan; badge memakai titik cyan.
  live(Color(0xFF04607A), MooverColors.cyanTint),
  indigo(Color(0xFF4F46E5), Color(0xFFECEBFD)),
  neutral(MooverColors.textMuted, Color(0xFFEEF2F8));

  const StatusTone(this.foreground, this.background);
  final Color foreground;
  final Color background;
}

// Usulan aktif (audit 2026-10-10), belum di DESIGN.md (§4.3). Kelipatan 4;
// 6, 10, 18, 28 sengaja dipakai di tempat untuk komposisi optik.
abstract final class MooverSpace {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0;
  // Padding horizontal layar; Landing/Login (24) menyusul.
  static const screen = 20.0;
}

// Usulan aktif, belum di DESIGN.md. card 20 tetap; lg: bar navigasi.
abstract final class MooverRadius {
  static const sm = 12.0, input = 14.0, md = 16.0, card = 20.0, lg = 24.0;
}

// Disetujui (D2): font dibundel sebagai aset.
const mooverFontFamily = 'PlusJakartaSans';

// Disetujui (D2): angka jam, timer, dan nominal memakai tabular figures.
const tabularFigures = [FontFeature.tabularFigures()];

ThemeData mooverTheme() {
  final scheme =
      ColorScheme.fromSeed(
        // Seed = primary (UD3); tanpa dark mode di v1 (UD3).
        seedColor: MooverColors.primary,
      ).copyWith(
        primary: MooverColors.primary,
        onPrimary: MooverColors.surface,
        // Tint biru V2: teks blue700 di atasnya 6,67:1.
        primaryContainer: MooverColors.blueTint,
        onPrimaryContainer: MooverColors.primary,
        // Navy: putih 14,5:1.
        secondary: MooverColors.navy,
        onSecondary: MooverColors.surface,
        // Elemen terpilih (indikator M3 bawaan): blue700 di blueTint 6,67:1.
        secondaryContainer: MooverColors.blueTint,
        onSecondaryContainer: MooverColors.primary,
        surface: MooverColors.surface,
        surfaceContainer: MooverColors.background,
        onSurface: MooverColors.text,
        onSurfaceVariant: MooverColors.textMuted,
        // Penyimpangan V2.1 (D9): tepi input 1,38:1 dan tombol sekunder
        // 1,46:1 gagal 3:1; batas kontrol pakai Slate (6,13:1).
        outline: MooverColors.textMuted,
        outlineVariant: MooverColors.hairline, // warna bawaan Divider
        // V2.1 danger: 6,03:1 di latar, 6,54:1 di surface.
        error: StatusTone.err.foreground,
      );
  // V2.1: tombol 56, radius 16, label 16/800 (disetujui 2026-10-10).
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
    // Usulan aktif: judul w700; ukuran M3. headlineSmall = judul dialog.
    textTheme: const TextTheme(
      headlineMedium: TextStyle(fontWeight: FontWeight.w700),
      titleLarge: TextStyle(fontWeight: FontWeight.w700),
      titleMedium: TextStyle(fontWeight: FontWeight.w700),
      titleSmall: TextStyle(fontWeight: FontWeight.w700),
    ),
    scaffoldBackgroundColor: MooverColors.background,
    // Disetujui (D9): target sentuh ≥48dp. Belum diuji di perangkat.
    materialTapTargetSize: MaterialTapTargetSize.padded,
    // Usulan aktif (UD3): kartu flat bertepi hairline, radius 20.
    cardTheme: const CardThemeData(
      elevation: 0,
      color: MooverColors.surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(MooverRadius.card)),
        side: BorderSide(color: MooverColors.hairline),
      ),
    ),
    // Sementara: app bar Belum ditentukan; sama latar, tanpa tint.
    appBarTheme: const AppBarTheme(
      backgroundColor: MooverColors.background,
      scrolledUnderElevation: 0,
    ),
    // Dialog putih polos, bukan tint M3: teks dan tombol diuji di atas surface.
    dialogTheme: const DialogThemeData(backgroundColor: MooverColors.surface),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        shape: buttonShape,
        textStyle: buttonLabel,
        // V2.1 disabled: Slate di atas Line 4,98:1.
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
    // ponytail: ring fokus V2.1 belum ada; tambah setelah Login ditinjau.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MooverColors.surface,
      enabledBorder: inputBorder(MooverColors.textMuted),
      focusedBorder: inputBorder(MooverColors.primary),
      errorBorder: inputBorder(StatusTone.err.foreground),
      focusedErrorBorder: inputBorder(StatusTone.err.foreground),
      // Pesan galat seperti Login V2.1: 12/w600 err (6,54:1 di surface).
      errorStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: StatusTone.err.foreground,
      ),
    ),
    // Segmen terpilih primary + teks putih (7,59:1); tepi outline (6,13:1).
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
