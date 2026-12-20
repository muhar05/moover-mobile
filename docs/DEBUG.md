# Debug di Emulator (Hot Reload)

Panduan menjalankan Moover Driver di emulator Android supaya perubahan kode langsung terlihat.

## 0. Sekali saja: tambahkan `adb` dan `emulator` ke PATH

Tambahkan ke `~/.zshrc`, lalu buka terminal baru:

```bash
export PATH="$PATH:$HOME/Library/Android/sdk/platform-tools:$HOME/Library/Android/sdk/emulator"
```

## 1. Nyalakan emulator

```bash
flutter emulators                  # daftar AVD (di sini: Pixel_4)
flutter emulators --launch Pixel_4
flutter devices                    # tunggu sampai muncul emulator-5554
```

## 2. Jalankan app dalam mode debug

Hot reload **hanya bekerja** di mode debug, yaitu `flutter run` tanpa `--profile` atau `--release`.
APK profile (`flutter build apk --profile` + `adb install`) tidak bisa di-hot-reload.

```bash
cd ~/Documents/KAMPUS/ProjectWork/moover-mobile
flutter run -d emulator-5554       # cukup `flutter run` bila hanya ada satu device
```

Biarkan terminal ini terbuka. Ubah kode, lalu tekan tombol berikut di terminal tersebut:

| Tombol | Fungsi | Kapan dipakai |
|---|---|---|
| `r` | **Hot reload**: kode baru dimuat, state tetap (tab, scroll, form) | perubahan UI/widget biasa |
| `R` | **Hot restart**: app mulai ulang dari Splash, state hilang | ubah `initState`, konstanta `static`/top-level (mis. `mock_data.dart`), `main.dart` |
| `p` | garis bantu layout (debug paint) | cek padding/overflow |
| `o` | ganti platform Android ↔ iOS | cek tampilan iOS |
| `v` | buka Flutter DevTools di browser | inspector widget, performa |
| `c` | bersihkan layar terminal | |
| `q` | keluar (app di emulator berhenti) | |

Untuk perubahan berikut, `r`/`R` **tidak cukup**: tekan `q` lalu jalankan `flutter run` lagi.

- `pubspec.yaml`: dependency, aset, atau font baru (jalankan `flutter pub get` dulu);
- file native: `android/`, Gradle, `AndroidManifest.xml`, `Info.plist`.

### Reload otomatis saat file disimpan

- **VS Code:** jalankan lewat *Run → Start Debugging* (F5). Hot reload otomatis tiap kali file disimpan, aktif secara default (`dart.flutterHotReloadOnSave`).
- **Android Studio:** *Run* (Shift+F10). Hot reload saat simpan diatur di *Settings → Languages & Frameworks → Flutter → Perform hot reload on save*.

## 3. Login

Login lewat API backend (`https://moover-api.dinulfatahryan.my.id/api/v1`, 2026-12-08). Pakai akun driver uji dari tim backend; kredensial **tidak** ditulis di repo. Server lain: `flutter run --dart-define=MOOVER_API=https://.../api/v1`.

## 4. Command `adb` yang sering dipakai

```bash
adb devices                                          # cek emulator terhubung
adb exec-out screencap -p > shot.png                 # screenshot
adb shell settings put system font_scale 2.0         # teks 200% (uji D9)
adb shell settings put system font_scale 1.0         # WAJIB dikembalikan
adb shell settings get system font_scale             # cek nilainya
# Uji reduced motion (Flutter membaca transition_animation_scale), lalu kembalikan ke 1:
adb shell 'settings put global transition_animation_scale 0; settings put global animator_duration_scale 0'
adb shell 'settings put global transition_animation_scale 1; settings put global animator_duration_scale 1'
adb shell input keyevent 4                           # tombol Back
adb logcat -s flutter                                # log print()/debugPrint saja
adb shell am force-stop com.siagaabdiutama.moover  # tutup paksa app
```

Ubah `font_scale` saat `flutter run` sedang berjalan: app langsung menyesuaikan, tidak perlu reload.

## 5. Cek kode sebelum selesai (wajib, AGENTS.md §5)

