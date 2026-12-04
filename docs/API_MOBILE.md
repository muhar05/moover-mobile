# API Mobile Driver — Ringkasan untuk Backend

Status: **USULAN** dari tim mobile (2026-12-03). **Belum ada endpoint yang Terverifikasi** (`../moover-mobile-planning/API_CONTRACT.md`). Path, nama field, dan enum boleh diubah backend; mobile akan menyesuaikan.

Kontrak lengkap (skema, contoh request/response, kode error): **[`openapi.json`](openapi.json)** (OpenAPI 3.1). Buka dengan Swagger Editor, Postman (Import), atau Insomnia.

Semua contoh di `openapi.json` diambil dari data dummy app dan dicek otomatis oleh `test/openapi_test.dart`: bila dummy berubah dan kontrak tidak, tes gagal. Semua data fiktif.

## Konvensi

| Hal | Usulan |
|---|---|
| Base URL | `http://localhost:8080/api/v1` (dari `.env` web, Belum terverifikasi) |
| Auth | `Authorization: Bearer <access_token>`; jenis token Perlu konfirmasi |
| Waktu | ISO 8601 + offset `+07:00`; UI menampilkan WIB |
| Tanggal | `YYYY-MM-DD` |
| Nominal | integer Rupiah |
| Koordinat | `{ "lat": -6.1865, "lng": 106.834 }` |
| Berkas | `multipart/form-data` (atau presigned URL ke RustFS S3: Q-T1) |
| Sukses | objek langsung, tanpa pembungkus `data` |
| Daftar | `{ items, page, page_size, total }`, page mulai 1, default 20 |
| Error | `{ status, code, message, field_errors[] }`; `field_errors` wajib untuk 422 (validasi per field S11, S15) |

## Endpoint

| Method | Path | Layar | Catatan |
|---|---|---|---|
| POST | `/auth/login` | S02 | respons memuat profil driver |
| POST | `/auth/refresh` | — | |
| POST | `/auth/logout` | Akun | |
| GET | `/me` | S17–S18 | hanya baca |
| GET | `/me/vehicle` | S19 | `capacity` integer; app menampilkan "N kursi" |
| GET | `/me/summary/today` | Beranda | trip selesai/total/target, penumpang, estimasi jarak, jam kerja |
| GET | `/reference` | S07, S08, S15 | jam operasional, target trip harian, alasan batal, kategori laporan, kategori reimburse |
| GET | `/support` | S20–S21 | FAQ + kontak (`whatsapp`/`email`/`phone`) |
| GET | `/attendance/today` | Beranda | status clock-in/out hari ini |
| POST | `/attendance/clock-in` | S04 | multipart: selfie + waktu (+ lokasi, GPS belum ada) |
| POST | `/attendance/clock-out` | S04 | sama |
| GET | `/attendance` | S05 | filter `status`, `from`, `to` |
| GET | `/trips/today` | Beranda (S06) | jadwal + trip Tipe A hari ini |
| GET | `/trips` | Trip, S12 | `q`, `status`, `from`, `to`, paging |
| POST | `/trips` | S11 | Add New Trip Tipe A, hanya setelah clock-in |
| GET | `/trips/{number}` | S07, S13 | detail + stops + feedback + laporan |
| POST | `/trips/{number}/start` | S07 | `scheduled` → `on_trip` |
| POST | `/trips/{number}/cancel` | S07 | `reason` dari `/reference` |
| POST | `/trips/{number}/stops` | S09 | tambah tujuan saat `on_trip` |
| POST | `/trips/{number}/stops/{seq}/arrive` | S08 | tiba berurutan |
| POST | `/trips/{number}/end` | S08 → S10 | `on_trip` → `waiting_feedback` + `feedback_qr` |
| POST | `/trips/{number}/reports` | S08 | lapor kendala (bukan KAK) |
| POST | `/trips/{number}/positions` | S08 | posisi GPS tiap 5 menit selama `on_trip`, juga saat layar mati (U25) |
| GET | `/reimbursements` | S14 | filter `status`, paging |
| GET | `/reimbursements/summary` | S14 | nominal Diproses/Dibayar, jumlah Ditolak, jumlah per status |
| POST | `/reimbursements` | S15 | multipart dengan foto nota |
| GET | `/reimbursements/{id}` | S16 | detail + timeline + transfer |
| POST | `/reimbursements/{id}/resubmit` | S15 | hanya dari `rejected` |
| GET | `/geo/search` | S11 | pengganti Nominatim publik |
| GET | `/geo/reverse` | S09, S11 | nama tempat dari titik |
| POST | `/geo/route` | S07, S08, S11 | pengganti OSRM publik; dasar estimasi jarak |

## Status dan transisi

Trip: `scheduled` → `on_trip` → `waiting_feedback` → `completed` (setelah penumpang isi feedback lewat QR); `scheduled` → `canceled`. Transisi lain: `409 INVALID_TRANSITION`.

Reimburse: `submitted` → `approved` → `paid`; `submitted`/`approved` → `rejected` → (`resubmit`) `submitted`. Riwayat penolakan tidak dihapus.

Absensi: clock-in sekali per hari (`409 ALREADY`); clock-out sebelum clock-in: `409 NOT_CLOCKED_IN`. `completed` bila clock-out ≥ 16.30 (KAK §6.8, sama dengan mock web).

## Posisi saat trip berjalan (U25)

Keputusan pemilik project 2026-12-04:

- Interval **5 menit** selama trip `on_trip`; titik pertama saat Start Trip, terakhir saat End/Cancel.
- Tetap terkirim saat layar mati lewat **foreground service** Android dengan notifikasi tetap "Moover membagikan lokasi trip". Izin cukup "saat app digunakan" (tanpa `ACCESS_BACKGROUND_LOCATION`).
- Driver menolak izin: trip **tetap berjalan**, banner peringatan di layar trip; tidak ada posisi terkirim.
- Gagal kirim (sinyal hilang): titik diantre di memori dan dikirim bersama titik berikutnya (`positions` berisi lebih dari satu). Antrean hilang bila app ditutup paksa.
- iOS: belum (build iOS belum bisa di Mac pengembang; `Info.plist` belum diubah).

Cara backend menyimpan dan menampilkan posisi di dashboard admin: diputuskan backend.

## Sengaja belum masuk kontrak

- Ubah profil, foto, kata sandi (Q-B8).
- Notifikasi dan push token (Q-T2, S22).
- Aksi offline: antre atau tolak (Q-T5).

## Diputuskan backend

Keputusan teknis API ada di tim backend (pemilik project 2026-12-03); mobile menyesuaikan. Termasuk `API_CONTRACT.md` §4 dan:

1. Jadwal dari admin tanpa request pegawai: `type` null, atau selalu `B`.
2. ID di path trip: nomor (`TRP-…`) atau ID numerik.
3. `distance_m` di ringkasan hari ini dihitung server, atau mobile menghitung sendiri dari `/geo/route`.
4. Batas panjang field (penumpang 100, alamat 200, keterangan reimburse 200, laporan 500) dan batas nominal (app: 10 digit).

**Kabari pemilik project mobile bila** keputusan backend mengubah tampilan (mis. `daily_trip_target` dihapus → bar Kartu Agenda Beranda berubah; batas field berbeda → pesan validasi form) atau menambah endpoint baru.
