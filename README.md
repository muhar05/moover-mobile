# Moover Driver

Aplikasi mobile driver Moover (Flutter) untuk PT. Siaga Abdi Utama: absensi,
trip, pelacakan lokasi, dan reimburse.

## Fitur

| Area | Isi |
|---|---|
| Login | Personal Number (PN) + kata sandi lewat API, sesi tersimpan (refresh otomatis) |
| Absensi | Clock-in/out dengan selfie (≤1 MB) dan lokasi GPS; riwayat di Time Log |
| Trip | Jadwal hari ini, riwayat, Start/End, tambah tujuan, tiba, lapor kendala, trip tambahan (Tipe A) |
| Peta | Rute jalan, mobil tampak atas yang bergerak, jalur ke titik jemput, estimasi terlambat |
| Lokasi | Dikirim tiap 5 menit saat trip berjalan, termasuk saat layar mati (foreground service) |
| Feedback | QR setelah End Trip, bisa ditampilkan ulang selama Menunggu Feedback |
| Reimburse | Ajukan / ajukan ulang dengan 1–5 foto nota, timeline, bukti transfer |
| Lainnya | Profil, kendaraan, FAQ, kontak support, banner offline, maskot di layar kosong/berhasil |

## Backend

Semua data dari API Moover (tag `mobile`, path `/app/...`). Kontrak:
`docs/openapi.yaml`; status per endpoint: `docs/API_MAPPING.md`.

Base URL bawaan: `https://moover-api.dinulfatahryan.my.id/api/v1` (staging).
Ganti saat build:

```bash
flutter run --dart-define=MOOVER_API=https://host-lain/api/v1
```

Akun uji diberikan oleh tim backend; jangan menulis kata sandi di repo.

## Menjalankan

Butuh Flutter 3.47.1 / Dart 3.13.1.

```bash
flutter pub get
flutter run
```

Sebelum commit, wajib lolos:

```bash
dart format lib test && flutter analyze && flutter test
```

Tes tidak memakai jaringan: server palsu di `test/fake_api.dart`.

## Build APK (Android)

```bash
flutter build apk --release --target-platform android-arm64
```

Hasil: `build/app/outputs/flutter-apk/app-release.apk`. Saat ini masih
ditandatangani kunci debug (bisa dipasang langsung, menimpa versi lama);
rilis Play Store butuh kunci rilis sendiri. iOS belum didukung.

## Uji di HP

- Izinkan lokasi "Saat aplikasi digunakan" (presisi) dan notifikasi.
- HP Xiaomi/Infinix: atur baterai Moover ke "Tanpa batasan" agar lokasi tetap
  terkirim saat layar mati.
- Pesan galat server menyertakan kode laporan (`request_id`) untuk dicocokkan
  backend dengan log server.

Panduan cek di HP: `docs/DEBUG.md`.

## Struktur

```
lib/
  main.dart
  ui/
    core/        tema, komponen (widgets/), maskot
    login/       sesi API, data profil/referensi
    main_menu/   Beranda, Trip, Reimburse, Akun
    attendance/  clock-in/out
    trip/        detail, trip berjalan, peta, pelacak GPS, riwayat
    reimburse/   form, detail, data
test/            mencerminkan lib/
docs/            kontrak API, pemetaan, panduan debug
```

Aturan kerja untuk agent/developer: `AGENTS.md`.