```bash
dart format lib test && flutter analyze && flutter test
flutter test test/ui/main_menu                        # satu folder
flutter test --plain-name "tab Reimburse"             # satu tes berdasarkan nama
```

## 6. Kalau macet

| Gejala | Solusi |
|---|---|
| `r` tidak mengubah tampilan | coba `R`; bila masih, `q` lalu `flutter run` |
| `No devices found` | emulator belum menyala; `flutter emulators --launch Pixel_4`, tunggu, `flutter devices` |
| `adb: device offline` | `adb kill-server && adb start-server` |
| build Gradle error setelah ganti branch | `flutter clean && flutter pub get && flutter run` |
| app versi lama (APK profile) masih terpasang | `flutter run` akan menimpanya; atau `adb uninstall com.siagaabdiutama.moover` |
| emulator berat/lambat | tutup lalu cold boot: `emulator -avd Pixel_4 -no-snapshot-load` |

## 7. Uji di HP fisik

Keputusan pemilik project 2026-10-13: verifikasi visual dan perangkat dilakukan di HP fisik, bukan emulator. Fitur dibangun sampai lolos tes otomatis (§5), lalu dicek di HP memakai daftar di bawah.

**Android:** aktifkan *Opsi developer → USB debugging*, sambungkan kabel, izinkan sidik jari komputer di HP, lalu:

```bash
flutter devices                    # HP muncul dengan ID-nya
flutter run -d <id-hp>             # debug + hot reload
flutter run -d <id-hp> --profile   # cek kelancaran animasi/scroll
```

**iOS:** buka `ios/Runner.xcworkspace` di Xcode, pilih Team untuk signing, lalu `flutter run -d <id-iphone>`.

### Daftar yang belum terverifikasi (centang setelah dicek di HP)

