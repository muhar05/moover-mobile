# Pertanyaan ke Backend: Fase Penjemputan Trip

Dibuat 2026-12-24 dari diskusi pemilik project: driver sudah ditugaskan tetapi masih jauh dari titik jemput.

**Kondisi sekarang** (`docs/openapi.yaml` v0.8):
- `MTrip.status` hanya punya `scheduled → on_trip → waiting_feedback → completed` (+ `canceled`).
- `POST /app/trips/{number}/start` langsung menjadi `on_trip`, padahal penumpang belum tentu naik.

**Yang sementara dibuat di app** (lokal, belum dikirim ke server):
- Tombol **"Penumpang dijemput"** di layar trip berjalan.
- **Estimasi tiba ke titik jemput** dari posisi GPS driver lewat `POST /app/geo/route`, dengan peringatan bila melewati jam jemput (`scheduled_at`).

## Pertanyaan

### 1. Status fase penjemputan
Apakah perlu status atau penanda antara Start dan penumpang naik? Contoh:

| Opsi | Bentuk |
|---|---|
| a | Status baru: `heading_to_pickup` → `at_pickup` → `on_trip` |
| b | Status tetap `on_trip`, ditambah field waktu: `arrived_at_pickup_at`, `picked_up_at` |
| c | Tidak perlu; app saja yang menyimpan |

Opsi b tidak mengubah enum status yang sudah dipakai dashboard web. Bila memilih a, label UI perlu ditambah di DESIGN.md §4.7 (keputusan pemilik project).

### 2. Endpoint aksi
Bila 1a atau 1b, endpoint apa yang dipakai? Usulan mengikuti pola yang sudah ada:
- `POST /app/trips/{number}/arrive-pickup`: driver tiba di titik jemput.
- `POST /app/trips/{number}/pickup`: penumpang naik.
- Respons `MTrip`. Bila urutan salah (misalnya pickup sebelum start), kembalikan 409.

### 3. Penumpang tidak hadir (no-show)
- Berapa lama driver harus menunggu sebelum boleh menandai "tidak hadir"?
- Apakah hasilnya status `canceled` dengan alasan khusus (`cancel_reason`), atau status sendiri?
- Untuk Tipe B, status request menjadi apa?

Batas waktu tunggu adalah aturan bisnis, jadi perlu dikonfirmasi juga ke pemilik project.

### 4. Terlambat
- Apakah server menghitung keterlambatan sendiri (dari posisi + `scheduled_at`), atau app yang mengirim estimasi?
- Apakah admin/GA mendapat notifikasi bila driver diperkirakan terlambat? Bila ya, berapa batasnya (misalnya 10 menit) dan lewat apa?
- Apakah `positions` (U25) sudah dipakai server untuk memantau trip yang menuju jemput?

### 5. Notifikasi ke penumpang (Tipe B)
- Apakah pegawai mendapat notifikasi saat driver berangkat jemput, tiba, atau terlambat? Lewat portal web, push, atau WhatsApp?
- Apakah app driver perlu memanggil endpoint khusus, atau cukup mengandalkan perubahan status?

### 6. Minta pengganti (reassign)
- `POST /app/trips/{number}/reports` dengan `reassign: true`: apa yang terjadi di server? Apakah trip kembali ke `scheduled` untuk driver lain, dan bagaimana app driver lama mengetahuinya (404/403 di `GET /app/trips/{number}`)?
- KAK menyebut reassign oleh GA bila driver berhalangan (K8 di BUSINESS_RULES.md).

### 7. Pengingat berangkat
Apakah perlu pengingat (push) bila driver belum Start X menit sebelum `scheduled_at`? Push notification belum ada di app (di luar cakupan), jadi ini perlu keputusan bersama.

## Setelah dijawab
- Ganti penanda lokal "Penumpang dijemput" (`pickedUp` di `lib/ui/main_menu/mock_data.dart`) dengan field/status dari server.
- Perbarui `docs/API_MAPPING.md`.
