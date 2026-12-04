# Data yang Dikumpulkan Aplikasi Driver Moover

Status: **Usulan** dari tim mobile (2026-11-13), untuk dibahas dengan backend. **Belum ada endpoint yang Terverifikasi** (`../moover-mobile-planning/API_CONTRACT.md`). Nama field, enum, dan path di bawah adalah usulan; mobile dapat memetakan nama apa pun.

Dokumen ini adalah **ringkasan semua entitas**. Detail trip dan reimburse ada di dokumen terpisah dan tidak diulang di sini:

- Trip, tujuan, QR feedback: [`TRIP_DATA.md`](TRIP_DATA.md)
- Reimburse, timeline, transfer: [`REIMBURSE_DATA.md`](REIMBURSE_DATA.md)

Kolom **Arah**:
- **Kirim**: diisi atau ditangkap di HP lalu dikirim ke backend.
- **Terima**: dibaca dari backend untuk ditampilkan.

Kolom **Di app sekarang** menunjukkan apakah demo sudah menangkap data itu (SQLite/memori) atau belum.

---

## 0. Konvensi umum (usulan)

| Hal | Usulan | Status |
|---|---|---|
| Waktu | ISO 8601 dengan offset, mis. `2026-11-13T07:30:00+07:00`. UI menampilkan WIB (`07.30 WIB`) | Perlu konfirmasi (API_CONTRACT §4 no. 6) |
| Tanggal saja | `YYYY-MM-DD` | Usulan |
| Nominal | integer Rupiah, tanpa desimal | Usulan |
| Koordinat | `{ "lat": -6.1865, "lng": 106.8340 }`, WGS84 desimal | Usulan |
| Berkas (foto absensi, nota, bukti transfer) | upload ke RustFS S3 (KAK §9.2); multipart atau presigned URL | Perlu konfirmasi (Q-T1) |
| ID driver | `employee_id` vs `user_id` vs `driver_id` | Perlu konfirmasi (API_CONTRACT §4 no. 5) |
| Nomor dokumen | diterbitkan server. Format `TRP-YYYYMMDD-NNNN`, `RMB-YYYYMM-NNNN` hanya dari mock web | Belum terverifikasi |

### Error (dibutuhkan untuk validasi per field)

Bentuk mengikuti mock web `ApiError` (Terverifikasi sebagai mock saja):

```json
{
  "status": 422,
  "code": "VALIDATION",
  "message": "Data belum lengkap.",
  "field_errors": [{ "field": "amount", "message": "Nominal wajib diisi." }]
}
```

### Paging daftar (riwayat trip, Time Log, reimburse)

```json
{ "items": [], "page": 1, "page_size": 20, "total": 0 }
```

Paging: **Belum ditentukan** (mock web: 20 per halaman).

---

## 1. Login & sesi (S02, U1–U2)

| Field | Tipe | Arah | Wajib | Di app sekarang | Catatan |
|---|---|---|---|---|---|
| `employee_id` | string | Kirim | ya | ya (kredensial demo hardcode) | KAK §5.1.1 |
| `password` | string | Kirim | ya | ya (tidak disimpan) | jangan pernah dicatat di log |
| `access_token`, `refresh_token`, `expires_at` | string / datetime | Terima | — | tidak | jenis token: Perlu konfirmasi (API_CONTRACT §4 no. 2) |
| `device` | `{platform, os_version, app_version}` | Kirim | usulan | tidak | membantu support/debug; boleh ditolak backend |

Respons login sebaiknya langsung memuat profil (§2) agar Beranda tidak perlu request kedua.

## 2. Profil driver (S17–S18, U3–U4)

| Field | Tipe | Arah | Wajib | Di app sekarang | Catatan |
|---|---|---|---|---|---|
| `id` | string | Terima | ya | — | ID server |
| `employee_id` | string | Terima | ya | ya (mock `DEMO001`) | |
| `name` | string | Terima | ya | ya (mock) | dipakai untuk avatar inisial |
| `email` | string | Terima | ya | ya (mock) | |
| `photo_url` | string \| null | Terima | tidak | tidak (avatar inisial) | sumber foto Perlu konfirmasi (Q-B6) |
| `phone` | string \| null | Terima | tidak | tidak | belum ada di desain |
| `vehicle_id` | string \| null | Terima | tidak | tidak | relasi ke §6 |