| Fitur | Yang dicek |
|---|---|
| Clock-in/out (S04) | preview kamera depan **memenuhi kotak biru**, oval cyan di tengahnya (bukan aplikasi kamera bawaan), tidak gepeng/terbalik; teks dan tombol jepret terbaca di atas preview, mirror wajar; tombol jepret → foto; Ulangi membuka kamera lagi; app ke latar belakang lalu kembali → preview hidup lagi; izin kamera ditolak → pesan galat muncul, bisa coba lagi; foto tampil di Bukti kehadiran (S05); tombol "Simulasi tanpa kamera" **tidak ada** di build release |
| Atribusi peta (2026-12-04) | S07/S08/S11/S09: "© OpenStreetMap" kecil di pojok kanan bawah saat peta dibuka; setelah 5 dtk atau saat peta digeser → jadi tombol ⓘ; ketuk ⓘ → label muncul lagi; ketuk label → browser membuka openstreetmap.org/copyright |
| Marker posisi driver S08 (2026-12-04) | **mobil biru tampak atas** muncul di posisi HP setelah Mulai trip; saat berjalan/berkendara marker **meluncur mulus** (tidak melompat) dan panah berputar mengikuti arah; belok tajam tidak berputar sejauh 360°; *Hapus animasi* aktif → marker lompat; GPS mati/izin ditolak → marker tidak tampil; baterai selama trip 1 jam: GPS tiap 3 dtk **hanya saat layar trip terbuka**, selebihnya (Beranda, app di latar, layar mati) tiap 5 mnt (2026-12-17); buka lagi layar trip → marker kembali mulus dalam beberapa detik |
| Banner offline (2026-12-20) | mode pesawat → banner abu tua "Tidak ada koneksi internet" di atas semua layar (Beranda, trip, form, peta), tidak menutup header/status bar; matikan mode pesawat → banner hilang; ubah koneksi saat app di latar lalu buka lagi → banner menyesuaikan; TalkBack mengumumkan "Tidak ada koneksi internet" / "Koneksi internet tersambung kembali"; Wi-Fi hotel tanpa login (captive portal) = banner **tidak** muncul (batasan connectivity_plus) |
| Login API (2026-12-08) | PN + sandi benar → Beranda menampilkan nama dari server; sandi salah → "Personal Number (PN) atau password salah."; mode pesawat → "Tidak dapat terhubung…"; tombol Login berputar saat memproses; tutup paksa lalu buka → langsung Beranda (sesi tersimpan); Keluar → Login, buka ulang → Landing; akun pegawai → ditolak |
| Lokasi trip (U25, 2026-12-04) | Mulai trip → dialog izin lokasi Android → "Saat app digunakan"; notifikasi tetap "Moover membagikan lokasi trip" muncul, tidak bisa digeser; layar dikunci 10+ menit → `adb logcat -s flutter` mencatat "Posisi trip TRP-…: 1 titik (demo)" tiap ±5 menit; Akhiri/Batalkan trip → notifikasi hilang; izin ditolak → trip tetap jalan, banner kuning "Lokasi tidak dibagikan ke admin." + **Izinkan** → pengaturan app → izinkan → kembali → banner hilang; GPS dimatikan → banner "GPS mati…" + **Nyalakan**; Android 13+: izin notifikasi; tutup paksa saat trip berjalan lalu buka → pelacakan mulai lagi; koordinat **tidak** muncul di log |
| Navigasi bawah (2026-11-29) | tab aktif: kotak biru selebar area ketuk, ikon + label putih; isi tab terlihat di balik navigasi saat digulir (tanpa pita latar polos di bawah); isi paling bawah tiap tab tetap bisa digulir sampai di atas navigasi; banner "Trip berjalan" tidak menutupi isi; snackbar tidak tertutup navigasi |
| Tombol Clock-in di navigasi | tombol bulat biru di tengah navigasi bawah, menonjol di atas bar, tampil di semua tab; ketuk tombol atau label → S04; setelah clock-in jadi **Clock-out**; setelah clock-out abu-abu, tidak bisa diketuk; tidak tertutup gesture bar; TalkBack membaca "Clock-in, tombol" |
| Bar Kartu Agenda (2026-11-29) | bar = trip selesai / target harian dummy 30; kanan bawah "0/30 trip"; Mulai → Akhiri trip → "1/30 trip" dan bar bertambah ±3%; trip dibatalkan tidak dihitung; teks 200% tidak terpotong |
| Lonceng notifikasi (Beranda, 2026-11-29) | ikon lonceng putih di kanan atas header navy menggantikan avatar "DD"; tombol 48×48 dengan latar putih transparan; ketuk → snackbar "Notifikasi belum tersedia."; tanpa angka/badge; TalkBack membaca "Notifikasi, tombol" |
| Tab Akun (2026-12-01) | kartu profil: nama, "Employee ID DEMO001", chip nomor polisi (email pindah ke S18); petak Rating layanan "4,0 dari 1 feedback" + Trip selesai; grup **Kerja** (Kendaraan, Time Log) dan Bantuan; **tanpa** Informasi profil dan Ubah kata sandi; TalkBack membaca "Nomor polisi B 1234 XYZ" |
| Tab Reimburse (2026-12-01) | kartu Ajukan ringkas satu baris (tombol di kanan; teks 200% → tombol di bawah); petak Diproses (Diajukan + Disetujui) dan Dibayar dengan nominal; banner merah "1 pengajuan ditolak, perlu diperbaiki" → S16; filter satu baris bisa digeser dengan jumlah per status; daftar per bulan ("Okt 2026" + total) |
| Tab Trip (2026-12-01) | belum clock-in: petunjuk 1 baris "Clock-in untuk menambah trip di luar jadwal." (tanpa ilustrasi mobil); setelah clock-in: kartu navy + mobil + "Tambah trip baru"; **tanpa** Kendaraan Anda dan Tips berkendara; Riwayat terlihat tanpa menggulir; >5 trip lewat → hanya 5 + "Lihat semua riwayat (N)" ke S12 |
| Kartu Jadwal hari ini (2026-11-29) | kartu ringkas ±100 dp: jam | tujuan 1 baris (terpotong "…" bila panjang) + status + penumpang sebaris | panah ›; trip berikutnya: jam biru tebal + badge Berikutnya; alamat **tidak** di kartu, tampil di detail (S07); teks 200%: jam pindah ke atas, tujuan 2 baris, badge tidak terpecah; TalkBack: jam, tujuan, status, penumpang berurutan, panah dilewati |
| Ringkasan hari ini (Beranda) | **di atas** Jadwal hari ini (2026-11-29), **tanpa "Reimburse terakhir"**; gaya kartu dashboard web: petak Trip selesai biru gradien, ikon 3D miring di kanan angka (tajam, bayangan tidak terpotong); awal "0 / dari N trip hari ini", Jarak "0 km", Penumpang 0, Jam kerja "–"; clock-in → jam kerja bertambah tiap menit; Mulai → Akhiri trip → Trip selesai 1, penumpang bertambah, jarak sama dengan Total rute di S08; mode pesawat → jarak "–", "Belum tersedia (offline)"; trip dibatalkan tidak dihitung; Kartu Agenda tanpa "N trip"; setelah clock-out petak Jam kerja hilang (total di kartu header), 3 petak, Penumpang tetap setengah lebar; 2×2 di layar biasa, satu kolom di teks 200%; TalkBack membaca judul, angka, keterangan sebagai satu item, ikon dilewati |
| Time Log (S05) | ringkasan dan filter; foto asli di sheet Bukti kehadiran |
| Trip (S07–S10) | Beranda → ketuk jadwal → Mulai trip (dialog) → S08; tombol Back HP kembali ke Beranda, banner "Trip berjalan · Lanjutkan" tampil di semua tab; Akhiri trip (centang) → S10 → Selesai; Batalkan dengan alasan |
| QR feedback (S10) | Akhiri trip → S10 → **scan QR dengan kamera HP lain** (app kamera/Google Lens) → terbaca nomor trip (mis. `TRP-…`), bukan link; QR tajam, tidak terpotong; TalkBack membaca "QR feedback trip TRP-…" |
| Peta rute (S07–S08) | build **release**: tile OSM tampil di S07 dan S08 dengan garis asal → tujuan (mengikuti jalan untuk trip Tipe A) dan "© OpenStreetMap"; mode pesawat → "Peta tidak dapat dimuat…", detail trip tetap tampil; TalkBack melewati peta |
| Tambah tujuan (S09) | S08 → **Tujuan** → cari/geser peta (mulai dari tujuan terakhir) → Pilih titik ini → **dialog alamat lengkap (opsional, ketik manual)** → Tambahkan → kartu "Tujuan saat ini · 1 dari 2" (alamat tampil di kartu + daftar) + Daftar tujuan, peta S08 lewat semua titik (mengikuti jalan); **Tiba di tujuan ini** → "2 dari 2", centang + jam tiba; Akhiri trip → S13 menampilkan daftar tujuan dengan jam tiba; tutup paksa saat trip berjalan lalu buka lagi: daftar tujuan + alamat tetap (SQLite) |
| S08 peta penuh | peta memenuhi layar, bisa digeser/zoom (tanpa putar); **panel tidak bisa digeser**, ringkas (status + **Lihat detail**, tujuan saat ini, "Total rute ± N mnt · X km" bila online, Tiba di tujuan ini; tanpa tombol aksi) → detail ±90% layar, **tidak menabrak tombol Back/fokus**, **Tujuan + Akhiri trip di dalam isi detail** di bawah tujuan saat ini, detail **naik dari bawah seperti sheet, tanpa pudar**, tutup turun kembali, isi di-scroll di dalam (Info perjalanan, Daftar tujuan, Penumpang, **Lapor kendala ke admin**); **tutup detail** lewat ⌄, Back/gesture back (Back kedua → Beranda), ketuk peta, atau tombol fokus (kanan atas, juga zoom ke rute saat ini); lapor: kategori + keluhan wajib, centang "Urgent: minta driver pengganti" → snackbar "belum dikirim ke server", laporan tampil di kartu, trip tetap berjalan, tutup paksa → laporan tetap ada; "± N mnt" di pin tujuan akhir (mode pesawat: tanpa label, Total rute "Belum tersedia"); tanpa ilustrasi mobil; daftar tujuan tanpa tombol hapus |
| Riwayat trip (S12–S13) | tab Trip → Riwayat → ketuk item → S13 (rating + komentar / menunggu feedback / alasan batal); "Cari & filter" → S12: ketik kata kunci, chip status, rentang tanggal (kalender), Reset filter; trip yang diakhiri/dibatalkan hari ini muncul di Riwayat |
| Add New Trip (S11) | sebelum clock-in tombol "Tambah trip baru" tidak ada; setelah clock-in → isi form → ketuk field **Lokasi jemput/Tujuan** → **ketik nama tempat di search bar → Cari di keyboard → pilih hasil** (peta pindah ke titiknya), atau geser peta (cubit zoom, pin tepat di titik) → Pilih titik ini → **nama tempat terisi otomatis** (tidak bisa diketik; mode pesawat → "Titik lat, lng") → setelah kedua titik dipilih, **preview rute mengikuti jalan** (mode pesawat → garis lurus) → isi **Alamat lengkap tujuan (opsional)** → Simpan → snackbar nomor TRP + "Buka"; trip tampil di Jadwal hari ini (jumlah agenda bertambah) → detail menampilkan peta rute titik yang dipilih → Mulai → Akhiri → Selesai → masuk Riwayat; **tutup paksa saat trip berjalan lalu buka lagi: trip baru, status, dan banner "Trip berjalan" tetap ada** (SQLite) |
| Informasi profil (S18, hanya baca) | Akun → ketuk **kartu profil** atau menu **Informasi profil** → avatar inisial, Nama, Employee ID (DEMO001), Email; tidak ada tombol edit; Back kembali ke Akun; TalkBack membaca "Employee ID, DEMO001" sebagai satu item, avatar dilewati |
| Kendaraan (S19) | Akun → **Kendaraan** → foto, Model, Nomor polisi, Kapasitas; Back kembali ke Akun; TalkBack membaca "Nomor polisi, B 1234 XYZ" sebagai satu item, foto dilewati |
| Bantuan & FAQ (S20) | Akun → **Bantuan & FAQ** → ketuk pertanyaan → jawaban terbuka/tertutup; ketik "reimburse" → hanya pertanyaan terkait; kata yang tidak ada → "Tidak ada pertanyaan yang cocok."; ikon X mengosongkan pencarian; TalkBack membaca status terbuka/tertutup |
| Hubungi support (S21) | Akun → **Hubungi support** → ketuk WhatsApp → app/browser WhatsApp terbuka ke nomor contoh; Email → app email dengan penerima `support@moover.example`; Telepon → dialer berisi nomor (tidak langsung menelepon); HP tanpa app email → snackbar "Tidak bisa membuka Email."; TalkBack membaca "WhatsApp, +62 812-0000-0000" sebagai satu tombol |
| Reimburse (S14–S16) | Ajukan → isi form → **Ambil foto nota** (kamera belakang; izin ditolak → pesan galat) → Kirim → nomor RMB baru di daftar; **tutup paksa app lalu buka lagi: data tetap ada** (SQLite); ketuk Ditolak → catatan → Perbaiki & ajukan ulang → timeline penolakan tetap; Dibayar → bukti transfer; "Simulasi tanpa kamera" **tidak ada** di build release |
| TalkBack / VoiceOver | S11 (label field, pesan galat, header); S14–S16; S12, S13 (kartu feedback dibaca "N dari 5"); S07, S08, S10, banner trip; Beranda, S04, S05: urutan baca, header, label tombol ikon, kartu dibaca utuh |
| Teks 200% | *Pengaturan → Ukuran font* maksimum: tidak ada teks terpotong di semua tab, S04, S11, S15, S16, S05, S18, S19, S20 (jawaban terbuka), S21, S07, S08 (dengan beberapa tujuan), S10, S12, S13, kalender rentang tanggal, sheet Batalkan/Akhiri |
| Reduced motion | *Hapus animasi* aktif: carousel Landing berhenti, animasi mobil diam (kartu Trip tambahan) |
| Performa | build `--profile`: scroll dan transisi halus, tanpa jank; **pindah tab langsung tanpa animasi (2026-12-03), posisi gulir tiap tab tetap**; saat memuat: skeleton (daftar Reimburse, petak Jarak di Ringkasan hari ini) |
| iOS | semua baris di atas di iPhone |
