# Pemetaan API Backend → App Driver

Sumber: `docs/openapi.yaml` (Moover API v0.8, tag `mobile`), server `https://moover-api.dinulfatahryan.my.id/api/v1`. Diuji langsung 2026-12-08 dengan akun driver uji (endpoint baca saja).

Pemilik project 2026-12-08: dipasang **bertahap**, mulai dari login. Endpoint lain masih memakai data dummy sampai dipetakan dan disetujui.

## Status

| Area | Endpoint | Status di app |
|---|---|---|
| Login | `POST /app/auth/login` | **Terpasang** (`lib/ui/login/session.dart`) |
| Refresh token | `POST /app/auth/refresh` | **Terpasang** (otomatis saat kedaluwarsa / 401) |
| Logout | `POST /app/auth/logout` | **Terpasang** |
| Sesi tersimpan | — | **Terpasang** (`flutter_secure_storage`, dipulihkan di Splash) |
| Profil | `GET /app/me` | **Terpasang** (2026-12-17): nama/PN/email dari sesi, nomor HP di S18 |
| Kendaraan | `GET /app/me/vehicle` | **Terpasang** (2026-12-17): S19, kartu Akun, info S08; 404 = "Tanpa kendaraan"; foto masih placeholder |
| Ringkasan Beranda | `GET /app/me/summary/today` | dummy |
| Referensi | `GET /app/reference` | **Terpasang** (2026-12-17): jam operasional (Beranda, S04), target trip harian, alasan batal (S07), kategori laporan (S08). Kategori reimburse: form S15 (2026-12-24) |
| Absensi | `/app/attendance/*` | **Terpasang** (2026-12-24): status hari ini + riwayat (Time Log); clock-in/out multipart (selfie ≤1 MB, lokasi GPS opsional). Waktu = jam server, "berhasil" setelah 201. Lengkap/Tidak Lengkap memakai jam tutup `/app/reference` |
| Trip | `/app/trips/*` | **Terpasang** (2026-12-24): jadwal hari ini, riwayat, start, cancel, tambah tujuan, tiba, end, lapor kendala, trip Tipe A. Trip `on_trip` di server dipulihkan saat app dibuka. Tanpa sesi (tes): data contoh + SQLite. Fase jemput mengikuti pola backend: tombol "Penumpang dijemput" hanya di HP, penumpang tidak hadir = lapor kendala "Masalah dengan penumpang". Riwayat semua halaman (100/halaman, maks. 2.000) |
| Posisi GPS | `POST /app/trips/{number}/positions` | **Terpasang** (2026-12-24): dikirim tiap 5 mnt, gagal = antre di memori. GPS dibaca tiap 3 dtk hanya saat layar trip tampil, selebihnya tiap 5 mnt (2026-12-17) |
| Peta | `/app/geo/search`, `/app/geo/reverse`, `/app/geo/route` | **Terpasang** (2026-12-17); app tidak lagi memanggil Nominatim/OSRM publik |
| Reimburse | `/app/reimbursements/*` | **Terpasang** (2026-12-24): daftar (semua halaman), detail saat dibuka (timeline, nota, transfer), ajukan + ajukan ulang (multipart, 1–5 foto nota ≤1 MB, field `receipt_photo` berulang; ajukan ulang tanpa foto baru = nota lama). Kategori dari `/app/reference` (CAT-*). Ringkasan dihitung di HP dari daftar (`/summary` belum dipakai). Bukti transfer (diunggah Finance di web): gambar tampil di detail, PDF dibuka lewat app HP |
| Bantuan | `GET /app/support` | **Terpasang** (2026-12-17): FAQ S20; kontak S21 (kosong = "Kontak support belum tersedia") |

## Login

| Layar | API | Catatan |
|---|---|---|
| Personal Number (PN) | `employee_id` | label mengikuti server (pemilik project 2026-12-08); di-trim |
| Kata sandi | `password` | tidak pernah disimpan atau dicatat |
| Respons `access_token` | header `Authorization: Bearer` | 12 jam |
| `refresh_token` | `/app/auth/refresh` | 30 hari, sekali pakai (rotasi) |
| `driver.name/employee_id/email` | Beranda, kartu Akun, S18 | email bisa kosong → "Belum diisi" |
| `driver.role` ≠ `driver` | ditolak di app | pemilik project 2026-12-08; token langsung di-logout |

| Error server | Tampilan |
|---|---|
| 422 `VALIDATION` + `field_errors` | pesan di bawah isian |
| 401 `INVALID_CREDENTIALS` | pesan server di bawah form |
| 403 `NO_APP_ACCESS` / 429 | pesan server |
| tidak terhubung / timeout 20 dtk | "Tidak dapat terhubung. Periksa koneksi internet." |

## Peta

| Fungsi app | API | Catatan |
|---|---|---|
| `searchPlaces` (search bar S11/S09) | `GET /app/geo/search?q=` | server minta 3–120 karakter; app menolak < 3 huruf tanpa memanggil server; maks. 8 hasil; cache 24 jam di server |
| `reverseGeocode` (Pilih titik ini) | `GET /app/geo/reverse?lat&lng` | 404 → app memakai "Titik lat, lng" |
| `fetchRoute` (peta S07/S08/S11, jarak Beranda) | `POST /app/geo/route {points}` | 2–25 titik (app memotong ke 25); 404/503 → garis lurus |

Semua memakai token sesi (`Session.authed`, refresh otomatis saat 401). Tile peta tetap dari OpenStreetMap (cache bawaan flutter_map).

**Cache rute di app (2026-12-17):** rute disimpan di memori per urutan titik (maks. 50, yang paling lama tidak dibuka dibuang). Buka ulang peta trip yang sama atau hitung jarak Beranda tidak memanggil server lagi; permintaan bersamaan dipakai bersama; gagal/null tidak disimpan. Dikosongkan saat logout. Hilang saat app ditutup.

## Profil, kendaraan, referensi, bantuan (`lib/ui/login/app_data.dart`)

Dimuat sekali saat Main Menu dibuka dengan sesi (login atau sesi pulih), keempatnya paralel; satu gagal tidak menggagalkan lainnya. Gagal/offline/belum dimuat = nilai demo agar layar tetap jalan. Dikosongkan saat logout. Beranda dan tab Akun memperbarui diri saat data tiba.

Belum ikut server: status Lengkap/Tidak Lengkap Time Log masih memakai batas 16.30 (bersama data absensi dummy, dipindah saat `/app/attendance` dipasang).

## Perbedaan data server vs dummy (untuk tahap berikutnya)

- Kategori reimburse dari server: kode `CAT-*`, 6 kategori (dummy: 4 tetap).
- Jam operasional 08:00–17:00 (dummy: 07.30–16.30, KAK); target trip harian 2 (dummy: 30).
- ID reimburse teks `RMB-xxxxx` (dummy: angka).
- Kontak support kosong; email driver kosong.
- Foto nota/bukti transfer data uji berupa path mock `/mock-images/*.svg`.