Ubah profil dan ubah kata sandi (`old_password`, `new_password`): field yang boleh diubah **Perlu konfirmasi** (Q-B8). S18 saat ini hanya baca (keputusan pemilik project 2026-11-02).

## 3. Absensi clock-in/out (S03–S05, U5–U8)

Satu baris per hari kerja.

| Field | Tipe | Arah | Wajib | Di app sekarang | Catatan |
|---|---|---|---|---|---|
| `id` | string | Terima | ya | — | |
| `date` | date | Terima | ya | — | hari kerja |
| `clock_in.at` | datetime | Kirim | ya | ya (memori) | sebaiknya juga dicap waktu server |
| `clock_in.photo` | berkas JPEG | Kirim | ya | ya (selfie kamera depan di dalam app) | KAK §3.1, §5.1.2. Ukuran/kompresi: Perlu konfirmasi (Q-T1) |
| `clock_in.location` | `{lat, lng, accuracy_m}` | Kirim | ya (KAK) | **tidak** | GPS belum dibangun; izin ditolak Belum ditentukan (Q-T4, K4) |
| `clock_out.at`, `.photo`, `.location` | sama dengan clock-in | Kirim | ya | `at` + `photo` ya, lokasi tidak | |
| `status` | `completed` \| `incomplete` | Terima | ya | dihitung di demo | label UI Lengkap / Tidak Lengkap (DESIGN.md §4.7). Aturan: K7 Perlu konfirmasi; mock web: clock-out ≥16.30 = completed |
| `work_minutes` | integer | Terima | ya | dihitung di demo | total jam kerja S05 |

Contoh kirim clock-in (multipart, usulan):

```
POST (path Perlu konfirmasi)
photo=<selfie.jpg>
at=2026-11-13T07:30:00+07:00
lat=-6.1865
lng=106.8340
accuracy_m=12
```

Status hari ini (U7) cukup `{ clock_in_at?, clock_out_at? }` untuk Kartu Agenda Beranda. Clock-in maksimal sekali per hari (mock web: 409 `ALREADY`).

## 4. Trip (S06–S13, U9–U18)

Lihat [`TRIP_DATA.md`](TRIP_DATA.md) untuk field lengkap. Yang **dikirim** dari HP:

| Aksi | Data yang dikirim | Di app sekarang |
|---|---|---|
| Add New Trip Tipe A (S11) | penumpang `{name, division}`, asal + tujuan (nama dari reverse geocoding + `{lat, lng}`), `destination_address?` (maks. 200 karakter) | ya (SQLite `trip`) |
| Start Trip | waktu mulai | ya (`trip_state.started_at`) |
| Tambah tujuan (S09) | `{name, address?, lat, lng}` | ya (`trip_stop`) |
| Tiba di tujuan | `seq` + waktu tiba | ya (`trip_stop.arrived_at`) |
| End Trip | waktu selesai | ya |
| Cancel Trip | `reason` | ya (`trip_state.cancel_reason`) |
| Lapor kendala saat trip berjalan (usulan) | `category`, `note` (maks. 500, usulan), `reassign_requested` (minta driver pengganti), `reported_at` | ya (`trip_report`) |

### 4.1 QR feedback (S10, U16)

| Field | Tipe | Arah | Catatan |
|---|---|---|---|
| isi QR | string | Terima | **demo: nomor trip saja** (keputusan pemilik project 2026-11-02). Produksi: link form feedback bertoken? Perlu konfirmasi (Q-B5, Q-T3) |
| `feedback.rating` | integer 1–5 | Terima | diisi penumpang, bukan driver |
| `feedback.comment` | string \| null | Terima | |
| `feedback.submitted_at` | datetime | Terima | status trip pindah ke Selesai (K1 Perlu konfirmasi) |

### 4.2 Posisi saat trip berjalan (U25)

