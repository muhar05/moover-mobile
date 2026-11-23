# Review Data Hardcode vs Alur MVP

Status: **Untuk ditinjau** (2026-11-13). Tujuannya memastikan data mock/hardcode cukup untuk mendemokan setiap alur MVP yang sudah dibangun. Review ini hanya membaca kode. **Tidak ada data mock atau kode yang diubah** (AGENTS.md §8). Tidak ada uji emulator atau HP.

Legenda: ✅ menunjang alur · ⚠️ menunjang, tetapi ada catatan untuk demo · ❌ tidak menunjang

## 1. Sumber data hardcode

| Data | Lokasi | Isi |
|---|---|---|
| Kredensial demo | `lib/ui/login/login_screen.dart:13-15` | `DEMO001` / `demo1234`, nama "Driver Demo". Tombol isi otomatis hanya ada di build non-release |
| Jadwal hari ini | `lib/ui/main_menu/mock_data.dart:23-45` | 2 trip `TRP-20261009-0001/0002`, **tanggal tetap 9 Okt 2026** |
| Titik peta | `mock_data.dart:348-352` | Kantor Pusat ↔ Kantor Cabang, hanya untuk 2 trip hari ini |
| Riwayat trip | `mock_data.dart:52-82`, hasil `:183-205` | Selesai (rating + komentar), Menunggu Feedback, Dibatalkan (alasan) |
| Absensi | `mock_data.dart:227-245` | hari ini di memori; riwayat 7–9 Okt (Lengkap, Tidak Lengkap, Lengkap) |
| Kendaraan | `mock_data.dart:257-262` | BYD Sealion 7, `B 1234 XYZ` (fiktif), "6 kursi" |
| FAQ, support | `mock_data.dart:268-328` | 5 FAQ; WhatsApp/email/telepon fiktif (`.example`) |
| Reimburse | `lib/ui/reimburse/reimburse_store.dart:293-380` (`_seed`) | 4 pengajuan Okt 2026: Ditolak, Dibayar, Disetujui, Diajukan (terkait `TRP-20261008-0003`) |
| Alasan batal | `lib/ui/trip/trip_detail_screen.dart:40-45` | 4 pilihan, termasuk "Alasan lain" |

Semua nama, nomor, dan kontak adalah contoh fiktif. Tidak ada data pribadi asli.

## 2. Alur MVP vs data

| # | Alur | Data yang dipakai | Hasil | Catatan |
|---|---|---|---|---|
| 1 | Login → Main Menu | kredensial demo | ✅ | salah ID/sandi → pesan galat |
| 2 | Clock-in → Clock-out → kartu ringkasan → Time Log (S04–S05) | `clockIn`/`clockOut` + `pastTimeLogs` | ⚠️ | riwayat memuat Lengkap dan Tidak Lengkap. Absensi hari ini hilang saat app ditutup (G2) |
| 3 | Jadwal → S07 → Mulai → S08 → Tambah tujuan → Tiba → Akhiri → S10 QR → Selesai | `tripsToday`, `tripPoints` | ⚠️ | alurnya lengkap, tetapi tanggal trip 9 Okt sementara kartu Agenda menampilkan tanggal hari ini (G1) |
| 4 | Satu trip berjalan, trip lain terkunci | 2 trip hari ini | ✅ | butuh ≥2 trip, dan datanya ada |
| 5 | Batalkan trip + alasan | `cancelReasons` | ⚠️ | "Alasan lain" tanpa isian teks (G6, Q-B3) |
| 6 | Add New Trip Tipe A (S11) | input driver, tanggal `DateTime.now()` | ✅ | hanya muncul setelah clock-in dan sebelum clock-out (`trip_tab.dart:17`). Tersimpan di SQLite |
| 7 | Riwayat + cari/filter status/rentang tanggal (S12–S13) | `tripHistory` + trip hari ini yang sudah selesai/batal | ✅ | ketiga status riwayat terwakili. Rentang kalender mengikuti tanggal trip |
| 8 | Reimburse: daftar, detail, timeline, ajukan, perbaiki & ajukan ulang (S14–S16) | `_seed` + form | ⚠️ | keempat status terwakili, dan trip terkait memang ada di riwayat. Bukti transfer "Contoh (tanpa file)" (G7) |
| 9 | Profil, Kendaraan, FAQ, Support (S18–S21) | profil demo, `vehicle`, `faqs`, `supportContacts` | ✅ | label di jawaban FAQ sesuai label tombol di app. Kontak fiktif |
| 10 | Logout | — | ✅ | dialog konfirmasi → Login tanpa riwayat |

