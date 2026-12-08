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
| Profil | `GET /app/me` | data dari respons login (nama, PN, email) |
| Kendaraan | `GET /app/me/vehicle` | dummy |
| Ringkasan Beranda | `GET /app/me/summary/today` | dummy |
| Referensi | `GET /app/reference` | dummy |
| Absensi | `/app/attendance/*` | dummy |
| Trip | `/app/trips/*` | dummy (SQLite demo) |
| Posisi GPS | `POST /app/trips/{number}/positions` | dikumpulkan, belum dikirim |
| Peta | `/app/geo/*` | Nominatim/OSRM publik langsung |
| Reimburse | `/app/reimbursements/*` | dummy (SQLite demo) |
| Bantuan | `GET /app/support` | dummy |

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

## Perbedaan data server vs dummy (untuk tahap berikutnya)

- Kategori reimburse dari server: kode `CAT-*`, 6 kategori (dummy: 4 tetap).
- Jam operasional 08:00–17:00 (dummy: 07.30–16.30, KAK); target trip harian 2 (dummy: 30).
- ID reimburse teks `RMB-xxxxx` (dummy: angka).
- Kontak support kosong; email driver kosong.
- Foto nota/bukti transfer data uji berupa path mock `/mock-images/*.svg`.