| Field | Tipe | Arah | Catatan |
|---|---|---|---|
| `trip_id` | string | Kirim | |
| `at` | datetime | Kirim | |
| `lat`, `lng`, `accuracy_m` | number | Kirim | |
| `speed_kmh`, `heading` | number \| null | Kirim | usulan, opsional |

**Dibangun di app (Android, 2026-12-04), belum terkirim ke server** (endpoint belum ada; demo hanya mencatat jumlah titik). Keputusan pemilik project: tiap 5 menit selama `on_trip`, juga saat layar mati lewat foreground service; izin ditolak = trip tetap jalan + banner. Gagal kirim diantre di memori. Kontrak: `POST /trips/{number}/positions` (`openapi.json`). iOS: belum.

## 5. Reimburse (S14–S16, U20–U24)

Lihat [`REIMBURSE_DATA.md`](REIMBURSE_DATA.md). Yang **dikirim** dari HP: `expense_date`, `category` (`toll|parking|fuel|other`), `amount`, `description` (demo maks. 200), `trip_number?`, foto nota. Semua sudah disimpan di SQLite demo (`reimbursement`, `reimbursement_timeline`).

## 6. Kendaraan (S19, U19)

| Field | Tipe | Arah | Wajib | Di app sekarang | Catatan |
|---|---|---|---|---|---|
| `id` | string | Terima | ya | — | |
| `model` | string | Terima | ya | ya (mock) | |
| `plate_number` | string | Terima | ya | ya (mock, fiktif) | |
| `capacity` | integer | Terima | ya | ya (mock `"6 kursi"`) | mobile memformat "N kursi" |
| `photo_url` | string \| null | Terima | tidak | placeholder | |

Sumber kendaraan (default driver atau per trip): Perlu konfirmasi (Q-B8).

## 7. Bantuan & support (S20–S21, U26)

Statis di app atau dari API: **Belum ditentukan**. Bila dari API:

```json
{
  "faqs": [{ "question": "…", "answer": "…" }],
  "contacts": [
    { "type": "whatsapp", "label": "WhatsApp", "value": "+62 812-0000-0000" },
    { "type": "email", "label": "Email", "value": "support@moover.example" },
    { "type": "phone", "label": "Telepon", "value": "(021) 000-0000" }
  ]
}
```

`type` menentukan cara buka (`wa.me`, `mailto:`, `tel:`). Contoh di atas fiktif.

## 8. Notifikasi (S22, U24)

**Perlu konfirmasi (Q-T2).** Usulan minimum bila jadi:

| Field | Tipe | Arah | Catatan |
|---|---|---|---|
| `push_token` | string | Kirim | token FCM/APNs perangkat; dikirim saat login |
| `id`, `title`, `body`, `created_at`, `read_at?` | — | Terima | daftar notifikasi |
| `ref` | `{type: "reimbursement" \| "trip", id}` | Terima | agar ketukan membuka S16/S07 |

---

## 9. Data yang sengaja TIDAK dikumpulkan

- Lokasi di luar trip berjalan dan absensi.
- Kontak, galeri penuh, mikrofon (kamera `enableAudio: false`).
- Kata sandi atau token di log/analitik.
- Data pribadi asli selama fase demo (semua contoh fiktif).

## 10. Ringkasan pertanyaan untuk backend

| Kode | Pertanyaan |
|---|---|
| API §4 no. 2, 5, 6 | jenis token, ID driver yang dipakai, format waktu |
| Q-T1, K12 | upload berkas: mekanisme, ukuran maksimum, format |
| Q-T4, K4 | GPS absensi: akurasi minimum, perilaku saat izin ditolak |
| K7 | aturan status absensi `incomplete` |
| Q-B5, Q-T3 | isi dan keamanan QR feedback |
| U25 | perlukah posisi live saat trip; interval |
| Q-T5 | aksi offline: antre di perangkat atau ditolak |
| Q-T2 | mekanisme notifikasi |
| Q-B8 | field profil yang boleh diubah; sumber kendaraan; FAQ/support statis atau API |