**Kesimpulan:** semua alur MVP bisa didemokan dari awal sampai akhir dengan data yang ada. Tidak ada alur yang buntu (❌). Catatan ⚠️ menyangkut kesan realistis saat demo, bukan fungsi yang rusak.

## 3. Celah dan risiko

| Kode | Temuan | Dampak saat demo | Usulan (butuh persetujuan) |
|---|---|---|---|
| G1 | "Jadwal hari ini" bertanggal tetap **9 Okt 2026** (`mock_data.dart:26,36`), sedangkan Agenda menampilkan tanggal nyata (`home_tab.dart:89`). Time Log juga sudah mencatat 9 Okt sebagai hari lengkap (07.30–16.30), padahal trip 9 Okt masih Terjadwal | penonton melihat jadwal "hari ini" bertanggal lalu. Trip Tipe A baru bertanggal hari ini, jadi dua tanggal campur di daftar yang sama | buat tanggal dan nomor trip hari ini relatif terhadap `DateTime.now()`, dan geser riwayat ke H-1…H-6. Dampaknya ±27 assertion tanggal di 3 file tes perlu disesuaikan |
| G2 | Clock-in/out hanya di memori (`mock_data.dart:225-228`) dan tidak reset per hari | tutup app → absensi hilang, padahal trip Tipe A tetap ada (SQLite). Bisa muncul trip berjalan tanpa clock-in | simpan absensi di SQLite seperti trip, atau terima sebagai batas demo |
| G3 | Trip dan status hari ini tidak reset ganti hari | demo hari berikutnya: trip mock tetap "Menunggu Feedback"/"Dibatalkan" | reset saat tanggal berganti, atau hapus data app sebelum demo |
| G4 | Mock trip tanpa data Tipe B (nomor permintaan, pemohon, divisi). Penumpang hanya berupa teks jumlah ("2 penumpang") | detail trip Tipe B belum bisa ditunjukkan | tunggu field dari API (lihat `TRIP_DATA.md`) |
| G5 | Lokasi absensi berupa "Lokasi simulasi" (`attendance_screen.dart:607`). Tidak ada GPS | sesuai larangan GPS palsu; perlu dijelaskan saat demo | GPS menunggu Q-T4/K4 |
| G6 | "Alasan lain" tanpa isian teks | alasan sebenarnya tidak tercatat | TextField setelah Q-B3 |
| G7 | Bukti transfer Dibayar tanpa file | sheet bukti hanya menampilkan teks | tambah gambar contoh di `assets/` bila perlu |
| G8 | Riwayat "Menunggu Feedback" tidak bisa membuka QR lagi (`trip_history_screen.dart:219`) | penumpang yang terlewat tidak bisa scan dari riwayat | menunggu Q-B5 |
| G9 | Kapasitas kendaraan berupa teks "6 kursi" | tidak ada di UI. Backend usulan memakai integer (`DATA_COLLECTION.md` §6) | ubah saat integrasi |
| G10 | Trip riwayat tidak punya titik peta | S13 tanpa peta (disengaja, sudah diuji) | — |

## 4. Saran menjalankan demo (tanpa ubah kode)

1. Hapus data app (*Info aplikasi → Penyimpanan → Hapus data*) agar SQLite kembali ke data awal.
2. Login `DEMO001` / `demo1234` → Clock-in → jalankan alur 3, 5, 6 → Clock-out → Time Log.
3. Sampaikan bahwa tanggal jadwal mock = 9 Okt 2026 (G1) dan lokasi absensi masih simulasi (G5).

## 5. Keputusan yang diminta

| No | Pertanyaan |
|---|---|
| 1 | G1: jadikan tanggal mock relatif ke hari ini? (perubahan mock + penyesuaian tes) |
| 2 | G2/G3: absensi disimpan di SQLite + reset harian, atau cukup dicatat sebagai batas demo? |
| 3 | G7: perlu gambar contoh bukti transfer? |
