# Flutter Sekitar — Agent Guide

Flutter client (iOS/Android) for the `cms_sekitarin` backend. Keep this file and
`README.md` in sync with every release. The backend release/update rules live in
`../cms_sekitarin/AGENTS.md`.

## Commands

```bash
flutter pub get
flutter analyze                  # must report no errors/warnings
flutter test
flutter run                      # production defaults
flutter build apk --debug --split-per-abi
```

- SDK: Flutter 3.50+/Dart 3.14 at `/home/theaska/flutter-sdk/flutter/bin/flutter`.
- APK builds need `JAVA_HOME=/home/theaska/jdk17`.
- Defaults: `API_BASE_URL=https://byderr.com/api/v1`,
  `WS_URL=wss://ws.byderr.com`; override with `--dart-define` for local
  development.
- Local testing on a USB device: run
  `adb reverse tcp:8089 tcp:8089 && adb reverse tcp:8090 tcp:8090`, then
  `flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8089/api/v1
  --dart-define=WS_URL=ws://127.0.0.1:8090`. USB reverse mappings are dropped
  after a device reboot/reconnect: without them the app sits on the loading
  spinner forever (looks like a network/internet problem).

## Release signing

- Release builds are signed with `android/app/sekitar-release.jks` (alias
  `sekitar`, PKCS12, valid until 2054); credentials live in
  `android/key.properties`. Both files are **git-ignored** and must be backed up
  securely — losing them means future updates can never replace an installed
  app.
- `android/app/build.gradle.kts` loads `key.properties` when present and falls
  back to the debug key only for fresh clones without it.
- SHA-256 fingerprint (for Play/developer verification):
  `02:E7:FC:BF:3F:69:FC:93:67:BD:92:3A:6F:1D:56:E4:14:90:60:45:37:37:CD:9E:0A:19:C2:79:8E:D4:75:38`.
- Builds before this key were signed with the Android debug key, so switching
  signatures means an existing installation must be **uninstalled once**;
  afterwards updates work normally.
- Play uploads need an AAB: `flutter build appbundle --release`.

## Release checklist (mandatory)

Every user-visible change must ship as a documented app update:

1. Bump `version:` in `pubspec.yaml` (for example `0.12.0+16`).
2. Implement and test: `flutter gen-l10n`, `flutter analyze`, `flutter test`
   (including `test/l10n_test.dart`), plus backend contract tests when API
   behavior changes. Every user-facing string must be localized in all shipped
   languages.
3. Build with `flutter build apk --debug --split-per-abi`.
4. Copy `build/app/outputs/flutter-apk/app-arm64-v8a-debug.apk` to
   `../cms_sekitarin/web/data/app/sekitar.apk` (server, readable by `www-data`).
5. Update `../cms_sekitarin/web/data/app/latest.json` with `version`, `build`,
   `notes`, `url` (`/api/v1/app/download`), `published_at`, plus `size` (bytes)
   and `sha256` of the APK (the app verifies the hash before offering install).
   For the split arm64 APK use `build` = 2000 + `pubspec` build number (ABI
   versionCode offset) so legacy clients that compare versionCode still see it.
6. Verify `GET /api/v1/app/latest` shows the new version and
   `"available": true`.
7. Add a row to the changelog below and update `README.md`.
8. **If the UI change affects the public landing page** (`cms_sekitarin` →
   `/`), retake the app screenshots and update the landing content:
   - Capture from the real Android app after the change.
   - The smartphone **status bar must be clean**: keep only the clock and the
     signal/Wi-Fi/battery indicators. Remove the notification/message icon,
     fake-GPS icon, Google icon, and warning icon near the clock (crop or
     paint them out with the status-bar background colour).
   - Replace `/assets/app/*.png` in `cms_sekitarin` and bump the `?v=` query
     so Cloudflare/browsers fetch the new image.
   - Update the landing copy (features, promo/UMKM, version) to match the new
     UI, and rebuild Tailwind CSS if new classes were added.

The in-app **Setelan → Cek update** button compares `PackageInfo.version` with
the manifest and downloads/installs the APK.

## Changelog

| Date | Version | Highlights |
| --- | --- | --- |
| 2026-12-10 | 0.12.553+569 | **Menu bawah berlabel & rail bisa diciutkan**: pill HP kini menampilkan **label 9 px** di bawah ikon (tinggi 58, avatar profil 13) sehingga Chat/Peta/Bisnis/Post/Profil tidak perlu ditebak, plus **tooltip** long-press; badge profil jadi **titik** (angka tetap untuk chat/pesanan); rail tablet dilebarkan ke **88 dp** (ikon 22/24) dengan tombol **ciutkan/perluas** (64 dp, ikon saja) dan tooltip per ikon. |
| 2026-12-10 | 0.12.552+568 | **Laporan bisnis lebih modern & siap tablet**: ringkasan diringkas jadi **4 kartu** (Order aktif, Hari ini, Pendapatan, Rating) + **chip status** Total/Baru/Aktif/Selesai/Batal (duplikasi dihapus), **grafik batang pendapatan** dengan toggle **7 h / 30 h**, total periode, **rata-rata/order**, jumlah pelanggan, dan tooltip per hari; **Tarik saldo** jadi tombol tonal; di tablet (≥900 dp) tampil **dua kolom** (ringkasan + ekspor PDF di kiri, grafik + tabel di kanan) dengan lebar maks 1100. |
| 2026-12-10 | 0.12.551+567 | **Tab Rating dirombak & siap tablet**: kartu ringkasan baru (rata-rata, bintang, jumlah) dengan **distribusi bintang 5→1** (bar bisa diketuk untuk filter), chip **Semua / Belum dibalas (n) / ★n / Semua bisnis**, baris ulasan padat (avatar, chip bisnis, bintang kecil, waktu, **Balas/Ubah balasan** inline, teks balasan), dan layout **dua kolom** di layar ≥900 dp (tab bar dibatasi 780 dp, daftar ulasan maks 860 dp). Backend `me/business-reviews` kini mengirim `distribution`, `unreplied`, `reviewer_avatar_media_id`/`reviewer_handle` serta filter `account_id`, `rating`, `replied`. Perbaikan crash: `TextEditingController` dialog balasan tidak lagi di-dispose sebelum animasi tutup selesai. |
| 2026-12-10 | 0.12.550+566 | **Filter akun bisnis & kontak lebih padat**: tab Akun mendapat chip **Semua / Aktif / Nonaktif** (empty state "Tidak ada usaha yang cocok."), sedangkan daftar **Kontak** dan hasil **Tambah kontak** dipadatkan (avatar 20, nama 13,5, @username 11, padding 7, tombol tambah 34). |
| 2026-12-10 | 0.12.549+565 | **Tab Akun bisnis hemat ruang**: baris akun dipadatkan ±55 dp (dari ±114), status jadi chip **Aktif · ⏱ 21 j** (hitungan tanpa detik), tipe/lokasi sejajar @handle, **saklar + menu ⋮** (Kelola barang/jasa, Pengaturan usaha, Verifikasi bisnis) di kanan, dan **seluruh baris bisa diketuk** menuju kelola. Tab bar Bisnis dirapatkan sehingga **Pesanan · Tawaran · Akun · Laporan · Rating** muat tanpa digeser, plus header **Akun (n)** dengan tombol **Tambah akun usaha**. |
| 2026-12-10 | 0.12.548+564 | **Kartu order Bisnis lebih padat & mudah dipindai**: label bisnis pindah jadi **chip** di samping status, status kini **chip berwarna** (hijau/primary/amber/merah), rating diringkas jadi **chip ★5**, harga di kanan atas baris chip, chip pembayaran sejajar jarak/waktu, dan padding kartu dipadatkan (±25% lebih pendek). Format uang diseragamkan lewat helper `formatMoney` → **Rp 42.000** (bukan lagi campuran `Rp 42000`/`IDR 42000`) di kartu order, header, riwayat, chat, dan laporan. |
| 2026-12-10 | 0.12.547+563 | **Akses cepat di profil**: chip **Ganti ke bisnis** (atau **Ganti akun**) tampil langsung di header bila pengguna punya >1 akun sehingga terlihat bahwa profil bisa berpindah ke akun bisnis, dan chip **+ Buat post** membuka pembuat post lalu memuat ulang profil. Semua dalam chip compact agar hemat ruang. |
| 2026-12-10 | 0.12.546+562 | **Profil lebih ringkas & informatif**: header dipadatkan (avatar 26, nama 16), chip **jumlah post**, chip **jenis bisnis** (bila ada), dan **Terverifikasi**; aksi (Riwayat order, Post disimpan, Ganti akun, Edit profil, Setelan) dipindah ke **menu ⋮** sehingga AppBar hanya bell + menu; grid post full-bleed dan empty state dengan ikon + petunjuk. Post lama yang file medianya hilang (5 media) dibersihkan. |
| 2026-12-10 | 0.12.545+561 | **Profil jadi tab sungguhan**: menu **Profil** di bottom nav/rail kini berpindah tab di dalam `IndexedStack` (bukan push route), sehingga **bottom navigation tetap terlihat**, tidak ada tombol kembali, dan status tab lain tetap hidup. |
| 2026-12-10 | 0.12.544+560 | **Sheet Chat baru hemat ruang**: tinggi maksimum 360 (dari 480), judul 16, tombol **Buat grup** kompak, kolom cari `isDense` 13 px, dan baris kontak dense (avatar 19, font 13,5/11, tombol panggilan 32). |
| 2026-12-10 | 0.12.543+559 | **Konfirmasi hapus jadi sheet ringkas**: dialog besar diganti bottom sheet berisi judul + dua baris kompak **Hapus untuk saya** dan **Hapus untuk semua** (tile dense, ~40 px), sehingga jauh lebih hemat ruang. |
| 2026-12-10 | 0.12.542+558 | **Dialog hapus pesan hemat ruang**: padding judul/isi/aksi dipadatkan, judul 17, isi 13, tombol **Batal / Hapus untuk saya / Hapus untuk semua** kompak (11,5 px, tinggi 36, padding 8–10) sehingga tidak menumpuk selebar dialog. |
| 2026-12-10 | 0.12.541+557 | **Font kutipan disamakan**: teks kutipan di bubble dan strip balasan sama-sama **11 px** (height 1,2) sehingga konsisten. |
| 2026-12-10 | 0.12.540+556 | **Kutipan balasan hemat ruang**: blok kutipan di bubble menjadi **satu baris** (nama: cuplikan, font 10, padding 6/2), dan strip balasan di atas input dipadatkan (padding 7/2, font 10–10,5). |
| 2026-12-10 | 0.12.539+555 | **Ikon balas/teruskan dibedakan**: **Balas** memakai panah kiri (`Icons.reply`), **Teruskan** memakai ikon balas yang **dicerminkan** (`Transform.flip(flipX: true)` pada `Icons.reply`) — sebelumnya keduanya memakai ikon yang sama. |
| 2026-12-10 | 0.12.538+554 | **Balas pesan**: menu tekan-lama mendapat **Balas**; muncul strip kutipan di atas kolom input (nama + cuplikan, tombol tutup), pesan terkirim membawa `reply_to_message_id` dan bubble menampilkan blok kutipan kecil di atas teks. Ketuk-area-pesan untuk menutup keyboard kini memakai `GestureDetector.onTap` (tidak mengganggu tekan-lama). |
| 2026-12-10 | 0.12.537+553 | **Menu pesan lebih hemat ruang**: baris emoji diperkecil (22 px, padding 5) dan opsi **Teruskan/Salin/Hapus** memakai list tile dense (tinggi ~40, font 13,5, padding 16) — sheet menu pesan jauh lebih pendek. |
| 2026-12-10 | 0.12.536+552 | **Poll sungguhan**: halaman **Buat poll** (pertanyaan, opsi dinamis 2–10, **Izinkan lebih dari satu jawaban**), pesan tipe `poll` disimpan sebagai JSON + tabel `sek_poll_vote`, kartu poll di chat menampilkan opsi, jumlah suara, bar, total, dan bisa **dipilih/diubah** (single/multiple) lewat `POST /messages/{id}/vote`; update live via WS `message.poll`, preview chat list "📊 pertanyaan". |
| 2026-12-10 | 0.12.535+551 | **Rilis APK garis rute & tile**: build **2551**, sha256 `68441bd…0337`, `available: true`. |
| 2026-12-10 | 0.12.535+551 | **Garis rute menempel panah**: polyline dimulai dari posisi pengguna yang diproyeksikan ke segmen terdekat (tanpa celah, tanpa sisa garis di belakang); tile peta memakai **fallback OSM** saat tile Google gagal (tidak ada area abu-abu kosong). |
| 2026-12-10 | 0.12.534+550 | **Rilis APK navigasi selesai otomatis**: tiba saat **≤20 m** dari tujuan (TTS + snackbar, lanjut ke tujuan berikutnya bila ada), rute baru otomatis saat **>30 m** keluar jalur; build **2550**, sha256 `60b9ac7…9c43`, `available: true`. |
| 2026-12-10 | 0.12.533+549 | **Rilis APK perbaikan rotasi**: arm64 signed (39,8 MB), `latest.json` build **2549**, sha256 `f7a4bb4…7d45`, endpoint `available: true`. |
| 2026-12-10 | 0.12.533+549 | **Perbaikan map berputar**: `_bearing()` mengembalikan **derajat** tetapi loop gerak memperlakukannya sebagai radian lalu dikali 180/π — itu penyebab peta berputar terus; kini rotasi memakai derajat langsung sehingga peta selalu mengarah sepanjang garis rute. |
| 2026-12-10 | 0.12.532+548 | **Rilis APK navigasi**: arm64 signed (~39,8 MB), `latest.json` build **2548**, sha256 `498472b…1e76`, endpoint `available: true`; memuat stabilisasi navigasi, lingkaran akurasi, dan pemilih rute alternatif. |
| 2026-12-10 | 0.12.531+547 | **Fitur navigasi gratis**: lingkaran akurasi GPS biru di sekitar panah, tombol **Rute alternatif** (ikon `alt_route`) membuka daftar rute OSRM (jarak · waktu · nama jalan) dan memilihnya, serta reroute otomatis berbasis jarak tegak lurus >50 m; semuanya memakai layanan gratis (OSRM/Google tiles/TTS). |
| 2026-12-10 | 0.12.530+546 | **Reroute berbasis off-route**: rute dihitung ulang hanya saat pengguna **>50 m dari garis rute** (jarak tegak lurus), bukan karena sudah 120 m dari titik awal — tidak lagi reroute berulang di jalan lurus. |
| 2026-12-10 | 0.12.529+545 | **Navigasi lebih stabil**: rotasi memakai bearing rute saat di jalur (GPS course hanya saat off-route, kecepatan ≥3 m/s, akurasi ≤35 m), deadband 1,2° + low-pass 0,7 s, kamera memakai `moveAndRotate` atomik, zoom dihaluskan, pusat layar memakai arah rotasi (bukan bearing rute) agar tidak goyang kiri-kanan, sampel akurasi >50 m diabaikan, dan **garis rute dipangkas di belakang panah** sehingga tidak tertinggal setelah berbelok. |
| 2026-12-09 | 0.12.528+544 | **Rilis APK**: build arm64 signed `sekitar-release.jks` (~39,8 MB), `latest.json` build **2544**, `byderr.apk` diperbarui (sha256 `3aa9a3f…9cd0`), endpoint `/api/v1/app/latest` `available: true`. |
| 2026-12-09 | 0.12.527+543 | **Foto tanpa bubble hijau + kolase**: pesan gambar tunggal tampil sebagai foto bersudut bulat tanpa panel bubble, dengan waktu **HH:mm** + centang di pojok kanan bawah; beberapa foto berurutan dari pengirim sama (≤60 detik) digabung menjadi **kolase 2×2** dengan overlay **+N** dan pemilih multi-foto (Tutup/Kirim). |
| 2026-12-09 | 0.12.526+542 | **Pilih banyak foto + kirim**: header galeri memakai tombol **✕ Tutup** berborder di kiri dan **Kirim (n)** di kanan; mengetuk foto hanya **memilih** (centang + border hijau), tidak langsung mengirim, dan tombol kirim mengirim semua foto terpilih sekaligus. |
| 2026-12-09 | 0.12.525+541 | **Header galeri tanpa judul**: saat panel diperbesar, header tebal dihapus — hanya tombol **✕ close** kecil di kiri atas (baris 38 px) dan grid galeri tetap menggulir di bawahnya. |
| 2026-12-09 | 0.12.524+540 | **Header Galeri + anti-kedip**: saat sheet diperbesar muncul **header tetap** (tombol tutup **X** + judul **Galeri**) dan grid galeri menggulir di bawahnya; thumbnail di-cache per aset + `gaplessPlayback` sehingga tidak berkedip saat sheet digeser; pegangan sheet kini bisa digeser langsung. |
| 2026-12-09 | 0.12.523+539 | **Grid opsi mengecil perlahan**: saat sheet lampiran ditarik ke atas, grid **Foto/Kamera/Lokasi/Kontak/File/Poll** menyusut & memudar bertahap (berdasarkan tinggi sheet), lalu muncul lagi saat sheet diperkecil. |
| 2026-12-09 | 0.12.522+538 | **Pegangan geser sheet kembali**: panel lampiran kembali menampilkan garis pendek (drag handle 40×4) di atas grid. |
| 2026-12-09 | 0.12.521+537 | **Galeri sheet bisa diperbesar**: sheet lampiran memakai `DraggableScrollableSheet` (awal 42%, bisa ditarik hingga 94%) dan grid galeri memuat **semua foto secara bertahap** (page 60, tambah saat scroll) dengan label **Foto terbaru**; thumbnail memakai cache photo_manager. |
| 2026-12-09 | 0.12.520+536 | **Sheet lampiran baru**: tombol **+** membuka grid 4 kolom berisi **Foto · Kamera · Lokasi · Kontak · File · Poll** (ikon berwarna, hemat ruang) plus **4 foto terbaru** dari galeri (photo_manager; izin READ_MEDIA_IMAGES). Kamera memakai image_picker; Kontak mengirim kartu teks nama+@handle; Poll berupa dialog pertanyaan+opsi yang dikirim sebagai teks bernomor. |
| 2026-12-09 | 0.12.519+535 | **Ikon lampiran jadi plus**: tombol paling kiri pada kolom pesan memakai ikon **+** (tetap membuka pilihan foto/file). |
| 2026-12-09 | 0.12.518+534 | **Panel share lokasi ringkas**: banner lokasi langsung di chat kini satu baris — ikon share, teks "Anda · N anggota", chip countdown, tombol stop dan peta (ikon) dengan tinggi ±36 px; panel jumlah anggota di peta grup juga menjadi pill ringkas yang bisa diketuk untuk membuka daftar anggota aktif. |
| 2026-12-09 | 0.12.517+533 | **Anggota aktif peta lengkap**: baris menampilkan **foto profil**, **titik online** di pojok kanan atas foto, dan **@username · waktu update** di bawah nama; backend `live_locations` menambahkan `handle` akun personal. |
| 2026-12-09 | 0.12.516+532 | **Foto profil di Anggota aktif peta**: halaman anggota aktif peta menampilkan **foto profil** (dari `avatar_media_id`) dengan **titik status** hijau di pojok kanan atas; backend `live_locations` kini menyertakan `avatar_media_id` akun personal. |
| 2026-12-09 | 0.12.515+531 | **Daftar anggota aktif peta = halaman baru**: tombol daftar anggota di **Peta grup** membuka halaman `GroupMapMembersScreen` (judul **Anggota aktif (n)** di kiri, baris full-bleed: avatar inisial, nama/Kamu, waktu update, tombol rute) dan mengembalikan pilihan untuk fokus marker atau membuka rute. Pemisahan daftar anggota Info grup dibatalkan (kembali inline). |
| 2026-12-09 | 0.12.514+530 | **Highlight pencarian anggota**: nama dan `@username` pada hasil pencarian sheet Tambah anggota diberi highlight (`HighlightText`) untuk kata yang diketik, baik pencarian nama maupun @username. |
| 2026-12-09 | 0.12.513+529 | **Sheet anggota rapi**: baris anggota memakai padding kiri **16** (sejajar tepi kolom pencarian), ikon tambah digeser ke kiri (padding kanan 22), dan akhiran tipe "• Pribadi" dihapus — hanya `@username`. |
| 2026-12-09 | 0.12.512+528 | **Tombol tambah tidak mepet kanan**: tombol **Tambah anggota** di Info grup diberi jarak kanan 10 px dan ikon tambah pada sheet anggota memakai padding kanan 12 px. |
| 2026-12-09 | 0.12.511+527 | **Tambah anggota & daftar anggota full-bleed**: judul "Tambah anggota" dan label seksi dihapus, baris kontak memakai nama + @username tanpa jarak, daftar penuh lebar tanpa card/margin dan teks digeser ke kiri; daftar anggota Info grup juga full-bleed dengan divider, header "Anggota" dihapus dan tombol **Tambah anggota** di kanan. |
| 2026-12-09 | 0.12.510+526 | **Status anggota tanpa teks**: label Online/Offline dihapus; status realtime hanya ditampilkan sebagai **titik** di pojok kanan atas foto profil anggota (hijau/abu-abu). |
| 2026-12-09 | 0.12.509+525 | **Anggota grup bergaya kontak**: daftar anggota menampilkan **foto profil asli**, **@username** di bawah nama (bukan label peran), serta **badge Online/Offline** berwarna; backend `member_payload` kini mengirim `is_online` dari presence/lokasi/aktivitas perangkat. |
| 2026-12-09 | 0.12.508+524 | **Dialog ganti nama rapi**: tombol **Batal** dan **Simpan** sejajar dalam satu baris (bukan menumpuk selebar dialog), dengan padding aksi 16/0/12/8 dan tombol kompak 40 px. |
| 2026-12-09 | 0.12.507+523 | **Info grup hemat ruang**: kartu lokasi memakai `SwitchListTile` dense dengan subtitle 2 baris, peringatan realtime jadi satu baris (ikon + teks + tombol **Buka Setelan** rapat), daftar anggota dense (avatar 16, padding 12/4), dan tombol **Keluar grup** tinggi 44. |
| 2026-12-09 | 0.12.506+522 | **Nama grup + pensil menempel**: ikon pensil kini tepat di samping kanan nama grup (bukan di ujung baris), dan jumlah anggota langsung di bawah nama tanpa jarak tambahan. |
| 2026-12-09 | 0.12.505+521 | **Info grup hemat ruang**: judul AppBar digeser ke kiri (`titleSpacing: 0`), dan kartu profil grup kini satu baris — **foto di kiri**, nama grup + jumlah anggota di kanan, dengan tombol **pensil** di pojok kanan atas nama untuk mengganti nama (tombol "Ganti nama" besar dihapus). |
| 2026-12-09 | 0.12.504+520 | **Judul Kontak ikut ke kiri**: AppBar halaman Kontak juga memakai `titleSpacing: 0`, konsisten dengan Tambah kontak dan Kontak diblokir. |
| 2026-12-09 | 0.12.503+519 | **Judul + ikon header lebih ke kiri**: AppBar halaman **Tambah kontak** dan **Kontak diblokir** memakai `titleSpacing: 0` sehingga ikon dan judul lebih dekat ke tombol kembali. |
| 2026-12-09 | 0.12.502+518 | **Tombol blokir di header lebih ke kanan**: kedua aksi header Kontak memakai `visualDensity` compact, padding 4, lebar min 34, dan `actionsPadding` kanan 4 sehingga ikon blokir lebih dekat ke tepi kanan. |
| 2026-12-09 | 0.12.501+517 | **Jumlah kontak di judul**: AppBar menampilkan **Kontak (n)** dan **Kontak diblokir (n)** sesuai jumlah baris yang dimuat. |
| 2026-12-09 | 0.12.500+516 | **Pesan pendek rata bawah**: untuk percakapan dengan < 40 pesan, daftar pesan memakai `shrinkWrap` + `Align(bottomCenter)` sehingga pesan muncul dari bawah (menempel di atas kolom input), bukan menggantung di atas; percakapan panjang tetap memakai daftar normal. |
| 2026-12-09 | 0.12.499+515 | **Ikon panggilan sedikit lebih besar**: ikon telepon/video dinaikkan dari 20 ke **22** px (tombol 30 px), tetap rapat di kanan header. |
| 2026-12-09 | 0.12.498+514 | **Placeholder input chat jelas**: hint "Tulis pesan…" diberi `hintStyle` eksplisit (14 px, onSurfaceVariant 0.75) agar selalu terbaca; hint memang tersembunyi bila kolom berisi teks/draft (mis. spasi sisa). |
| 2026-12-09 | 0.12.497+513 | **Ketuk area pesan menutup keyboard**: area daftar pesan dibungkus `Listener` yang memanggil `unfocus()` saat disentuh, sehingga keyboard turun bila mengetuk di luar kolom input. |
| 2026-12-09 | 0.12.496+512 | **Input chat lebih ringkas**: padding kolom pesan 12/8 (isDense, font 14), tombol lampiran & bisnis 32x40 dengan ikon 20, tombol kirim 38 px (ikon 18), dan padding bar bawah 8/4/8/8. |
| 2026-12-09 | 0.12.495+511 | **Bubble chat seimbang**: padding dalam bubble diubah dari `13/10/13/7` menjadi `13/9/13/9`, sehingga ruang atas dan bawah teks pesan (mis. "test") sama. |
| 2026-12-09 | 0.12.494+510 | **Titik tiga agak ke kiri**: `actionsPadding` header chat diberi jarak kanan 8 px sehingga tombol menu tidak menempel ke tepi. |
| 2026-12-09 | 0.12.493+509 | **Grup tanpa tombol telepon**: header chat grup hanya menampilkan tombol **video** dan menu (panggilan suara grup tidak didukung); chat personal tetap punya tombol telepon. |
| 2026-12-09 | 0.12.492+508 | **Jarak ikon header pas**: tombol telepon/video/menu tetap 28 px, dengan jarak 4 px antar tombol sehingga tidak terlalu rapat namun tetap dekat ke tepi kanan. |
| 2026-12-09 | 0.12.491+507 | **Ikon panggilan sangat rapat**: tombol telepon/video dibungkus `SizedBox(width: 28)` dengan `constraints: BoxConstraints()` dan padding 0, tombol menu juga 28 px — ketiganya rapat ke tepi kanan header. |
| 2026-12-09 | 0.12.490+506 | **Ikon panggilan lebih ke kanan**: `actionsPadding` header chat jadi 0, padding ikon telepon/video 3 (lebar min 32), dan tombol menu tanpa padding dengan ikon 20 — kelompok tombol telepon/video lebih merapat ke tepi kanan. |
| 2026-12-09 | 0.12.489+505 | **Chip filter rata kiri sebenarnya**: penyebab chip tampak menjorok adalah `Column` filter yang default-nya `center`; kini memakai `CrossAxisAlignment.stretch` sehingga baris chip mulai dari tepi kiri (sejajar awal kolom filter). |
| 2026-12-09 | 0.12.488+504 | **Chip filter sejajar kolom cari**: baris chip memakai padding horizontal **10** yang sama dengan kolom pencarian, sehingga chip pertama rata kiri dengan tepi kolom cari. |
| 2026-12-09 | 0.12.487+503 | **Chip filter menempel kiri**: baris chip filter chat disejajarkan rata tepi kiri (container tanpa padding kiri/kanan), sementara kolom pencarian tetap memakai padding 10 px. |
| 2026-12-09 | 0.12.486+502 | **Padding chip filter seimbang**: ikon dipindah ke dalam label chip (bukan `avatar`) dengan jarak 4 px ke teks dan padding kiri/kanan 9 px, sehingga ruang di kiri ikon tidak lebih lebar dari teks di kanan. |
| 2026-12-09 | 0.12.485+501 | **Spinner tarik-segarkan di bawah filter**: `RefreshIndicator` daftar pesan memakai `edgeOffset` setinggi filter, jadi indikator loading muncul **di bawah** chip filter (tidak lagi tergambar di belakang tombol filter). |
| 2026-12-09 | 0.12.484+500 | **Pesan error dibungkus kartu**: widget baru `InlineMessage` menampilkan pesan (mis. "Tidak dapat menambahkan akun Anda sendiri.", galat daftar Kontak/pesan) dalam kartu berlatar lembut + ikon, menggantikan teks merah telanjang. |
| 2026-12-09 | 0.12.483+499 | **Hasil pencarian Tambah kontak full-bleed**: baris hasil kini **penuh lebar tanpa margin samping/radius**, memakai divider antar baris (bukan di bawah judul "Hasil pencarian"), dan label **"Online"** di bawah @username dihapus (status tetap lewat titik hijau/abu di avatar). |
| 2026-12-09 | 0.12.482+498 | **Header chat dirapikan**: panah `chevron_right` di kanan nama grup dihapus, dan tombol **telepon/video/menu** dibuat kompak (`visualDensity` compact, padding 5, `actionsPadding` 2) sehingga lebih merapat ke tepi kanan. |
| 2026-12-09 | 0.12.481+497 | **Reaksi sedikit transparan**: latar chip reaksi memakai alpha **0.92** dari biru muda/tua (hampir solid, hanya sedikit tembus pandang). |
| 2026-12-09 | 0.12.480+496 | **Reaksi biru solid**: latar chip reaksi tidak lagi transparan — biru muda `#DCEAFE` (mode terang) / biru tua `#1E3A8A` (mode gelap) dengan border `#93C5FD`/`#3B82F6` dan angka biru `#1D4ED8` (terang) / `#DBEAFE` (gelap). |
| 2026-12-09 | 0.12.479+495 | **Posisi reaksi final**: chip reaksi kembali menempel di tepi bawah bubble seperti semula (menimpa sedikit sudut bubble) namun digeser **7 px lebih ke bawah**, tetap dengan latar biru transparan, sehingga teks/isian bubble tidak tertutup. |
| 2026-12-09 | 0.12.478+494 | **Reaksi di bawah bubble**: chip reaksi tidak lagi menutupi teks pesan — dirender di **bawah bubble** (menempel sedikit ke atas) dengan latar **biru transparan** (`#2563EB` alpha 0.16 terang / 0.32 gelap), border biru, dan jumlah berwarna biru. |
| 2026-12-09 | 0.12.477+493 | **Menu popup lebih rapat**: semua menu titik-tiga (daftar pesan, ruang chat, Kontak, Log Telepon, komentar, detail post, feed, kelola bisnis) memakai item setinggi **40** dengan padding horizontal 12, dan `popupMenuTheme.menuPadding` vertikal 4 — jarak antar menu atas-bawah tidak lagi lebar. |
| 2026-12-09 | 0.12.476+492 | **Chip filter berikon**: chip **Semua · Personal · Grup · Bisnis** di daftar pesan memakai ikon (chat, orang, grup, toko) berwarna sesuai status terpilih; baris chip memakai `Wrap` sehingga keempat chip muat tanpa terpotong di layar sempit. |
| 2026-12-09 | 0.12.475+491 | **Highlight filter daftar pesan**: saat mengetik di filter, nama percakapan dan preview pesan yang cocok di-highlight (tebal + warna primary + latar lembut) memakai `HighlightText`; gaya highlight default sekarang juga berlatar tipis sehingga terlihat jelas di teks judul yang sudah tebal, termasuk di Kontak. |
| 2026-12-09 | 0.12.474+490 | **FAB chat benar-benar diam saat keyboard**: `HomeShell` juga memakai `resizeToAvoidBottomInset: false` untuk tab Chat & Peta (bukan hanya daftar pesannya), sehingga tombol **Log Telepon/Kontak/+** tidak lagi terangkat mengikuti keyboard — posisinya tetap (tertutup keyboard). |
| 2026-12-09 | 0.12.473+489 | **Filter chat: chip hilang saat fokus & FAB tidak terbawa keyboard**: daftar pesan memakai `resizeToAvoidBottomInset: false` sehingga FAB Log/Kontak/+ tetap di posisinya saat keyboard muncul, dan chip **Semua/Personal/Grup/Bisnis** disembunyikan saat kolom cari fokus lalu muncul lagi setelah unfokus (kolom cari tetap di atas). |
| 2026-12-09 | 0.12.472+488 | **Sheet Chat baru lebih rapat**: pegangan geser digambar sendiri (4 px) dan jarak judul **Chat baru** + tombol **Buat grup** ke atas dikurangi, sehingga judul dan tombol naik dan sheet lebih ringkas. |
| 2026-12-09 | 0.12.471+487 | **Ikon di judul Tambah kontak**: AppBar halaman Tambah kontak kini menampilkan ikon `person_add_alt_1` di samping judul, konsisten dengan judul Kontak dan Kontak diblokir. |
| 2026-12-09 | 0.12.470+486 | **Blokir lebih ringkas**: tombol **Blokir**/**Buka blokir** di dialog memakai ikon (`block`/`lock_open`) dengan tombol kompak; halaman **Kontak diblokir** memakai baris rapat (dense, avatar 20, tanpa padding daftar/margin ekstra) seperti daftar Kontak. |
| 2026-12-09 | 0.12.469+485 | **Blokir pengguna person-level**: tombol **Kontak diblokir** (ikon `block`) di header Kontak membuka daftar blokir dengan aksi **Buka blokir**; menu titik tiga di Kontak, daftar pesan, dan ruang chat mendapat **Blokir pengguna** (dialog konfirmasi). Backend memblokir **semua akun** milik kedua pengguna (personal + bisnis) sehingga chat bisnis memblokir akun personal pemiliknya; percakapan/ kontak dari akun terblokir disembunyikan, daftar menyegarkan lewat `blockedAccountsRevision`. |
| 2026-12-09 | 0.12.468+484 | **Titik status di Kontak**: baris kontak dan hasil pencarian Tambah Kontak kini **selalu** menampilkan titik status di avatar — hijau saat akun online, abu-abu saat offline (sebelumnya titik disembunyikan total bila offline); badge **Baru** dipindah ke baris @username agar nama tidak terpotong. |
| 2026-12-09 | 0.12.467+483 | **Tambah kontak nonaktif bila sudah tersimpan**: hasil pencarian Tambah Kontak memuat daftar kontak lebih dulu, sehingga akun yang sudah ada menampilkan tombol nonaktif **"Sudah di kontak"** (ikon centang) alih-alih tombol Tambah; tombol kembali aktif otomatis setelah kontak dihapus. |
| 2026-12-09 | 0.12.466+482 | **Highlight hasil pencarian kontak**: widget baru `HighlightText` menebalkan + mewarnai primary bagian teks yang cocok di daftar Kontak (nama & @username) dan di hasil pencarian Tambah Kontak; badge **Baru** disembunyikan saat filter aktif agar nama tidak terpotong. |
| 2026-12-09 | 0.12.465+481 | **Tambah kontak langsung terlihat**: setelah **Tambah** ditekan, aplikasi kembali ke daftar kontak, menghapus filter, memuat ulang, lalu menaruh kontak baru **paling atas** dengan latar sorotan dan badge **Baru** (60 detik). Hasil pencarian menyembunyikan akun sendiri dan menampilkan pesan "Tidak dapat menambahkan akun Anda sendiri." alih-alih gagal diam-diam. |
| 2026-12-09 | 0.12.464+480 | **Pesan "akun tidak ditemukan" profesional**: Tambah Kontak menampilkan kartu ringkas (ikon, judul, chip `@username` yang dicari, dan petunjuk) alih-alih teks merah, baik saat server membalas 404 maupun hasil kosong; keadaan kosong pencarian di sheet **Chat baru** juga memakai ikon + judul + petunjuk yang sama. |
| 2026-12-09 | 0.12.463+479 | **Username hanya perlu diketik sekali**: kolom username di Tambah Kontak, Registrasi, Edit Profil, dan Username Bisnis tidak lagi memakai ikon `@` ganda — hanya satu awalan `@` dekoratif; di Tambah Kontak karakter `@` ditolak saat mengetik dan pencarian menerima username dengan/tanpa `@`, dengan teks bantuan "Masukkan username lengkap, misalnya aska.development". |
| 2026-12-09 | 0.12.462+478 | **Filter Kontak seperti daftar pesan**: kolom filter Kontak memakai `AppSearchField` + `searchFocusMode`; saat fokus, AppBar & FAB "Tambah" hilang dan filter naik ke atas dengan ikon panah kembali, saat unfokus kembali normal. Judul "Kontak" diberi ikon kontak, dan tombol **Tambah** dipindah dari FAB ke header (ikon `person_add`). |
| 2026-12-09 | 0.12.461+477 | **Cache gambar permanen selektif**: `AppNetworkImage` menyimpan **foto profil** dan **gambar chat** ke disk (`files/img_cache`, per pengguna, cap 150 MB) dan menghapusnya saat pesan dihapus (untuk saya/semua), chat dibersihkan, atau percakapan dihapus; **gambar post/feed tidak** disimpan permanen (hanya cache memori). |
| 2026-12-09 | 0.12.460+476 | **Header dihapus di tab utama**: AppBar (logo+judul) dihapus untuk Chat, Peta, Bisnis, dan Post; body memakai `SafeArea(top: true)` agar konten tidak menempel status bar. Aksi penting tetap di tombol floating (order/rute) dan Profil tetap punya AppBar sendiri. |
| 2026-12-09 | 0.12.459+475 | **Tombol order & rute floating 3D**: dua aksi penting (Order aktif & Rute aktif) kini menjadi tombol floating besar berikon 3D (`assets/icons/floating/`, animasi denyut) yang muncul di semua tab, bisa **digeser**, dengan badge order; tombol order/rute/update di header dihapus (update lewat Setelan). Header kini hanya logo+judul. |
| 2026-12-09 | 0.12.458+474 | **Profil pakai foto + badge tipe bisnis**: ikon Profil di menu bawah kini memakai foto akun aktif (`AccountTypeAvatar`, radius 16) dan menampilkan **badge tipe bisnis** saat akun aktif adalah bisnis; badge notifikasi belum dibaca tetap tampil di atasnya. |
| 2026-12-09 | 0.12.457+473 | **Log Telepon → FAB, Profil → menu utama**: tab **Log Telepon** diganti tab **Profil** (dengan badge notifikasi belum dibaca) di bottom nav/rail; **Log Telepon** dipindah ke FAB teratas di atas **Kontak** dan **+**, dengan badge panggilan tak terjawab; avatar profil di header dihapus. FAB (Log/Kontak/+) tetap bisa digeser. |
| 2026-12-09 | 0.12.456+472 | **Notifikasi pindah ke Profil**: ikon lonceng (dengan badge) dihapus dari header utama dan dipindah ke **AppBar halaman Profil**; ikon aksi Profil dibuat kompak agar judul "Profil" tidak terpotong. |
| 2026-12-09 | 0.12.455+471 | **Kontak & tambah pesan sebagai FAB geser**: tombol **Kontak** dipindah dari header ke atas tombol **+ (Chat baru)** sebagai dua `FloatingActionButton.small` yang **bisa digeser** (drag) di halaman Chat; ikon Kontak di header dihapus. |
| 2026-12-09 | 0.12.454+470 | **Ikon Material + tab aktif membesar**: eksperimen ikon 3D dihapus; tab bawah memakai ikon Material, dan ikon tab **terpilih membesar (AnimatedScale 1.22)** di HP & rail tablet. Tombol **Chat baru** dikecilkan menjadi tombol **plus** (`FloatingActionButton.small`). Debug build kini ditandatangani kunci rilis agar `flutter run`/hot reload bisa menimpa build release. |
| 2026-12-09 | 0.12.453+469 | **Ikon 3D tanpa kotak & membesar**: tab bawah memakai glyph 3D berwarna transparan (tanpa squircle), ukuran 32 dp, dan **membesar (AnimatedScale 1.15)** saat tab aktif di HP maupun rail tablet. Aset 5 PNG 192px (~192 KB). |
| 2026-12-09 | 0.12.451+467 | **Ikon menu bawah 3D**: tab Chat/Peta/Post/Panggilan/Bisnis memakai ikon 3D squircle berwarna (mirip Gojek) dari `assets/icons/nav/` (5 PNG 192px, total ~216 KB) di `NavigationBar` HP dan `NavigationRail` tablet; badge unread/missed/order aktif dan denyut Bisnis tetap ada. |
| 2026-12-08 | 0.12.450+466 | **APK lebih kecil**: release memakai **R8** (`isMinifyEnabled`/`isShrinkResources`) + `--obfuscate`/`--split-debug-info`; arm64 turun **46,6 MB → 39,3 MB**. Keep rules WebRTC/CallKit di `android/app/proguard-rules.pro` (Jitsi SDK sudah tidak dipakai). |
| 2026-12-08 | 0.12.449+465 | **Optimalisasi**: payload broadcast memakai cache akun per request (kurangi N+1), tidak query `sek_payment` untuk `mencari/ditahan`, `nearby` satu respons; daftar chat men-throttle query penanda order aktif (maks tiap 15 detik, force saat event order). |
| 2026-12-08 | 0.12.448+464 | **Preview chat kosong**: percakapan tanpa pesan menampilkan “Belum ada pesan” dengan warna pudar + font miring, dan titik tengah/waktu disembunyikan. |
| 2026-12-08 | 0.12.447+463 | **Badge Bisnis ikut selesai**: `HomeShell` memuat ulang `_loadBusinessOrders` saat `broadcast.updated` dan pada `chatOrdersRefreshTick`, dan badge hanya menghitung status aktif (`ditugaskan/menuju_pickup/diambil/mengantar`) sehingga tawaran ditahan/selesai tidak memicu badge. |
| 2026-12-08 | 0.12.446+462 | **Kartu order chat tanpa klik**: `_BroadcastOrderCard` tidak lagi membungkus kartu dengan `GestureDetector`; interaksi hanya lewat tombol di kartu, halaman status tetap dipakai untuk order sebelum ada driver. |
| 2026-12-08 | 0.12.445+461 | **Hapus chat ditutup saat order aktif**: menu **Hapus percakapan** tidak muncul di daftar chat jika percakapan masih punya order aktif (`_activeOrderConversations`), agar kartu order tetap bisa diakses hingga selesai. |
| 2026-12-08 | 0.12.444+460 | **Hapus percakapan & konfirmasi lunas tunai**: menu daftar chat non-grup kembali punya **Hapus percakapan** (DELETE, sembunyikan untuk pengguna), dan tombol **Lunas tunai** (kartu Bisnis & chat) meminta konfirmasi sebelum menandai lunas. |
| 2026-12-08 | 0.12.442+458 | **Peta pelacakan & Rute Bisnis**: `OrderTrackScreen` menampilkan nama **akun bisnis driver** (payload `driver`) dan ikon kendaraan sesuai order (motor/mobil/kurir); di Bisnis tombol **Rute** selalu tampil — order aktif → DirectionsScreen, selesai → OrderTrackScreen (seperti order chat). |
| 2026-12-08 | 0.12.441+457 | **Animasi order & Jalur pemesan**: tombol **Jalur** di kartu chat pemesan membuka peta pelacakan/status (bukan DirectionsScreen); penanda order aktif di daftar chat memakai badge kuning berdenyut (`_ActiveOrderIcon`), dan ikon daftar order di header selalu berdenyut saat ada order aktif (`_PulsingIcon`). |
| 2026-12-08 | 0.12.440+456 | **Tawaran dari semua akun driver**: tab Tawaran memuat `broadcast/nearby` untuk setiap akun driver milik pengguna lalu menggabungkannya (dedup), dan hold/ambil memakai header akun yang tipe kendaraannya cocok (motor/mobil/kurir), sehingga pemilik akun motor+mobil melihat tawaran keduanya. |
| 2026-12-08 | 0.12.439+455 | **Satu bisnis per tipe driver**: dropdown tambah bisnis menyembunyikan tipe driver yang sudah dimiliki (motor/mobil/kurir), dan `Sek_accounts::create_account` menolak tipe driver ganda untuk satu pengguna. |
| 2026-12-08 | 0.12.438+454 | **Kartu riwayat seragam + Bayar**: kartu driver otomatis di riwayat tidak lagi menampilkan ikon/label “Cari driver otomatis” (pakai nama + @handle driver dari payload `driver`), **Jalur** memakai DirectionsScreen/OrderTrackScreen yang sama seperti order chat, dan tombol **Bayar** muncul bila belum lunas (broadcast via `ORDER kind=broadcast`, chat via `chat-orders/{id}/pay`). |
| 2026-12-08 | 0.12.437+453 | **Riwayat order pemesan menyatu**: order chat dan driver otomatis digabung dalam satu daftar urut waktu (tanpa seksi terpisah), kartu driver otomatis memakai gaya yang sama (avatar, chip status, jarak, Chat/Jalur, Beri penilaian), dan order marketplace tetap di bawah. |
| 2026-12-08 | 0.12.436+452 | **Lunas tunai untuk order chat & dark mode**: tombol **Lunas tunai** muncul pada order chat `selesai`/`disetujui` yang belum lunas (endpoint `POST /chat-orders/{id}/payment`, driver-only, mencatat komisi); tombol memakai hijau terang + latar lembut di dark mode agar jelas. |
| 2026-12-08 | 0.12.435+451 | **Lunas tunai & komisi**: kartu Pesanan driver otomatis punya tombol **Lunas tunai** (ikon) sejajar Selesai/Batal, hanya saat belum lunas (hilang bila sudah transfer/pending); **Rute** disembunyikan untuk order selesai; baris alamat awal→tujuan dihapus; job selesai memotong komisi (fee rule 2% maks Rp2.000) yang tampil sebagai pendapatan bersih di laporan dan masuk saldo/pencairan driver (`sek_broadcast_job.platform_fee/payout_status`). |
| 2026-12-08 | 0.12.433+449 | **Kartu chat hilang saat selesai**: `ChatRoomScreen` menangani `broadcast.updated` di luar filter conversation (event kanal user) dan `_BroadcastOrderCard` memanggil `onChanged` setelah aksi, sehingga kartu langsung hilang dari chat pemesan begitu order selesai/batal; server juga memancarkan `broadcast.updated` ke driver. |
| 2026-12-08 | 0.12.432+448 | **Ikon order aktif berdenyut**: penanda 🧾 di daftar chat memakai `_ActiveOrderIcon` (ScaleTransition 0.8–1.2, 900 ms) yang hanya beranimasi saat tab Chat aktif untuk menghemat baterai. |
| 2026-12-08 | 0.12.431+447 | **Tanda order aktif di daftar chat**: `ChatListScreen` memuat `me/chat-orders` (requester + driver) dan `broadcast/requester|mine`, lalu menandai percakapan yang punya order aktif dengan ikon **🧾 Order aktif** (kuning) di depan nama; ikon ikut berubah lewat `chat_order.updated`/`broadcast.updated`/`order.updated`. |
| 2026-12-08 | 0.12.430+446 | **Bayar order driver otomatis**: pemesan mendapat tombol **Bayar** (Duitku) seperti order chat di kartu chat dan layar status; server `POST /broadcast/{id}/pay` membuat intent, callback menandai `sek_broadcast_job.payment_status='paid'` (transfer), dan `broadcast.updated` menyegarkan kartu. `sek_payment` mendapat `job_id`. |
| 2026-12-08 | 0.12.429+445 | **Jalur pemesan setara order chat**: tombol **Jalur** pada kartu driver otomatis membuka `DirectionsScreen` (rute jemput → tujuan, tombol lanjut) saat aktif dan `OrderTrackScreen` (posisi driver + rute) setelah selesai, sama seperti aksi peta pada order chat. |
| 2026-12-08 | 0.12.428+444 | **Pemesan: dua kolom & status akurat**: klik order di header memakai `openConversationRequest` (dua kolom di tablet, push di HP) seperti order peta; label `ditugaskan`/`menuju_pickup` menjadi **Sedang dijemput** (ride)/**Menuju lokasi** (delivery) dan `mengantar` **Dalam perjalanan/Mengantar**; subtitle daftar order header memakai `broadcastStatusLabel` (bukan teks tetap), `BroadcastStatusScreen` mendengar `broadcast.updated`, dan transisi saat **Lanjut antar** mengisi `to_pickup → picked → delivering` agar status pemesan ikut berubah. |
| 2026-12-08 | 0.12.427+443 | **Order langsung ada di Pesanan**: setelah **Lanjut ambil**, `chatOrdersRefreshTick` dipicu sehingga daftar Pesanan memuat `broadcast/mine`; tab **Pesanan** juga memuat ulang setiap kali dipilih sehingga job yang baru diambil langsung terlihat. |
| 2026-12-08 | 0.12.426+442 | **Rating otomatis driver otomatis**: saat job `selesai`, pemesan mendapat dialog rating otomatis (bintang + catatan, “Nanti”, maks 2 pengingat) seperti order chat, dipicu `broadcast.updated` dan dipindai di `_loadPendingRatings` (`broadcast/requester`), lalu dikirim ke `broadcast/{id}/rate`. |
| 2026-12-08 | 0.12.425+441 | **Kartu driver otomatis seperti order chat**: kartu tidak lagi dikirim sebagai pesan `broadcast_order`; `ChatRoomScreen` memuatnya via `GET /conversations/{id}/broadcasts` dan merender lebar penuh di ujung daftar seperti `_chatOrderCard`, sehingga preview chat list tidak pernah menampilkan JSON dan kartu tidak masuk riwayat pesan. |
| 2026-12-08 | 0.12.424+440 | **Preview chat list tanpa JSON**: `messagePreview` menangani tipe `broadcast_order` dengan label **🚕 Order driver otomatis** (bukan `body` JSON), dan pencarian chat list memakai preview yang sama. |
| 2026-12-08 | 0.12.423+439 | **Sisi pemesan setara**: kartu `broadcast_order` untuk pemesan memakai desain yang sama dan menampilkan **Jalur**, **Batal**, serta tombol **Beri penilaian** saat order selesai (rating langsung dari kartu chat, sama seperti order chat). |
| 2026-12-08 | 0.12.422+438 | **Konsistensi kartu chat**: margin/padding kartu `broadcast_order` disamakan dengan kartu order chat (10,6,10,8 dalam bingkai 12,8,12,0) sehingga tata letak, chip status, harga, badge, dan tombol identik. |
| 2026-12-08 | 0.12.421+437 | **Kartu chat driver benar-benar setara**: baris alamat awal → tujuan dihapus dari kartu `broadcast_order` agar sama dengan kartu order chat (chip status, jarak/waktu, harga, badge bayar, rating, tombol Jalur/Rute/Selesai/Batal). |
| 2026-12-08 | 0.12.420+436 | **Kartu chat driver otomatis setara order chat**: kartu `broadcast_order` memakai desain kartu order chat (chip status berwarna, jarak/waktu, rute, harga, badge **Sudah dibayar**, rating) dengan tombol **Jalur/Rute**, **Selesai**, dan **Batal** bergaya sama. |
| 2026-12-08 | 0.12.419+435 | **Tawaran tanpa CallKit & kartu chat setara**: tawaran baru tidak lagi memicu CallKit; kartu driver otomatis di Pesanan hanya **Selesai/Batal**; kartu `broadcast_order` di chat dirender **lebar penuh** seperti order chat (Rute/Selesai/Batal + konfirmasi), dan kolom/CHECK `sek_message.type` diperluas agar pesan kartu benar-benar tersimpan. |
| 2026-12-08 | 0.12.418+434 | **Card chat terlihat di pemesan**: server memancarkan `conversation.revived` ke pemesan & driver saat percakapan order dibuat sehingga daftar chat memuat ulang; tombol **Lanjut antar** menyetel status `picked` lalu `delivering`; aksi **Selesai/Batal** di kartu chat memakai dialog konfirmasi seperti order chat. |
| 2026-12-08 | 0.12.417+433 | **Lanjut ambil idempoten**: `accept` mengembalikan job yang sudah ditugaskan ke driver yang sama (tidak lagi `driver_busy` saat tombol ditekan dua kali), dan tab Tawaran selalu memuat ulang setelah aksi gagal sehingga tawaran yang sudah diambil hilang. |
| 2026-12-08 | 0.12.416+432 | **Paritas lanjutan driver otomatis**: rating job dicerminkan ke `sek_review` (menghitung rating akun driver), tombol **Peta rute lengkap** membuka `OrderTrackScreen` (rute + posisi driver), dan kartu order di chat punya aksi **Menuju lokasi/Sudah dijemput-Diambil/Mengantar/Selesai** serta **Batal** langsung dari chat. |
| 2026-12-08 | 0.12.415+431 | **Laporan & badge driver otomatis**: `_loadSummary` menggabungkan `broadcast/mine` (status dinormalisasi, harga), sehingga pendapatan/status/PDF dan badge order aktif ikut menghitung order driver otomatis. |
| 2026-12-08 | 0.12.414+430 | **Status ride vs delivery & kartu chat**: label status memakai `broadcastStatusLabel` (`Sudah dijemput`/`Dalam perjalanan` untuk ride, `Sudah diambil`/`Mengantar` untuk delivery), tombol aksi mengikuti; server memancarkan `broadcast.card` dan `ChatRoomScreen` memuat ulang pesan sehingga kartu order muncul walau chat sudah terbuka. |
| 2026-12-08 | 0.12.413+429 | **Paritas order driver otomatis**: tombol aksi Pesanan memakai gaya `TextButton.icon` order chat; **Rute** memakai alur jemput → antar (nextTarget + tombol lanjut) dan memperbarui status; kartu order selalu dikirim ke chat meski percakapan sudah ada; riwayat cari driver tampil di **Riwayat order** profil; mengetuk order di header membuka **chat driver**. |
| 2026-12-08 | 0.12.412+428 | **Kartu chat live & CallKit bersih**: kartu `broadcast_order` di chat memuat status terbaru tiap 8 detik lewat `GET /broadcast/{id}`; tab Tawaran menutup layar CallKit (`endCall('order-<id>')`) untuk tawaran yang sudah diambil/kedaluwarsa. |
| 2026-12-08 | 0.12.411+427 | **Kartu order di chat**: pesan `broadcast_order` berisi `job_id`, rute, harga; `ChatRoomScreen` merender kartu order (bukan teks biasa) dan mengetuknya membuka `BroadcastStatusScreen` dengan status terbaru. |
| 2026-12-08 | 0.12.410+426 | **CallKit tawaran driver otomatis**: push tawaran memakai `kind=broadcast_offer` + `job_id`; aplikasi menampilkan layar CallKit penuh (rute, OK) di background/foreground, dan menekan OK membuka tab Bisnis/Tawaran serta memuat ulang daftar. |
| 2026-12-08 | 0.12.409+425 | **Pembayaran driver otomatis**: `payment_method/status` pada `sek_broadcast_job`; badge **Tunai · Lunas/Belum dibayar** di kartu Pesanan dan layar status; driver menandai **Tandai sudah dibayar** lewat `POST /broadcast/{id}/payment`. |
| 2026-12-08 | 0.12.408+424 | **Rating order driver otomatis**: setelah status `selesai`, pemesan dapat memberi **bintang 1–5 + catatan** lewat `POST /broadcast/{id}/rate`; rating disimpan di `sek_broadcast_job` dan tampil di layar status. |
| 2026-12-08 | 0.12.407+423 | **Peta pelacakan cari driver**: layar status menampilkan peta dengan pin jemput, tujuan, dan posisi driver terakhir (`driver_lat`/`driver_lng` dari presence/lokasi akun driver), diperbarui tiap poll 5 detik. |
| 2026-12-08 | 0.12.406+422 | **Paritas order driver otomatis**: notifikasi in-app/push ke pemesan saat diterima/dijemput/diantar/selesai (tipe `order_status`), tombol **Chat** ke driver di layar status (`driver_account_id` di payload), kartu Pesanan memakai susunan order chat (avatar, `Bisnis: …`, status·jarak·waktu, rute, Rute/Chat, aksi status, harga kanan); saat job diterima, server membuat percakapan langsung pemesan↔driver dan mengirim ringkasan order ke chat. |
| 2026-12-08 | 0.12.405+421 | **Chat di order driver otomatis**: kartu broadcast di Pesanan mendapat tombol **Chat** yang membuat/membuka percakapan langsung dengan pemesan memakai akun driver (`X-Account-Id`), setara tombol Chat pada order chat. |
| 2026-12-08 | 0.12.404+420 | **Kartu order driver otomatis seragam**: payload broadcast membawa profil pemesan (nama/handle/avatar); kartu di Pesanan memakai layout seperti order chat (avatar, nama, @handle, status, rute, jarak, harga, tombol **Rute** + aksi status). |
| 2026-12-08 | 0.12.403+419 | **Tab Tawaran bersih**: hanya menampilkan tawaran (riwayat & pengantaran aktif dihapus, sudah ada di Pesanan); saat menahan satu tawaran, daftar tawaran lain disembunyikan dan muncul petunjuk untuk **Lepas/Lanjut ambil** terlebih dahulu. |
| 2026-12-08 | 0.12.402+418 | **Order driver otomatis masuk Pesanan**: job broadcast milik driver digabung ke daftar **Pesanan** (`broadcast/mine`, `_kind=broadcast`) dengan kartu rute + harga + status dan tombol **Menuju lokasi → Sudah diambil → Antar → Selesai**; filter Baru/Aktif/Selesai/Batal ikut mengenali status broadcast. |
| 2026-12-08 | 0.12.401+417 | **Status cari driver akurat**: job `mencari` yang lewat `expires_at` otomatis menjadi `kedaluwarsa` dan pemesan melihat **Tidak ada driver** (bukan terus “Mencari driver”); tombol **Batalkan pencarian** (konfirmasi) memanggil `POST /broadcast/{id}/cancel`, melepas tahanan dan memberi tahu driver. |
| 2026-12-08 | 0.12.400+416 | **Tahan tawaran lebih lama**: masa tahan 60 detik → **5 menit**, `GET /broadcast/mine` menyertakan job yang sedang ditahan, dan tab **Tawaran** memuat ulang setiap kali dipilih (`broadcastRefreshTick`) sehingga tawaran yang ditahan tetap terlihat setelah berpindah halaman. |
| 2026-12-08 | 0.12.399+415 | **Status & dispatch cari driver**: ikon order di header memuat job broadcast milik pemesan (dari `GET /broadcast/requester`) dan membuka `BroadcastStatusScreen` yang refresh tiap 5 detik; tawaran dikirim ke driver terdekat dalam 15 km (urut jarak, fallback semua); hold/accept tetap atomik dan dilindungi unique index **satu penahan** + **satu order aktif per driver**. |
| 2026-12-08 | 0.12.398+414 | **Ikon cari driver**: FAB di peta memakai ikon **taksi/driver** (`local_taxi_outlined`) menggantikan ikon broadcast. |
| 2026-12-08 | 0.12.397+413 | **Cari driver: pilih kendaraan**: FAB di peta membuka sheet **Order motor / Order mobil**; kendaraan diteruskan ke layar order, dipakai AI untuk harga awal (`vehicle`), dan disimpan di `sek_broadcast_job.vehicle` beserta payload tawaran. |
| 2026-12-08 | 0.12.396+412 | **Order marketplace berdering & harga AI broadcast**: order marketplace baru memakai CallKit seperti order driver (`kind=marketplace_order`, data `provider_account_id`/`order_label`) dan membuka detail order; estimasi harga AI kini menerima permintaan tanpa `driver_account_id` (kendaraan generik, IDR) sehingga **Cari driver otomatis** dari peta terisi harga AI. |
| 2026-12-08 | 0.12.395+411 | **Badge tombol Tambah**: jumlah item dipindah ke **pojok kanan atas tombol** (badge pil kecil di luar tombol) agar ikon keranjang tidak tertutup. |
| 2026-12-08 | 0.12.394+410 | **Tombol Tambah tetap + badge**: setelah item masuk keranjang, tombol **Tambah** tidak berubah menjadi +/−; ikon keranjang pada tombol menampilkan badge jumlah item tersebut. Pengurangan qty dilakukan di halaman keranjang/order. |
| 2026-12-08 | 0.12.393+409 | **Tambah ke keranjang & gambar asli**: item tanpa qty memakai tombol **Tambah** (ikon keranjang) alih-alih ikon +; thumbnail `image_media_id` ditampilkan di daftar katalog dan baris item checkout (fallback ikon jenis bila tidak ada gambar). |
| 2026-12-08 | 0.12.392+408 | **Katalog & keranjang**: pencarian memakai `searchFocusMode` (header hilang saat fokus, kembali saat unfokus); keranjang disimpan per akun bisnis (`BusinessCart`) sehingga tidak hilang saat back/masuk lagi dan baru dikosongkan setelah order berhasil; halaman checkout `showOnlySelected` hanya menampilkan item yang dipilih. |
| 2026-12-08 | 0.12.391+407 | **Lihat & pesan → katalog + keranjang**: untuk bisnis non-driver, sheet peta membuka `BusinessCatalogScreen` (bukan profil) berisi pencarian barang/jasa, tombol +/−, ikon **keranjang** di header dengan badge, dan bar keranjang di bawah; menekan keranjang membuka `CreateOrderScreen` dengan item terpilih (`initialItems`). Driver tetap membuka profil layanan. |
| 2026-12-08 | 0.12.390+406 | **Ubah item saat proses**: detail order (pending/diterima/diproses) punya tombol **Ubah item**; sheet menampilkan item dengan +/−, harga diskon, batas stok, dan tombol **Simpan perubahan**. Backend `POST /orders/{id}/items` merekonsiliasi stok berdasarkan selisih, menghitung ulang subtotal/total (+ongkir), mencatat event, serta memancarkan `order.updated`. |
| 2026-12-08 | 0.12.389+405 | **Tandai dibayar lebih awal**: penyedia dapat menandai pembayaran transfer lunas pada status mana pun sebelum dibatalkan (sebelumnya hanya setelah order selesai), sehingga order transfer bisa dikonfirmasi lalu diproses. |
| 2026-12-08 | 0.12.388+404 | **Badge & realtime order marketplace**: ikon Bisnis menghitung order jasa/warung aktif (bukan hanya chat order) sehingga berdenyut + badge saat ada order; `Sek_orders` memancarkan `order.updated` ke penyedia & pemesan pada buat/ubah status/pembayaran/batal, dan HomeShell memuat ulang jumlah order saat event itu diterima. |
| 2026-12-08 | 0.12.387+403 | **Riwayat order pemesan mencakup marketplace**: halaman Riwayat order memuat chat order (driver) dan bagian **Order marketplace** (jasa/warung) dari `GET /orders?role=customer`, masing-masing menampilkan status, total, waktu, dan membuka detail order + timeline. |
| 2026-12-08 | 0.12.386+402 | **Order jasa/warung**: tombol **Chat** di header order memakai **akun bisnis** (`X-Account-Id` = akun penyedia) sehingga percakapan tidak memakai akun personal; tombol **Rute ke pemesan** membuka navigasi ke titik antar atau lokasi terakhir pemesan (`customer_location`). **Laporan bisnis** kini menggabungkan chat order + order marketplace (status dinormalisasi, total termasuk ongkir) untuk ringkasan, grafik 7 hari, dan PDF. |
| 2026-12-08 | 0.12.384+400 | **Order aktif di header mencakup marketplace**: ikon daftar order menghitung chat order + order jasa/warung, menampilkan keduanya dalam satu sheet; order marketplace membuka `OrderDetailScreen` (timeline). Daftar dimuat saat init, resume, kembali dari detail, saat sheet dibuka, dan setelah order dibuat (`chatOrdersRefreshTick`). |
| 2026-12-08 | 0.12.383+399 | **Pencarian driver otomatis dari peta**: istilah “Broadcast” dihapus dari UI; FAB di halaman peta **Cari driver otomatis** membuka pemilih titik jemput/tujuan + harga tanpa memilih driver, tombol kirim **Cari driver**, snackbar **Mencari driver di sekitar…**, dan tab driver bernama **Tawaran**. Alur hold 60 detik / Lepas / Lanjut ambil tetap. |
| 2026-12-08 | 0.12.381+397 | **Order antar tanpa COD**: checkout delivery otomatis memakai **transfer** (tunai hanya pickup), warung melihat tombol **Tandai sudah dibayar** dan tombol **Terima order** nonaktif sampai pembayaran dikonfirmasi; server menolak dengan `prepaid_required`/`payment_required`. Pesan galat baru tersedia di 16 bahasa. |
| 2026-12-08 | 0.12.380+396 | **Rangkaian order warung**: ongkir otomatis (`delivery_fee` = Rp5.000 + Rp2.500/km, maks Rp50.000) dan total = subtotal + ongkir; warung memanggil kurir lewat `POST /orders/{id}/courier` yang membuat broadcast `delivery` berisi `order_id` + ongkir; status kurir tampil di order. **Tolak order** dengan `reason_code` (stok habis/tutup/ramai/terlalu jauh/lainnya): stok kembali, `cancel_code` disimpan, notifikasi diterjemahkan. **Timeline pelacakan** (Menunggu konfirmasi → Diterima → Diproses → Diantar → Selesai) dengan refresh otomatis tiap 6 detik saat order aktif. |
| 2026-12-08 | 0.12.379+395 | **Papan status warung**: order pickup memakai tombol **Siap diambil** langsung ke `complete` (tanpa langkah `deliver`); order `pending` otomatis dibatalkan setelah **3 menit** dengan event “Tidak dikonfirmasi dalam 3 menit.”, stok dikembalikan, dan notifikasi `order_cancelled` + `reject_code=timeout`. |
| 2026-12-08 | 0.12.378+394 | **Keranjang order warung**: qty mulai 0 dengan tombol +/- (bukan semua item qty 1), harga diskon dipakai untuk harga satuan/total, batas **stok** dan **minimal order** divalidasi, dan pilihan **Ambil di tempat / Diantar** dengan titik antar dari peta. Backend memakai `discount_price`, mengecek & mengurangi stok saat order dibuat, serta mengembalikan stok saat order dibatalkan. |
| 2026-12-08 | 0.12.377+393 | **Order driver dari peta**: sheet driver menampilkan **Broadcast** di samping **Order lewat chat**; `ChatOrderScreen(broadcast: true)` memakai pemilih titik jemput/tujuan + harga yang sama, lalu `POST /broadcast` (harga tetap) dan menampilkan snackbar terkirim. |
| 2026-12-08 | 0.12.376+392 | **Tab Broadcast driver**: muncul di halaman Bisnis bila pengguna punya akun `driver_mobil`/`driver_motor`/`kurir_makanan`; daftar tawaran ride/delivery di sekitar, **geser kanan untuk menahan 60 detik** (status `ditahan`), tombol **Lanjut ambil** / **Lepas** (kembali ke broadcast), pengantaran aktif dengan aksi Menuju lokasi → Sudah diambil → Mengantar → Selesai, serta riwayat. Backend `sek_broadcast_job` + endpoint `/broadcast/*`, WS `broadcast.created`/`broadcast.updated`, push ke kandidat driver. |
| 2026-12-08 | 0.12.375+391 | **Notifikasi multibahasa**: `sek_user.locale` diisi dari `Accept-Language` (register/login/`/me`), `Sek_i18n` menerjemahkan judul/body notifikasi + agregasi “dan N lainnya” (id/en, bahasa lain → Inggris), push & CallKit ikut; pilihan bahasa di Setelan langsung memanggil `PATCH /me`. Label CallKit background memakai locale perangkat, dan 6 entri panggilan (`Berdering`, `Panggilan tak terjawab`, `Hubungi lagi`, `Terima`, `Tolak`, `Panggilan masuk`) yang kolom terjemahannya bergeser diperbaiki. |
| 2026-12-08 | 0.12.374+390 | **Galat API multibahasa**: `apiErrorMessage()` memetakan kode `ApiException` (`network_error`, `timeout`, `tls_error`, `unauthorized`, `forbidden`, `not_found`, `conflict`, `validation_error`/`unprocessable`, `rate_limited`, `server_error`, `upload_failed`, `http_5xx`) ke 12 kunci ARB baru di 16 bahasa; `showErrorSnack` dan status galat daftar (kontak, chat, order, panggilan, area, profil) memakainya. Pesan server yang tidak dikenal tetap ditampilkan apa adanya. |
| 2026-12-08 | 0.12.373+389 | **Audit perbaikan**: pesan galat jaringan/timeout/upload di `ApiClient` memakai `UiText.global` (16 bahasa), subtitle rating “Order selesai” diterjemahkan, suara navigasi TTS mengikuti bahasa aplikasi (fallback `en-US`), branding **ByDerr Beta** diseragamkan di onboarding dan dialog izin instal, serta 5 kunci `UiText` yang hilang (`Kirim`, `Peta`, `Galeri`, `Aksi panggilan`, `Belum ada akun bisnis`) ditambahkan untuk 16 bahasa. |
| 2026-12-08 | 0.12.372+388 | **Rilis bertanda tangan resmi**: APK dan AAB kini ditandatangani `sekitar-release.jks` (CN=ByDerr, SHA-256 `02:E7:…:7538`), bukan debug key. Instalasi lama harus **uninstall sekali** karena tanda tangan berubah. AAB tersedia di `build/app/outputs/bundle/release/app-release.aab` untuk Play internal testing. |
| 2026-12-08 | 0.12.371+387 | **Menu bawah ringkas & mudah ditekan**: tinggi pill 64 → 52, highlight tab terpilih diberi jarak atas/bawah, dan seluruh tinggi tab menjadi area tekan (`SizedBox.expand`) sehingga tidak perlu tepat mengenai ikon. **Pencarian peta** memakai `searchFocusMode` seperti daftar pesan: header aplikasi hilang saat kolom fokus dan kembali setelah unfokus (tombol back/arrow). |
| 2026-12-08 | 0.12.369+385 | **Ikon menu bawah di tengah** tanpa teks (`Semantics` tetap memberi label aksesibilitas), sehingga pill navigasi hanya berisi ikon. |
| 2026-12-08 | 0.12.368+384 | **Peta mode gelap & warna marker**: label nama bisnis kini **putih tanpa shadow putih** (hanya halo gelap) dan ikon marker kehilangan shadow putih; ikon bisnis **default biru**, hijau hanya untuk bisnis yang lolos verifikasi bisnis, merah saat driver sedang sibuk, abu-abu hanya bila nonaktif. Akun sendiri tidak lagi abu-abu. |
| 2026-12-07 | 0.12.367+383 | **Dialog konfirmasi bisnis ringkas**: tombol Batal/Matikan/Aktifkan memakai ukuran minimum sendiri sehingga tidak melebar penuh di dialog. |
| 2026-12-07 | 0.12.366+382 | **Daftar akun bisnis dirapikan**: baris **full width tanpa radius** dengan divider, tap baris tidak lagi membuka apa pun, ikon **kelola barang/jasa** di kanan atas tiap akun, **saklar aktif/nonaktif** dengan dialog konfirmasi (teks menyesuaikan kondisi), dan hitung mundur masa aktif kini **berjalan realtime** memakai ticker bersama (`LiveTimeRemaining`). |
| 2026-12-07 | 0.12.365+381 | **Highlight hasil filter katalog**: kata yang dicari ditebalkan dan diberi warna utama pada nama; bila cocok pada deskripsi, potongan deskripsi (dengan konteks di sekitar kata) ikut ditampilkan dan kata yang cocok di-highlight, maksimal dua baris. |
| 2026-12-07 | 0.12.364+380 | **Perbaikan update jasa**: `PATCH services/{id}` sebelumnya gagal diam-diam bila payload mengirim `unit` kosong (kolom `unit` NOT NULL), sehingga harga/diskon jasa kembali setelah refresh. Backend kini menyimpan `item` untuk unit kosong dan mengembalikan error bila update gagal; aplikasi memakai record `service` dari respons server untuk memperbarui daftar. |
| 2026-12-07 | 0.12.363+379 | **Harga diskon di daftar dirapikan**: hanya harga asli yang dicoret; satuan (`/ item`) tampil normal di belakang harga diskon sehingga baris tidak terbaca sebagai “harga satuan dicoret”. |
| 2026-12-07 | 0.12.362+378 | **Filter katalog aman di status bar**: saat kolom filter difokuskan, field turun di bawah status bar sehingga tidak menempel/tertutup pada perangkat bertakik. |
| 2026-12-07 | 0.12.361+377 | **Filter & daftar katalog**: kolom filter teks di atas daftar barang/jasa dengan perilaku sama seperti daftar chat (header hilang saat fokus, kembali saat unfokus), daftar menjadi **full width tanpa margin/radius** dengan divider, dan tombol menu titik tiga didorong ke tepi kanan. |
| 2026-12-07 | 0.12.360+376 | **Update katalog langsung diterapkan**: setelah `PATCH services/{id}` sukses, nilai baru (`discount_price`, harga, dll.) langsung menggantikan item di `_services` tanpa menunggu refetch, sehingga snackbar “tersimpan” selalu diikuti daftar/form yang benar. |
| 2026-12-07 | 0.12.359+375 | **Simpan katalog berfungsi saat keyboard disembunyikan**: footer halaman/dialog diberi jarak bawah setinggi keyboard sehingga tombol Batal/Simpan tetap dapat ditekan tanpa mengubah ukuran jendela; tombol Simpan di header dihapus. Update diskon telah diuji (9000 → 8500 tersimpan). |
| 2026-12-07 | 0.12.358+374 | **Simpan header di tablet**: dialog tablet landscape menampilkan ikon **✓ Simpan** di header, sehingga update harga diskon/field lain bisa disimpan meski keyboard menutupi footer. |
| 2026-12-07 | 0.12.357+373 | **Simpan diskon lebih jelas**: validasi klien harga diskon harus < harga asli (pesan error di form), dan halaman form HP punya tombol **Simpan** di AppBar sehingga tetap bisa disimpan saat keyboard terbuka. |
| 2026-12-07 | 0.12.356+372 | **Katalog polish**: tap panel list tidak lagi membuka edit (hanya menu), menu edit/hapus berikon, FAB tidak terpengaruh keyboard, input **harga diskon opsional** dengan harga asli dicoret + harga diskon di list, dan stok bisa diubah langsung di daftar. Backend `sek_service.discount_price`. |
| 2026-12-07 | 0.12.355+371 | **Daftar katalog**: item berjenis **Jasa** tidak lagi menampilkan “/ item”; item dengan `track_stock` aktif menampilkan **kolom stok langsung di daftar** (kirim `PATCH services/{id}` saat Enter). |
| 2026-12-07 | 0.12.354+370 | **Dialog katalog tidak mudah tertutup**: `barrierDismissible: false` pada dialog tablet; klik di luar window tidak menutup form, hanya tombol Batal/X. |
| 2026-12-07 | 0.12.353+369 | **Dialog tablet tidak ikut keyboard**: cabang dialog tablet dibungkus `MediaQuery.removeViewInsets(removeBottom: true)` sehingga posisi/ukuran dialog dan tombol Batal/Simpan tetap saat keyboard muncul. |
| 2026-12-07 | 0.12.352+368 | **Footer form tidak terbawa keyboard**: halaman form memakai `resizeToAvoidBottomInset: false`; tombol Batal/Simpan tetap di bawah halaman, sementara isi form mendapat padding bawah sebesar keyboard agar tetap bisa digulir. |
| 2026-12-07 | 0.12.351+367 | **Form katalog final**: di HP form menjadi halaman penuh (bukan dialog yang mengecil); keyboard hanya mengurangi area scroll, tombol **Batal/Simpan** tetap di atas keyboard. Jenis default **Produk**; untuk **Jasa** kolom satuan/stok/stok minimum/minimal order diganti **Durasi layanan (menit)**. |
| 2026-12-07 | 0.12.350+366 | **Field khusus jasa**: Jasa menyembunyikan satuan, aktifkan stok, stok minimum, dan minimal order, lalu menampilkan durasi layanan; Produk tetap memakai field stok/order. |
| 2026-12-07 | 0.12.346+362 | **Terapis / Pijat & Jasa Panggilan**: tipe `terapis` diganti label menjadi **Terapis / Pijat** dengan ikon `self_improvement`; tipe baru `jasa_panggilan` (**Jasa Panggilan** / On-call service) memakai ikon `home_repair_service`, tersedia di layar tambah bisnis dan dinamai di 16 bahasa. |
| 2026-12-07 | 0.12.344+360 | **Input katalog tambahan**: form barang/jasa kini punya **Status aktif**, **Stok minimum** (saat stok diaktifkan), dan **Minimal order**; backend `sek_service` mendapat `stock_min` dan `min_order`, dan `is_active` dapat diubah lewat API. |
| 2026-12-07 | 0.12.343+359 | **Form katalog responsif**: dialog barang/jasa memakai lebar penuh di HP (`insetPadding` 8) dan maksimum 560 dp di tablet landscape. Ditambah **Aktifkan stok** + jumlah stok dan **gambar opsional** (unggah media purpose `service`, tampil di daftar). Backend `sek_service` mendapat `track_stock`, `stock_quantity`, `image_media_id`. |
| 2026-12-07 | 0.12.342+358 | **Katalog hanya untuk non-driver**: di halaman kelola bisnis, akun `driver_*`/`courier` tidak menampilkan FAB tambah atau daftar barang/jasa; hanya info dan tombol setelan. Form produk/jasa untuk usaha lain hanya menawarkan jenis **Produk** dan **Jasa** (Perjalanan dihapus). |
| 2026-12-07 | 0.12.341+357 | **Halaman kelola bisnis**: tombol setelan dihapus dari daftar Akun; mengetuk bisnis membuka `BusinessManageScreen` berisi daftar barang/jasa (tambah/ubah/hapus via `accounts/{id}/services` dan `services/{id}`), dengan tombol konfigurasi di header menuju pengaturan profil/lokasi bisnis. |
| 2026-12-07 | 0.12.340+356 | **Jarak tab Akun dirapatkan**: daftar akun bisnis dimulai 66 dp dari atas (bukan 102 dp seperti daftar pesanan), sehingga jarak ke bar tab lebih tipis. |
| 2026-12-07 | 0.12.339+355 | **Tab Akun di halaman Bisnis**: urutan tab menjadi **Pesanan · Akun · Laporan · Rating**. Tab Akun memuat daftar semua akun bisnis (avatar, nama, @handle, tipe, status aktif, mode lokasi, sisa waktu), tombol **Aktifkan** untuk akun nonaktif, dan ikon setelan menuju pengaturan lokasi bisnis. |
| 2026-12-07 | 0.12.338+354 | **Panel bisnis nonaktif & realtime**: halaman Bisnis menampilkan satu panel kuning per akun bisnis yang nonaktif/kedaluwarsa 24 jam dengan tombol **Aktifkan** (PATCH `is_active`), dan panel untuk bisnis lokasi realtime saat realtime GPS mati. Mematikan realtime GPS juga otomatis menonaktifkan semua bisnis ber-`location_mode` selain `fixed`. |
| 2026-12-07 | 0.12.337+353 | **Ikon lokasi langsung berdenyut**: satu `AnimationController` bersama membuat ikon lokasi hijau di daftar chat membesar/mengecil halus (1.0–1.22×) agar mudah terlihat; animasi hanya berjalan saat ada share aktif, tab Chat aktif, dan aplikasi di depan. |
| 2026-12-07 | 0.12.336+352 | **Tanda lokasi langsung di daftar chat**: payload conversation membawa `live_location_count` dan `live_location_mine_expires_at`; baris chat menampilkan ikon lokasi hijau saat ada share aktif (1 jam/8 jam), dan daftar menyegarkan diri lewat event WS `live_location.updated`/`stopped`. |
| 2026-12-07 | 0.12.335+351 | **Ikon area jelas**: marker area memakai badge putih bersudut dengan bingkai warna area, ikon bangunan berwarna di tengah, badge jumlah usaha, dan label nama berwarna putih dengan bayangan gelap pada mode gelap. Tile peta kembali memakai Google + filter tema seperti sebelumnya. |
| 2026-12-07 | 0.12.331+347 | **Setelan dirapikan**: baris **Ganti password** tidak lagi memakai divider atas/bawah; subtitle di bawah **Bagikan lokasi realtime** dan **Notifikasi** dihapus agar daftar lebih ringkas. |
| 2026-12-07 | 0.12.330+346 | **Pratinjau lokasi milik sendiri**: callback pratinjau menerima status `mine`, sehingga tombol **Rute** hanya tampil untuk lokasi yang dikirim orang lain; pratinjau lokasi sendiri cukup peta + label + koordinat. |
| 2026-12-07 | 0.12.329+345 | **Pratinjau peta lokasi rapi**: bottom sheet memakai `isScrollControlled`, peta 260 dp dengan sudut membulat, dan label/koordinat/tombol **Rute** disusun vertikal (bukan `ListTile.trailing`) sehingga tidak ada ruang kosong atau teks yang terhimpit. |
| 2026-12-07 | 0.12.328+344 | **Perbaikan awal pratinjau lokasi**: sheet dibuat mengikuti konten dan peta diberi sudut membulat. |
| 2026-12-07 | 0.12.327+343 | **Peta ikut tema aplikasi**: `ThemeMapTileLayer` memakai tile terang di mode terang dan inversi + hue-rotate di mode gelap, sehingga semua layar peta (utama, rute, peta grup, pratinjau lokasi) berubah bersama tema. |
| 2026-12-07 | 0.12.326+342 | **Tombol rute pesan lokasi**: tombol **Rute** hanya tampil pada pesan lokasi yang diterima; pengirim tidak lagi melihat tombol arah di bubble-nya. |
| 2026-12-07 | 0.12.325+341 | **Desain chat & reaksi**: bubble kirim/terima dibedakan dengan warna, border, bayangan, sudut 18/6 dan teks 14,5 pt; pesan lokasi menjadi kartu dengan tombol **Rute** langsung di bubble; banner lokasi langsung milik orang lain punya tombol arah bila hanya satu anggota; chip reaksi kini punya latar, border, bayangan, dan jumlah terpisah (tidak lagi teks telanjang). |
| 2026-12-07 | 0.12.323+339 | **Lokasi langsung di semua chat**: opsi 1 jam dan 8 jam juga tersedia di chat personal (bukan hanya grup); penerima melihat banner sisa waktu dan dapat membuka peta. |
| 2026-12-07 | 0.12.322+338 | **Bagikan lokasi di chat**: menu lampiran mendapat **Lokasi** dengan **Lokasi saat ini** (pesan peta) dan **Lokasi langsung · 1 jam / 8 jam** di grup dan chat personal (wajib realtime GPS; jika mati muncul peringatan + Buka Setelan). Banner di atas chat menampilkan sisa waktu (CountdownText), tombol berhenti, dan Lihat peta; pesan lokasi bisa dibuka sebagai pratinjau peta dengan tombol Rute. Backend `live-location` menerima `expires_in` hingga 28.800 detik. |
| 2026-12-07 | 0.12.321+337 | **Navigasi lebih halus**: saat Mulai, posisi memakai `navigationStream` (bestForNavigation, 1 m / 1 detik) bukan polling 3 detik; marker diinterpolasi per frame lewat `ValueNotifier`, kamera mengikuti posisi halus dengan rotasi low-pass (sensor heading saat bergerak, bearing rute saat pelan), zoom menyesuaikan kecepatan, dan reroute dibatasi (120 m, jeda 8 detik). |
| 2026-12-07 | 0.12.320+336 | **Daftar anggota peta grup**: tombol rute disembunyikan untuk baris **“Kamu”**; fokus ke marker sendiri tetap bisa lewat tap baris. |
| 2026-12-07 | 0.12.319+335 | **Peta grup & share lokasi**: membuka peta grup memeriksa realtime GPS dan share grup dulu; jika belum, langsung membuka Info Grup dengan sorotan pada saklar share. Peta memuat semua anggota yang berbagi, punya tombol daftar anggota aktif di header (tap = fokus ke marker, tombol rute), dan otomatis menghentikan semua share grup lewat `DELETE /me/live-locations` ketika realtime GPS dimatikan. |
| 2026-12-07 | 0.12.318+334 | **Setelan dirapikan**: menu **Ganti password**, **Kebijakan privasi**, dan **Syarat & Ketentuan** dipindah dari bagian Akun/Lainnya ke bagian **Privasi & izin**, di bawah Ubah PIN. |
| 2026-12-07 | 0.12.317+333 | **Nama sementara ByDerr Beta**: label Android/iOS, `appName` di 16 bahasa, onboarding, notifikasi, dan channel lokasi memakai **ByDerr Beta**; wordmark header/login tetap **ByDerr** dengan badge **BETA** berwarna amber. Domain, email, dan package ID tidak berubah. |
| 2026-12-07 | 0.12.316+332 | **Lokasi grup butuh realtime GPS**: di Info Grup, saklar **Bagikan lokasi ke grup ini** nonaktif dan bernilai mati selama **Bagikan lokasi realtime** (`backgroundLocation` + consent lokasi) belum aktif. Panel peringatan kuning muncul di bawahnya dengan tombol **Buka Setelan** yang membuka Setelan, menggulir ke saklar realtime, dan menyorotnya selama 3 detik; setelah realtime aktif panel hilang dan saklar grup kembali bisa dipakai. |
| 2026-12-07 | 0.12.315+331 | **ByDerr + wordmark khusus**: penulisan brand diseragamkan menjadi **ByDerr**, dan logo teks memakai font **Plus Jakarta Sans ExtraBold** (`assets/fonts/PlusJakartaSans-var.ttf`, family `ByDerrBrand`) di header/login aplikasi serta header/footer landing page. |
| 2026-12-07 | 0.12.314+330 | **Lupa password & ganti password**: halaman login punya tombol **Lupa password?** yang mengirim tautan reset ke email (halaman `/reset-password` sudah ada), dan Setelan → Akun mendapat menu **Ganti password** (password saat ini → password baru → ulangi). Semua teks tersedia di 16 bahasa. |
| 2026-12-07 | 0.12.313+329 | **Email verifikasi mengikuti bahasa aplikasi**: `ApiClient` mengirim `Accept-Language`, `Sek_mailer` memilih email Indonesia atau Inggris, dan tautan email membawa `&lang=` sehingga halaman `/verify-email` dan `/reset-password` ikut bahasa yang sama (bahasa lain jatuh ke Inggris). |
| 2026-12-07 | 0.12.312+328 | **Verifikasi email wajib**: tautan verifikasi dikirim lewat Brevo (`Sek_mailer` memakai Brevo API, cadangan SMTP) ke halaman `https://byderr.com/verify-email?token=…`; aplikasi menampilkan `VerifyEmailScreen` yang memblokir pemakaian sampai `email_verified`, lengkap dengan **Saya sudah verifikasi**, **Kirim ulang email**, dan **Keluar**. Halaman `/reset-password` juga ditambahkan, `ENVIRONMENT` kini dibaca dari env container di produksi, dan akun lama ditandai terverifikasi agar tidak terkunci. |
| 2026-12-07 | 0.12.311+327 | **Base URL pindah ke domain ByDerr**: API memakai `https://byderr.com/api/v1`, WebSocket memakai `wss://ws.byderr.com`; build dirilis ulang dengan nama dan ikon ByDerr (manifest build 2327). |
| 2026-12-07 | 0.12.310+326 | **Nama baru ByDerr + ikon iconic**: aplikasi berganti nama tampilan menjadi **ByDerr** (label Android/iOS, header, login, onboarding, notifikasi, dan landing page), dengan ikon baru berupa pin lokasi putih yang bagian tengahnya balon chat dan titik hijau di atas squircle biru (`#1D4ED8`). Launcher Android (legacy + adaptive foreground/background), seluruh AppIcon iOS, ikon monokrom notifikasi, logo header/login, dan `brand_app_icon.png` di landing page ikut diperbarui. |
| 2026-12-07 | 0.12.309+325 | **Pencarian peta digabung**: toggle Bisnis/Alamat dihapus; satu kolom mencari **bisnis dan alamat sekaligus**, hasil dikelompokkan **Bisnis** lalu **Alamat** (masing-masing urut terdekat, dengan highlight), dan filter tipe bisnis tetap di bawah kolom pencarian. |
| 2026-12-07 | 0.12.308+324 | **Titik awal rute bergaya pin biru**: sebelum navigasi aktif, titik awal memakai ikon pin lokasi biru yang bentuknya sama dengan titik tujuan; setelah **Mulai**, ikon berubah menjadi panah navigasi. |
| 2026-12-07 | 0.12.307+323 | **Peta tidak bergeser saat mengetik**: tab Peta memakai `resizeToAvoidBottomInset: false` dan fokus kolom pencarian tidak lagi menyembunyikan header, sehingga keyboard muncul/hilang tanpa mengubah ukuran peta maupun memindahkan tombol di kanan. |
| 2026-12-07 | 0.12.306+322 | **Rute lebih wajar**: hanya alternatif yang maksimal 10% lebih lambat dan 30% lebih jauh dari rute tercepat yang dipertimbangkan; di antaranya dipilih yang proporsi jalan besarnya paling tinggi (ref, nama jalan utama, atau kecepatan ≥35 km/jam), lalu waktu tercepat, lalu jarak terdekat. |
| 2026-12-07 | 0.12.305+321 | **Rute utamakan jalan besar**: permintaan rute mengambil beberapa alternatif OSRM lalu memilih yang proporsi jalan bernomor/nama jalan besarnya paling tinggi (toleransi waktu +25%), sehingga jalan kecil hanya dipakai bila rute jalan besar jauh lebih lambat. OSRM publik belum punya data lalu lintas langsung. |
| 2026-12-06 | 0.12.304+320 | **Suara navigasi hanya di momen penting**: langkah "depart" tidak lagi diumumkan ("Mulai dari lokasi Anda") setelah rute dihitung ulang; setiap belokan diumumkan sekali saat menjadi instruksi berikutnya dan sekali saat mendekat (≤60 m, tiba ≤40 m) tanpa pengulangan periodik. |
| 2026-12-06 | 0.12.303+319 | **Navigasi lebih halus**: petunjuk suara tidak lagi menyebut "jalan ini" saat nama jalan tidak diketahui (pakai kalimat umum), GPS memakai akurasi `bestForNavigation` dan polling **3 detik** saat navigasi aktif, serta kamera bergerak halus (animasi 900 ms) alih-alih melompat. |
| 2026-12-06 | 0.12.302+318 | **PIN per pengguna + batas 3 percobaan**: PIN disimpan per akun per perangkat, lupa PIN harus masuk dengan password, 3× salah langsung kembali ke login, deskripsi menyebut PIN khusus akun di perangkat itu, dan Setelan punya menu **Ubah PIN** (PIN saat ini → PIN baru → ulangi). |
| 2026-12-06 | 0.12.301+317 | **PIN lebih nyaman & jelas**: keypad dinaikkan dari tepi bawah, dan layar buat/masukkan PIN kini menjelaskan bahwa PIN khusus perangkat ini, berlaku untuk semua akun di perangkat, dan berbeda di perangkat lain. |
| 2026-12-06 | 0.12.300+316 | **PIN gaya perbankan**: input PIN memakai keypad buatan sendiri (angka 0–9 + backspace, tanpa keyboard sistem), titik-titik 6 digit yang terisi, getar saat salah, dan layar penuh. Pembuatan PIN memakai dua langkah (masukkan lalu ulangi) dengan desain yang sama. |
| 2026-12-06 | 0.12.299+315 | **PIN hanya disimpan di perangkat**: PIN 6 digit tidak lagi dikirim atau diperiksa server; hash (salt + 30.000 iterasi SHA-256) disimpan di secure storage perangkat. Verifikasi PIN dilakukan lokal saat membuka akun tersimpan, dan membuat PIN hanya diminta sekali per perangkat (tidak muncul lagi saat login dengan password bila PIN sudah ada). |
| 2026-12-06 | 0.12.298+314 | **Perbaikan masuk dengan PIN**: dialog PIN sebelumnya tidak muncul karena `AuthStore.switchTo` menyalakan `loading` sehingga `AuthGate` mengganti layar login dengan spinner dan membuang state-nya. Sekarang layar login tetap hidup, dialog PIN tampil, dan kegagalan ditampilkan lewat snackbar. |
| 2026-12-06 | 0.12.297+313 | **Layar PIN muncul setelah masuk**: pengguna tanpa PIN tetap diterima masuk (Home sudah dimuat), lalu `PinGate` menampilkan layar pembuatan PIN di atas aplikasi sampai PIN disimpan; tombol back diblokir pada layar itu. |
| 2026-12-06 | 0.12.296+312 | **PIN 6 digit wajib**: setelah masuk, pengguna harus membuat PIN 6 digit; masuk kembali lewat akun tersimpan (tanpa password) meminta PIN. PIN disimpan sebagai hash di server, percobaan dibatasi 6×/15 menit, dan pengguna yang lupa PIN bisa masuk dengan password lalu membuat PIN baru. |
| 2026-12-06 | 0.12.295+311 | **Setelan dirapikan**: tema & bahasa pindah ke halaman baru **Tampilan** (Setelan hanya menampilkan satu tombol Tampilan), tombol **Pesanan** dan **feed Notifikasi** dihapus dari Setelan, dan **Post disimpan** dipindah ke header halaman Profil di samping Riwayat order. |
| 2026-12-06 | 0.12.294+310 | **Rute langsung fokus saat dibuka ulang**: posisi pengguna terakhir di-cache sehingga halaman rute langsung mengikuti pengguna (atau menampilkan seluruh rute bila belum navigasi) tanpa menunggu GPS. Tombol **stop** di kartu petunjuk diperbesar menjadi tombol bulat merah. |
| 2026-12-06 | 0.12.293+309 | **Buka ulang halaman rute tanpa loading**: rute yang sudah dihitung di-cache (`_RouteCache`) dan langsung ditampilkan saat halaman dibuka lagi dari header; permintaan ulang ke OSRM hanya saat navigasi aktif dan pengguna sudah bergerak >50 m dari titik awal rute. |
| 2026-12-06 | 0.12.292+308 | **Perbaikan hasil alamat**: pesan "Alamat tidak ditemukan" hanya muncul bila daftar benar-benar kosong (sebelumnya ikut tampil di bawah hasil), dan hasil alamat diurutkan **paling dekat** di aplikasi. |
| 2026-12-06 | 0.12.291+307 | **Hasil pencarian alamat diberi jarak dan highlight**: setiap baris alamat kini menampilkan jarak di kanan dan kata yang dicari ditebalkan pada nama/alamat. |
| 2026-12-06 | 0.12.290+306 | **Atribusi OSM tidak lagi menutupi hasil pencarian**: teks "© OpenStreetMap contributors" dipindah ke lapisan bawah peta sehingga daftar hasil bisnis/alamat selalu tampil di atasnya. |
| 2026-12-06 | 0.12.289+305 | **Hasil pencarian alamat juga tepat di bawah kolom pencarian**: daftar alamat dan pesan "Alamat tidak ditemukan" kini muncul langsung di bawah input teks seperti hasil bisnis, di semua ukuran layar. |
| 2026-12-06 | 0.12.288+304 | **Highlight hasil pencarian bisnis**: kata yang dicari ditebalkan di nama bisnis; jika hasil cocok lewat **deskripsi**, potongan deskripsi ikut ditampilkan dengan kata yang cocok di-highlight. |
| 2026-12-06 | 0.12.287+303 | **Hasil pencarian bisnis tepat di bawah kolom pencarian**: daftar hasil di peta kini muncul langsung di bawah input teks (di atas chip Bisnis/Alamat dan filter tipe), bukan lagi menumpuk di bawah filter. |
| 2026-12-06 | 0.12.286+302 | **Pencarian bisnis di peta**: mencari nama, handle, **deskripsi** dan alamat lewat server (radius 50 km, urut terdekat) sehingga bisnis di luar area peta tetap ditemukan; jarak kini tampil di kanan setiap baris hasil. |
| 2026-12-06 | 0.12.285+301 | **Panel chat tablet ikut tertutup**: saat percakapan yang sedang terbuka di panel kanan dihapus/ditinggalkan dari daftar, panel kanan otomatis dikosongkan (sebelumnya masih menampilkan percakapan yang sudah hilang). Petunjuk posisi GPS di halaman rute kini **biru**. |
| 2026-12-06 | 0.12.284+300 | **Tombol fokus di peta**: tombol refresh diganti tombol fokus (ikon crosshair) — fungsinya tetap memperbarui GPS dan memuat ulang sekitar, tetapi kini **selalu memusatkan kamera ke titik GPS** walau peta sudah digeser. |
| 2026-12-05 | 0.12.283+299 | **Update lokasi di depan tiap 1 menit**: sinkronisasi lokasi saat aplikasi dibuka diubah dari 20 detik menjadi 60 detik (latar belakang tetap 5 menit), sehingga lebih hemat baterai dan tetap menjaga status online. |
| 2026-12-05 | 0.12.282+298 | **GPS latar belakang tiap 5 menit**: interval pembaruan di belakang layar diubah dari 3 menjadi 5 menit (±1% baterai per jam) dan pengiriman dibatasi 290 detik. |
| 2026-12-05 | 0.12.281+297 | **Satu saklar lokasi**: "Bagikan lokasi" dan pembaruan latar belakang digabung menjadi satu switch **Bagikan lokasi realtime** — aktif berarti memberi izin sekaligus update tiap 3 menit, mati berarti berhenti berbagi sepenuhnya. Tidak ada lagi pilihan mode terpisah. |
| 2026-12-05 | 0.12.280+296 | **Setelan lokasi disatukan**: "Bagikan lokasi" kini punya pilihan **Hanya saat aplikasi dibuka** atau **Selalu (tiap 3 menit)** dalam satu baris, menggantikan dua toggle terpisah. Mematikan izin lokasi otomatis menghentikan pembaruan di latar belakang. |
| 2026-12-05 | 0.12.279+295 | **GPS latar belakang tiap 3 menit**: interval pembaruan di belakang layar diubah dari 2 menjadi 3 menit (hemat baterai ±1–2% per jam), pengiriman dibatasi 170 detik, dan halaman CMS **Lokasi pengguna** kini hanya menampilkan akun personal (bukan akun bisnis). |
| 2026-12-05 | 0.12.278+294 | **GPS latar belakang opsional**: Setelan → Privasi punya toggle **Bagikan lokasi realtime** yang memperbarui lokasi tiap **2 menit** saat aplikasi di belakang lewat foreground service (notifikasi permanen), meminta izin lokasi "Sepanjang waktu" dan pengecualian optimasi baterai. Di depan tetap 20 detik; driver dengan order aktif tetap memakai tracking order. Service berhenti saat toggle dimatikan, logout, atau consent/izin dicabut. |
| 2026-12-05 | 0.12.277+293 | **Peta tidak lagi mulai dari Bandung**: posisi terakhir disimpan (`LastLocation`) dan dipakai saat aplikasi dibuka, fix cepat (akurasi medium, 6 detik) dipakai untuk memusatkan peta, peta tidak melompat bila pengguna sudah menggeser, dan tanpa lokasi peta mulai dari tampilan Indonesia (zoom 5) dengan penanda **Mencari lokasi… / Lokasi tidak aktif**. Pemilih lokasi order dan titik awal order memakai sumber lokasi yang sama. |
| 2026-12-05 | 0.12.276+292 | **Layar "Internet tidak terjangkau"**: saat perangkat tidak punya jaringan (Wi-Fi/data mati), seluruh aplikasi menampilkan layar penuh dengan tombol **Coba lagi** dan percobaan sambung ulang otomatis tiap 3 detik; saat jaringan kembali, halaman yang sedang dibuka tetap utuh dan WebSocket/refresh dipulihkan otomatis. |
| 2026-12-05 | 0.12.275+291 | **Order dari peta langsung masuk chat**: setelah pesanan dibuat lewat peta, aplikasi pindah ke tab **Chat** dan membuka ruang chat dengan driver/bisnis itu sehingga kartu order dan tombol aksinya langsung terlihat; tombol Back kembali ke daftar chat, dan membatalkan layar order tetap di peta. |
| 2026-12-04 | 0.12.274+290 | **Aplikasi lebih ringan**: animasi kedip daftar Bisnis hanya berjalan saat ada order aktif, chat room tidak lagi me-rebuild seluruh daftar pesan tiap detik, semua countdown memakai satu timer bersama (bukan satu timer per chip), sync lokasi/presence 20 detik dengan jeda 90 detik di background dan melewati posisi yang tidak berubah, chat room tidak query DB selama WebSocket sehat, daftar chat tidak lagi mengambil kontak tiap 60 detik, dan polling peta 20 detik. |
| 2026-12-04 | 0.12.273+289 | **Badge & daftar panggilan realtime**: server memancarkan `notification.created` setiap notifikasi dibuat/diagregasi, sehingga badge notifikasi/chat dan daftar notifikasi langsung berubah. Polling order 20 detik dan badge 25 detik di HomeShell dihapus (memakai `chat_order.updated`, `notification.created`, `call.*`, reconnect, dan resume); log panggilan memakai event `call.*` dengan cadangan 60 detik; titik online chat cukup 60 detik. |
| 2026-12-04 | 0.12.272+288 | **Ketahanan WebSocket**: klien mengirim `ping` tiap 25 detik, mendeteksi socket mati tanpa `onDone` (watchdog 70 detik) lalu reconnect, dan mengirim event `reconnected` agar halaman Bisnis/chat memuat ulang diam-diam. Push tetap menjadi cadangan saat aplikasi di background. |
| 2026-12-04 | 0.12.271+287 | **Halaman Bisnis tidak lagi berkedip**: timer refresh 20 detik dihapus, muat ulang latar belakang (WS/tick/expiry) bersifat senyap tanpa spinner dan tanpa mengganti daftar saat data sama; pengecekan kedaluwarsa cukup tiap 5 detik tanpa `setState` tiap detik. |
| 2026-12-04 | 0.12.270+286 | **Menu saldo di Setelan dihapus**: akses saldo & pencairan kini hanya dari **Bisnis → Laporan → kartu saldo / Tarik saldo**. |
| 2026-12-04 | 0.12.269+285 | **Penanda pembayaran di atas nominal**: badge metode/status bayar pada kartu order Bisnis disejajarkan ke kanan, tepat di atas nilai uang. |
| 2026-12-04 | 0.12.268+284 | **Saldo di tab Laporan**: kartu ringkas saldo (siap cair, diproses, sudah dicairkan) tampil di atas laporan bisnis, dengan tombol **Tarik saldo** menuju layar Saldo & pencairan. |
| 2026-12-04 | 0.12.267+283 | **Status bayar akurat & notifikasi**: badge memakai `payment_record_status` sehingga OVO yang gagal tampil **Gagal · OVO** (bukan “Menunggu”). Callback sukses/gagal mengirim notifikasi ke pemesan **dan** driver, WS memperbarui kartu order di chat, snackbar muncul di layar chat/bisnis, dan daftar Bisnis menyegarkan otomatis tiap 20 detik. |
| 2026-12-04 | 0.12.266+282 | **Penanda pembayaran di daftar Bisnis**: setiap kartu order menampilkan metode + status bayar — `Lunas · BCA VA/OVO/DANA/…`, `Menunggu · …`, `Gagal · …`, `Tunai`, atau `Belum dibayar`. Callback sukses/gagal kini mengirim WS `chat_order.updated` + notifikasi ke pemesan dan driver agar daftar langsung berubah. |
| 2026-12-04 | 0.12.265+281 | **Rekening/e-wallet pencairan dari dropdown**: bank dan e-wallet (DANA, OVO, ShopeePay, GoPay, LinkAja) dipilih dari daftar, bukan input bebas; server memvalidasi kode dan menyimpan nama resmi. Nomor rekening/e-wallet tetap diisi manual. |
| 2026-12-04 | 0.12.264+280 | **Tidak lagi pindah channel diam-diam**: memilih DANA yang gagal tidak otomatis dialihkan ke OVO; aplikasi menampilkan pesan “Metode pembayaran DA tidak tersedia… pilih metode lain” dan tetap di layar pemilihan. Nama metode yang dipakai juga ditampilkan di layar menunggu. |
| 2026-12-04 | 0.12.263+279 | **Status pembayaran gagal/kedaluwarsa**: layar bayar kini menampilkan kartu merah dengan alasan dan tombol **Coba lagi** ketika callback Duitku mengirim `resultCode=01` (Failed) atau transaksi kedaluwarsa, bukan terus menampilkan “Menunggu pembayaran”. |
| 2026-12-04 | 0.12.262+278 | **Pembayaran dalam aplikasi**: halaman Duitku dibuka di **WebView** (`PaymentWebViewScreen`) dengan progress bar, host ditampilkan, deep link OVO/DANA diteruskan ke aplikasi pembayaran, dan menutup otomatis saat mencapai return URL. Tetap ada opsi **Buka di browser**. |
| 2026-12-04 | 0.12.261+277 | **Perbaikan loading pembayaran**: channel default mengikuti metode aktif pertama dari Duitku (bukan DA yang bisa timeout di sandbox), dan server mencoba channel aktif lain dengan `merchantOrderId` unik bila channel pilihan lambat/tidak tersedia. |
| 2026-12-04 | 0.12.260+276 | **Saldo di Setelan**: satu entri **Saldo & pencairan** untuk gabungan semua akun driver/kurir (bukan ikon per akun bisnis). Pencairan memakai saldo total user (`/me/earnings`, `/me/payouts`) dan menampilkan rincian saldo per akun. |
| 2026-12-04 | 0.12.259+275 | **Channel pembayaran dinamis**: layar bayar mengambil metode aktif dari proyek Duitku (`GET /payments/methods`), jadi hanya channel yang tersedia yang tampil (mis. DANA/OVO/ShopeePay/LinkAja). VA/QRIS tidak dipaksakan bila tidak aktif di sandbox. |
| 2026-12-04 | 0.12.258+274 | **Pendapatan & pencairan driver**: komisi platform (default 10%) dipotong saat order selesai, layar **Pendapatan** menampilkan saldo siap cair/proses/tercairkan, simpan rekening, dan ajukan pencairan (min Rp10.000). CMS mendapat menu **Pencairan** + **Aturan komisi** dan aksi tandai sudah dibayar. |
| 2026-12-04 | 0.12.257+273 | **Pembayaran order via Duitku**: pada order yang sudah disetujui, pemesan melihat tombol **Bayar**, memilih channel (VA/QRIS/OVO/DANA/ShopeePay), lalu layar menampilkan nomor VA/QR/URL pembayaran dan memantau status tiap 5 detik sampai lunas. Order menampilkan chip **Sudah dibayar**. CMS mendapat menu **Transaksi** (status, channel, log callback, jurnal). |
| 2026-12-04 | 0.12.256+272 | **Persetujuan verifikasi bisnis**: pengajuan STNK/foto kendaraan/selfie kini wajib menyetujui pemrosesan dokumen (disimpan sebagai consent scope `business`, versi kebijakan 2026-12-04). Layar verifikasi menampilkan ringkasan persetujuan + tautan kebijakan privasi, tombol kirim nonaktif sampai disetujui. Kebijakan privasi diperluas (dokumen kendaraan, AI, retensi, anti-GPS palsu) dan halaman **Syarat & Ketentuan** ditambahkan. |
| 2026-12-04 | 0.12.255+271 | **Pengamanan order**: jarak kiriman aplikasi dibandingkan dengan rute server (peringatan bila selisih >20%), titik jemput "lokasi saat ini" divalidasi maksimal 500 m dari lokasi server, dan driver punya tombol **Tujuan tidak sesuai** yang membatalkan order dan mencatat laporan. CMS mendapat halaman **Blokir GPS**, audit buka dokumen verifikasi bisnis, dan retensi dokumen otomatis. |
| 2026-12-04 | 0.12.254+270 | **Penolakan verifikasi bisnis langsung**: AI menolak otomatis bila dokumen tidak terlihat/tidak sesuai (confidence ≥0.75), tanpa memblokir akun — pengajuan ulang bisa langsung. Layar verifikasi memantau status tiap 8 detik agar alasan penolakan langsung terlihat. |
| 2026-12-04 | 0.12.253+269 | **Verifikasi bisnis driver**: driver/kurir wajib verifikasi STNK + foto kendaraan (plat terlihat) + selfie dengan kendaraan; syaratnya identitas pribadi sudah disetujui. AI memeriksa dokumen dan mencocokkan wajah, admin meninjau di CMS. Badge hijau bisnis hanya muncul setelah disetujui (sebelumnya biru). **Jarak/durasi order dihitung server** (OSRM, bisa diatur di CMS) dan **fake GPS diblokir 24 jam** dari menerima order. |
| 2026-12-04 | 0.12.252+268 | **Plat nomor driver**: pengaturan akun driver/kurir punya field **Plat nomor**; plat tampil di kartu order chat pemesan hanya saat order **disetujui** (menjemput/mengantar), tidak sebelum negosiasi selesai. |
| 2026-12-04 | 0.12.251+267 | **Warm call dibatalkan**: prejoin XMPP/WebRTC sebelum Answer dan endpoint `POST /calls/{id}/prejoin` dikembalikan; panggilan/kamera kembali memakai alur join setelah diterima. |
| 2026-12-04 | 0.12.249+265 | **Perbaikan harga tawar order**: input penawaran pemesan dan driver memakai `currentOrderPrice` (harga dari pihak yang terakhir menawar), dan kartu order di kedua sisi menampilkan harga terakhir tersebut, bukan selalu `driver_price`. |
| 2026-12-04 | 0.12.248+264 | **Padding filter order**: ruang kanan saat tidak fokus, serta ruang kiri dan kanan saat fokus, agar teks tidak menempel ke tepi kolom. |
| 2026-12-04 | 0.12.247+263 | **Polish filter order**: tinggi filter dikurangi dengan radius 24, padding kanan saat tidak fokus dan kiri-kanan saat fokus; saat review filter diganti label **Order** dan kembali lewat back; tombol **Pesan driver** nonaktif selama rute/estimasi harga dimuat. |
| 2026-12-04 | 0.12.246+262 | **Penyempurnaan UI order**: pin titik awal biru (bukan bulat), garis titik-titik antar titik, tombol lokasi di bawah kanan atas panel, kolom pencarian pindah ke header dengan panah fokus menggantikan panah header, dan chip saran melayang tanpa panel. |
| 2026-12-04 | 0.12.245+261 | **Saran favorit/riwayat jadi chip horizontal** di bawah kolom pencarian order, sehingga tidak menutupi peta; tetap disembunyikan saat kolom fokus dan muncul lagi setelah unfokus. |
| 2026-12-04 | 0.12.244+260 | **Saran titik favorit & riwayat di halaman order**: saat kolom pencarian tidak fokus, daftar saran (favorit + tujuan order sebelumnya) tampil di bawah filter; saat fokus, saran disembunyikan agar hasil pencarian terlihat, lalu muncul lagi setelah unfokus. |
| 2026-12-04 | 0.12.243+259 | **Mode pencarian halaman order seperti daftar chat**: chip titik awal/tujuan di atas kolom pencarian dihapus; saat kolom fokus, AppBar dan panel bawah disembunyikan dan kolom pencarian naik ke atas; saat unfokus tampilan kembali. |
| 2026-12-04 | 0.12.242+258 | **Panel order tidak menutup hasil pencarian alamat**: dengan `resizeToAvoidBottomInset: false`, panel bawah tetap di bawah saat keyboard terbuka, sehingga daftar hasil pencarian tidak tertutup tombol Berikutnya. |
| 2026-12-04 | 0.12.241+257 | **Area hanya untuk usaha lokasi tetap**: selain driver/kurir, usaha dengan mode **realtime** juga tidak digabung ke badge area; hanya usaha non-driver ber-lokasi `fixed` (GPS freeze) yang masuk area. |
| 2026-12-04 | 0.12.240+256 | **Driver/kurir tidak masuk badge area**: akun driver dan kurir selalu tampil sebagai marker kendaraan sendiri, termasuk saat GPS freeze; area hanya mengelompokkan usaha non-driver dengan lokasi tetap. |
| 2026-12-04 | 0.12.239+255 | **Kartu order tetap tampil meski chat belum punya pesan**: empty state “Belum ada pesan” hanya muncul jika tidak ada pesan dan tidak ada order, sehingga order masuk langsung terlihat di ruang chat. |
| 2026-12-04 | 0.12.238+254 | **Istilah verifikasi identitas netral internasional**: UI memakai “kartu identitas” dan “SIM / driver license”, bukan e-KTP/NIK; label foto, selfie, nama, dan validasi nomor menyesuaikan jenis dokumen. Pengguna di luar Indonesia tidak lagi melihat istilah khusus Indonesia. |
| 2026-12-04 | 0.12.237+253 | **Verifikasi identitas dengan e-KTP atau SIM**: pengguna memilih jenis dokumen, nomor SIM 8–20 digit, label foto/selfie menyesuaikan. **Harga awal order AI** dihitung ulang setiap kali rute berubah (bukan memakai harga lama), mempertimbangkan jarak, durasi/medan, kota, negara, waktu lokal, cuaca, dan jenis kendaraan. |
| 2026-12-04 | 0.12.236+252 | **Harga awal order oleh AI**: setelah titik awal/tujuan dipilih dan **Berikutnya** ditekan, aplikasi meminta estimasi harga ke AI berdasarkan jarak, durasi, kecepatan/medan, kota, dan negara, lalu mengisi kolom **Harga awal** otomatis (tetap bisa diubah). Aktif/nonaktif di CMS → Konfigurasi AI. |
| 2026-12-04 | 0.12.235+251 | **Verifikasi identitas otomatis oleh AI**: saat admin mengaktifkan AI di CMS (Application → Konfigurasi AI), pengajuan baru langsung diperiksa model dan hasilnya (terverifikasi/ditolak) tampil tanpa menunggu admin; AI error, ragu, atau nonaktif tetap masuk peninjauan manual, dan notifikasi/pesan hasil mengikuti status sebenarnya. |
| 2026-12-04 | 0.12.234+250 | The area sheet has a **report** button (wrong name, building removed, wrong location, other + note) that posts to the new areas report API; the CMS lists and resolves these reports. |
| 2026-12-04 | 0.12.233+249 | Driver markers on the map are **bigger circular badges** (white circle, colored ring and vehicle glyph) with **no name label**, so they stand out from business pins. |
| 2026-12-04 | 0.12.232+248 | Business account page redesigned: **avatar left** with type badge and active dot, name + @handle on the right, compact info card, **Galeri/Rating tabs below Rute**, and a driver’s primary action reads **Order** and opens the chat-order flow; the **Layanan/Menu panel is hidden for drivers**. |
| 2026-12-04 | 0.12.231+247 | Tapping the **name or profile photo** in the map business sheet opens that account: owned accounts switch and open the normal profile, other personal accounts open the read-only profile, businesses open their account page. |
| 2026-12-04 | 0.12.230+246 | In the map business sheet, the primary action for **driver/courier** accounts is now **“Order”** (same flow as the chat business menu) instead of “Lihat & pesan”; other businesses keep the account page. |
| 2026-12-04 | 0.12.229+245 | Business detail sheet now shows the **real profile photo** with the **business-type badge (bottom-right)** and **active/online dot (top-right)**, a **rating row** (stars, average, review count) loaded from the reviews API, and the **“Terverifikasi” text chip is replaced by a green verified icon** next to the name. |
| 2026-12-04 | 0.12.228+244 | Zooming into a **zone/wilayah** area (zoom ≥ 18) now hides its icon and count badge and shows the member businesses as individual markers; **building** areas stay grouped at every zoom. |
| 2026-12-04 | 0.12.227+243 | Area/building icon on the map is **larger** (up to 34 px) and the **business count badge is bigger** (11 pt, thicker white ring), so areas stand out from individual business pins. |
| 2026-12-04 | 0.12.226+242 | The app map **no longer draws the area polygon** (no fill/border); only the building/zone icon and count badge remain. Polygons are still shown in the CMS editor. |
| 2026-12-04 | 0.12.225+241 | Map area markers are **always visible** (building/zone icon at the anchor) even when the area has no businesses yet; the count badge appears whenever there is at least one business. |
| 2026-12-04 | 0.12.224+240 | **Map areas**: admin-drawn polygons (CMS → Application → Area) group the businesses inside them into one building/zone icon on the map; tapping it opens a searchable list of the businesses there. A business with a point inside joins automatically (and leaves when the polygon changes or the area is deleted); overlapping polygons are rejected. Business settings gained a **description / keyword** field used by map search and an optional **floor/unit** label. |
| 2026-12-03 | 0.12.223+239 | Order history is now **full-bleed** (no side margins, square rows) with a **divider line between rows** (but none between a row's profile/price and its action buttons) and tighter vertical spacing with compact Chat/Jalur buttons; the **rating stars, price and action buttons sit on one aligned row**, the distance sits **under the username aligned with it**, and each row has generous top/bottom padding. |
| 2026-12-03 | 0.12.222+238 | Offer amounts now **pulse** (scale + amber glow) on the side that must respond — the requester sees a driver offer grow/shrink, and the driver sees a requester counter the same way — so the money is the first thing the eye catches. |
| 2026-12-03 | 0.12.221+237 | The order countdown is now a larger **pill chip** (hourglass + 13 pt bold digits) that turns orange under 2 minutes and red with a soft pulse under 1 minute. Driver offers notify the requester: **push** (“Penawaran baru dari driver · IDR … · km”, kind `chat_order_offer`, no ringing), an **8 s snackbar with Lihat**, a **pulsing amber active-order icon** in the header, and the chat order card labels the state **“Penawaran driver”** with an amber price. |
| 2026-12-03 | 0.12.220+236 | Rejected/expired orders now show a **persistent MaterialBanner** to the requester (reason + distance/price, actions **OK** and **Lihat chat**) that is stored locally and stays until acknowledged, even after restart. Completed orders automatically prompt the requester with a compact **rating dialog** (stars + optional review, “Nanti” remembered, at most two reminders). Unique FAB hero tags removed the debug “multiple heroes” assertion. |
| 2026-12-03 | 0.12.219+235 | Driver rejections are now explicit: a reason dialog (Terlalu jauh / Tidak bisa antar / Harga tidak cocok / Sedang sibuk / Lainnya), `cancelled_by` on the order, a **push to the requester** (“Order ditolak driver · alasan”), an **in-app red banner** wherever the requester is, and status labels **Ditolak driver / Kedaluwarsa / Dibatalkan pemesan** on the business list, chat card and order history. Expiry/rejection pushes use `chat_order_cancelled` so they no longer ring like a new order on either side. |
| 2026-12-03 | 0.12.218+234 | Order CallKit/heads-up notification now hides the decline action entirely and keeps only **OK** (the vendored plugin hides `llDecline`/`ivDeclineCall` via the `__hide__` sentinel), and the negotiation countdown is verified ticking in the release build. |
| 2026-12-03 | 0.12.217+233 | The order CallKit screen shows a **single OK button** (the decline action is hidden via the vendored plugin), and the negotiation countdown is a **self-updating `CountdownText`** widget so it keeps ticking independently of parent rebuilds and reloads the list when it reaches zero. |
| 2026-12-03 | 0.12.216+232 | Order negotiation deadline: new orders expire after **5 minutes**, are auto-cancelled with reason **“Tidak menjawab”** (lazy expiry on every order fetch + push/WS to both sides) and both sides see a live **⏳ countdown** on the business list and the chat order card. The incoming-order CallKit screen now only offers **OK** (dismiss), which no longer opens/switches accounts, and CallKit is dismissed automatically once the order is accepted/cancelled. Order action buttons are labelled (Setuju/Tawar/Batal/Selesai) with vertical spacing, and new orders appear instantly from the realtime event. |
| 2026-12-03 | 0.12.215+231 | Calls: the XMPP keep-alive ping is now sent every **10 s** (was 20 s) and a **video-stall watchdog** re-requests `ReceiverVideoConstraints` every ~6 s when the peer video track exists but no RTP arrives (blank video), without renegotiating SDP. |
| 2026-12-03 | 0.12.214+230 | Video calls: the self preview is only mirrored on the **front camera** (rear camera is no longer flipped), tapping the **small video in a 1:1 call swaps it with the full-screen video**, and the **switch-camera** button follows the local video (top-right of the big tile when local is full-screen, on the PiP otherwise). The chat three-dot menu no longer offers **Hapus percakapan** (chat list and room); group **Keluar dari grup** stays. |
| 2026-12-02 | 0.12.213+229 | Order creation redesigned: address **search** (Photon via API), **use my location**, map tap with reverse-geocoded street labels, a **Berikutnya** step that locks the points and only then shows the **route review** with optional price and **Pesan driver** (back returns to the picker with the points kept). Business/chat order actions now send the **driver account header** so offers work with a personal active account, the chat business menu only shows **Order**, and the business list reloads when another user signs in. |
| 2026-12-02 | 0.12.212+228 | Order navigation & tracking polish: the direction button opens the **Directions page with Mulai** (pickup first, then a **“Lanjut antar ke tujuan”** button for delivery), trip **phase** is stored and shown to both sides (**Sedang dijemput / Sedang diantar**), the active-route confirmation only appears for a route that was really started and a different destination, the focus FAB no longer overlaps the delivery button, the current **street name** is resolved by reverse geocode (OSRM `ref` fallback), and the “Titik awal → Tujuan” line is removed from business/chat order cards. |
| 2026-12-02 | 0.12.211+227 | Business overhaul: **Laporan** tab (summary cards, status breakdown without Nego, 7-day table, **PDF export**), one combined **Pesanan** list for chat + marketplace with day headers, route/duration/time on each card, red strikethrough for cancelled prices, blinking active rows and a **badge** on the Bisnis tab, paginated orders and ratings (`Muat lagi`), redesigned **Tawar harga** dialog (thousands input, quick add chips, **Kunci harga**), offer button hides while waiting for the customer (Setuju stays), realtime row updates from `chat_order.updated` (no full refresh, counterpart data kept), tracking map fits the whole route with a fit button and shows the order time, and ratings are stored **per order** with a paginated `me/business-reviews` endpoint. |
| 2026-12-02 | 0.12.210+226 | Summary labels auto-shrink so “Pendapatan” is no longer truncated; chat-order list verified on device as full-bleed rows with dividers. |
| 2026-12-02 | 0.12.209+225 | Business chat-order list is now truly full-bleed: square rows, no side margins, divider lines between orders, and the four summary cards share one compact row. |
| 2026-12-02 | 0.12.208+224 | Business page tightened: four summary cards fit one row, and the order lists are **full-bleed with square corners and divider lines** (chat orders + marketplace embedded). |
| 2026-12-02 | 0.12.207+223 | Active business orders now **blink** (pulsing background + border) in the list, and the **Bisnis** navigation icon pulses while any business order is still unfinished; the order poll also reloads the requester/business counts every 20 s. |
| 2026-12-02 | 0.12.206+222 | Business cards: route + chat icons moved under the price to save space; the Rating tab reloads when selected and after any rating, and a migration backfills `sek_review` from earlier order ratings. |
| 2026-12-02 | 0.12.205+221 | Business order cards: working **route** and **chat** icon buttons below the price row (star button removed), and the **Rating** tab now aggregates reviews from every business account and refreshes whenever an order is rated. |
| 2026-12-02 | 0.12.204+220 | Business order cards show the **requester's profile photo** (with type badge, online dot, verified check and @handle) instead of the taxi icon; the API adds requester avatar/type/active/verified fields. |
| 2026-12-02 | 0.12.203+219 | Business order list shows the **rating** on completed orders (filled stars + review excerpt, or “Belum dinilai”), and the rating action icon switches to a filled star once rated. |
| 2026-12-02 | 0.12.202+218 | Business **Pesanan** tab redesigned: summary cards (active/today/revenue/rating), status filter chips (Semua/Baru/Nego/Aktif/Selesai/Batal) and sub-tabs **Order chat** vs **Marketplace**, both aggregated across every business account with the “Bisnis: …” label. |
| 2026-12-02 | 0.12.201+217 | Marketplace provider orders are aggregated across **all business accounts** too (`GET /orders?role=provider&all_accounts=1`), with a “Bisnis: …” label on each card, matching the chat-order list. |
| 2026-12-02 | 0.12.200+216 | The Bisnis tab now appears whenever the user **owns any business account** (even with a personal account selected) and lists incoming chat orders **across all business accounts**, each labelled with the business account it belongs to. |
| 2026-12-02 | 0.12.199+215 | Order history cards redesigned: driver avatar with **business-type badge** and realtime status dot, **verified** check next to the name, @handle, status chip, distance/price, and actions **Chat / Jalur / rating** (rate when missing, stars dialog when rated); tapping the card no longer opens the map. |
| 2026-12-02 | 0.12.198+214 | Chat no longer keeps finished orders in the message history (only the active order card shows); a **Riwayat order** entry in Settings opens the personal account's chat-order history, while the business **Pesanan** tab keeps the driver-side history. |
| 2026-12-02 | 0.12.197+213 | Business order cards no longer open the map on tap; they show status-appropriate **icon actions** (accept/offer/cancel, direction/finish/cancel, route/rating) plus **Chat**, and the chat keeps a **permanent list of every order** (new `?all=1` history endpoint) instead of only the latest. |
| 2026-12-02 | 0.12.196+212 | Active-order list icon lives in the **main app header** (all requester accounts, hidden when none); orders are always created with the **personal account** even when a business account is selected; removed the redundant **Chat** button from the order card and the order icon from the chat header. |
| 2026-12-02 | 0.12.195+211 | Business **Pesanan** tab lists chat orders directly (no extra “Order chat” heading, no “active account” row); requester actions are icon buttons and the sent state shows only **route** + cancel; finished orders keep a **map** button in the chat history; the requester app header shows an **active-order list** with count that opens each order’s chat (hidden when none). |
| 2026-12-02 | 0.12.194+210 | Orders now live in the business **Pesanan** tab (chat orders section above marketplace orders, no separate tab) and the order card is rendered **inside the chat message list** as history; requester/driver roles are detected from the user's accounts so action buttons (offer/accept/cancel/rate) always appear. |
| 2026-12-02 | 0.12.193+209 | Business orders visibility: accepting an order switches to the **Order chat** segment, the business tab auto-selects it when an active order exists, pending CallKit order calls are picked up on app start/resume (works even after a cold start), and the segment row scrolls so nothing is clipped. |
| 2026-12-02 | 0.12.192+208 | Fix business orders visibility: opening an order (CallKit **Lihat**) now selects the **Order chat** segment, the segment row scrolls horizontally so the third tab is never clipped, and the chat-order list reloads whenever the tab is opened. |
| 2026-12-02 | 0.12.191+207 | Order phase 2: driver avatars/markers turn **red (busy)** while an order is active (`order_busy` in API payloads), the business tab adds **Order chat** history from `GET /me/chat-orders`, and the order card gets a **Chat** button plus thousands-grouped prices. |
| 2026-12-02 | 0.12.190+206 | Order polish: completed orders can be **rated** by the requester (stars + review, also saved as an account review), the finished order stays in the chat as history, **Lihat peta** opens a read-only tracking map (driver position + pickup→destination route, no Start), and the order card got a cleaner professional layout. |
| 2026-12-02 | 0.12.189+205 | Incoming chat orders now **ring like a call** via CallKit (full-screen, high-priority, “Lihat”/“Tutup”); accepting switches to the driver business account and opens the Bisnis tab, and the push carries the destination label. |
| 2026-12-02 | 0.12.188+204 | Chat orders (stage 1): business icon in the chat composer opens the business menu, drivers get **Order** with a map to pick start/destination, optional starting price, and an order card in the chat with status, price and role-based actions (offer/counter/accept/cancel/request-cancel/approve/reject/finish/map); backend adds `sek_chat_order`, currency per account, driver-busy guard and WS/push events. |
| 2026-12-02 | 0.12.187+203 | Fix: the business tab was only added to the tablet rail; the phone **bottom navigation** now really includes the centre **Bisnis** destination (business accounts only). |
| 2026-12-02 | 0.12.186+202 | Business accounts get a **centre nav tab (Bisnis)** with **Pesanan masuk** and **Rating**: average score, review list and an owner **reply** dialog; the reviews API route (previously missing → 404) and a `reviews/{id}/reply` endpoint were added, with `reply_body`/`replied_at` on `sek_review`. |
| 2026-12-02 | 0.12.185+201 | **Report account** from the chat menu and the read-only profile (reason dialog → `POST /reports`); the CMS gets an **Account reports** menu with per-account report counts, report details, block (suspends the owner and revokes sessions) and reactivate. |
| 2026-12-02 | 0.12.184+200 | Inline date chips are back in the message list; the floating sticky chip only appears after a day chip scrolls above the viewport, so there is never a duplicate. |
| 2026-12-02 | 0.12.183+199 | Sticky date reworked to a **single floating chip** at the top of the chat (day markers are zero-height, the label updates on scroll), so pinned day headers can no longer stack; inline date chips were removed. |
| 2026-12-02 | 0.12.182+198 | Chat date chips are **sticky again**: each day header is pinned under the chat app bar and replaced by the next day while scrolling, with a transparent body (only the chip is opaque). |
| 2026-12-02 | 0.12.181+197 | The duplicated **Sekitar** badge on the right of feed cards is removed; the distance stays in the meta line under the name (“438 m dari kamu”). |
| 2026-12-02 | 0.12.180+196 | Focusing a filter/search field now enters **search mode**: the app header and bottom navigation hide (body gets a top safe area) so only the field, chips and results are visible, and the field's leading icon turns into a **back arrow** that leaves search mode (chat, call log and map). |
| 2026-12-02 | 0.12.179+195 | Filter-to-list gap increased to **14 px** (chat/call/feed) and the first chat row uses the normal 8 px top padding, so the message list no longer looks cramped against the filter buttons. |
| 2026-12-02 | 0.12.178+194 | Small breathing space (6 px) under the floating filters again; directions now has **voice guidance** (flutter_tts, Indonesian) announcing each maneuver when it changes and again near 200 m / 80 m / 30 m, stopped on stop/dispose. |
| 2026-12-02 | 0.12.177+193 | Chat list now really uses the measured filter height (the main list still had a hard-coded 126 px top padding); directions computes the focus offset from zoom/DPR instead of `visibleBounds` and moves to the user immediately when **Mulai** is pressed, so a failed offset can no longer leave the camera elsewhere. |
| 2026-12-02 | 0.12.176+192 | Starting guidance now always fetches the position if needed and re-centres after the map rebuilds at zoom 18 (previously it could stay put until the next 6 s poll); the focus offset is larger (14%, 16% in PiP) and the chat filter lost its bottom padding plus the first row is flush. |
| 2026-12-02 | 0.12.175+191 | Filter panels now report their real height, so lists start with **zero gap** under them; the header direction icon only appears after **Mulai**; in directions the user marker sits slightly below centre (a bit more in PiP) and PiP always re-centres on the user. |
| 2026-12-02 | 0.12.174+190 | Chat-list gap under the floating filter tightened; the Post and Call-log filter panels are now fully **transparent** (no element covering the list behind); directions follow is centred on the user again (the 25% forward offset is reverted) while manual pan still stops auto-follow. |
| 2026-12-02 | 0.12.173+189 | Shared `AppSearchField` (radius 22, 13 pt) in chat/call/map; floating translucent filters so lists stay visible while scrolling behind them; call-log **Hapus semua** moved to a header icon; address search debounced 300 ms and nearest-first on the server; directions stop auto-following after a manual pan and place the user marker ~25% above the bottom. |
| 2026-12-02 | 0.12.172+188 | The **Buat post** and **Chat baru** FABs are lifted above the floating pill navigation (86 + safe area) so they no longer sit behind the bar; tablet rail layout keeps the default position. |
| 2026-12-02 | 0.12.171+187 | With the floating pill navigation the body now **extends behind the bar** (`extendBody`): the map reaches the bottom edge, feed/chat/call lists scroll behind it, and their bottom padding plus the map FABs/attribution are raised above the bar. |
| 2026-12-02 | 0.12.170+186 | Bottom navigation restyled like Telegram iOS: a **floating rounded pill** with shadow, icon+label tabs and a soft primary pill highlight on the active tab (replaces the full-width Material bar). |
| 2026-12-01 | 0.12.169+185 | Chat list/call log: dividers now start at the name (indent) and run to the right edge; call-log rows and headers are more compact; chat/call search fields are 20% shorter with a 22 px radius. Map: the favourites button moved to a FAB above **Pilih tujuan**, the account-count banner and business-list button are removed, the search/filter block moved to the top, and **Address** mode is the default. |
| 2026-12-01 | 0.12.168+184 | iOS bottom navigation is **64 pt tall** instead of Material's 80 pt (safe area kept) with a hairline divider above it, so the bar matches iPhone proportions; Android keeps the default height. |
| 2026-12-01 | 0.12.167+183 | Chat menu **Hapus pesan** is renamed **Hapus percakapan**; deleting a direct chat only hides it (history cleared) and a new message reactivates it with notifications plus a `conversation.revived` WS event so an open chat list reloads; groups keep permanent leave. The open room also polls every 20 s as a safety net while the WebSocket is connected. |
| 2026-12-01 | 0.12.166+182 | Fix chat after **Hapus untuk saya**: the cache now recomputes the newest cached id when a message is removed, and the room always fetches from the server when the cache is empty (previously the deleted newest message left the room with no load and polling disabled). |
| 2026-12-01 | 0.12.165+181 | **Memory reduction**: decoded image cache is capped (64 MiB / 150 entries) with `didHaveMemoryPressure` clearing it, map tile layers keep 1 off-screen ring instead of 2 (no pan buffer), and feed/detail/chat thumbnails decode smaller (600/720/420 px). Idle PSS on the test phone dropped from ~400 MB to ~112 MB. |
| 2026-12-01 | 0.12.164+180 | The **Promo** toggle and promo text only render for business accounts when creating a post; personal accounts never send promo and the API forces `is_promo=false` / `promo_text=null` for personal posts (create and update). |
| 2026-12-01 | 0.12.163+179 | Map address search now sends the **device country** (system locale, not the in-app language) and the backend ranks local results first, falling back to other countries only when nothing local matches. |
| 2026-12-01 | 0.12.162+178 | Map polish: the destination/refresh FABs hide while address results or the picker are open, and choosing an address clears the search field so “Address not found” no longer lingers under the sheet. |
| 2026-12-01 | 0.12.161+177 | Map address search also runs when switching to **Address** mode with an existing query (previously it only searched while typing, so a query typed in Business mode showed “Address not found” without a request); the empty message now only appears after a real search. |
| 2026-12-01 | 0.12.160+176 | Map **address search** (Photon/OSM autocomplete via the backend, cached) and **per-user favourite points**; **Pick destination** uses a precision crosshair with reverse geocode, long-press drops a red pin, and any picked point can be routed with the existing replace confirmation. |
| 2026-12-01 | 0.12.159+175 | Directions screen keeps the display awake (`FLAG_KEEP_SCREEN_ON`) while the route page is open, even before/after pressing Mulai; released on dispose. |
| 2026-12-01 | 0.12.158+174 | Directions PiP is **portrait 3:4 (larger)** and reopens the directions page when the app is backgrounded with an active route, so leaving the page then pressing Home still shows the route map in the mini window. |
| 2026-12-01 | 0.12.157+173 | Directions PiP is **16:9 (wider)** and shows only the map with the route; the directions top card, instruction card, start button and recenter FAB are hidden while in picture-in-picture. |
| 2026-12-01 | 0.12.156+172 | Directions screen: the **X close button is removed** (stop lives in the instruction card and asks “Hentikan rute aktif?”), and starting navigation enables **Android picture-in-picture** so leaving the app keeps the route in a mini window. |
| 2026-12-01 | 0.12.155+171 | Map header: the **active-direction button beside the business-list button is removed**; the pulsing route icon in the app header is now the single entry point. |
| 2026-12-01 | 0.12.154+170 | Opening **Rute** from a post or business profile now registers the route in `DirectionService` (with the replace confirmation when another route is active), so the pulsing directions icon appears in the app header. |
| 2026-12-01 | 0.12.153+169 | Chat from a business post/profile/map/contact now always starts from the **personal account** (`my_account_id`); the **“Bisnis · type” chip is removed from post cards** because the avatar badge already shows the business type. |
| 2026-12-01 | 0.12.152+168 | **Saved posts page** (Settings → Post disimpan) listing locally bookmarked posts with pull-to-refresh; tablet audit verified the rail + list layout at 800 dp logical width. |
| 2026-12-01 | 0.12.151+167 | Business **reviews & ratings** (1–5 stars + optional text, average and list in the provider profile), and **save post** (bookmark stored per device in `saved_posts`). |
| 2026-12-01 | 0.12.150+166 | Promo posts (toggle + text, “Promo” badge), **share** and **report** on post detail, **feed skeleton**, **first-run onboarding**, and a **business gallery** built from the account’s posts. |
| 2026-12-01 | 0.12.149+165 | Call log polish: compact relative time (`2 mnt`, `4 j`, `6 h`) and a **missed-call badge** on the Call Log nav item (cleared when the tab is opened, stored in `calls_seen_at`). |
| 2026-12-01 | 0.12.148+164 | Call log: **date separators** (Hari ini/Kemarin/tanggal), and each row’s menu offers **voice call, video call, Chat, and Delete** in addition to tap-to-call. |
| 2026-12-01 | 0.12.147+163 | Call log: **search by name**, **swipe-to-delete** per call (hidden per user via the new `sek_call_hidden` table), **Hapus semua**, and an empty state. |
| 2026-12-01 | 0.12.146+162 | Call-log filter labels use **Panggilan keluar/masuk** so the logout string (“Sign out”) can no longer appear in the call log. |
| 2026-12-01 | 0.12.145+161 | Call log: filter chips (Semua/Tidak dijawab/Masuk/Keluar), **verified badge** next to the peer name, outgoing/incoming labels disambiguated as **Panggilan keluar/masuk** (no more “Sign out”), and two-line summaries so the time is not cut off. |
| 2026-12-01 | 0.12.144+160 | Business UI follows the business type: the feed chip reads **“Bisnis · <type>”** (Warung, Restoran, Car driver, …), the provider profile titles its catalog **Menu** for food and **Layanan** for ride/service, the order button says **Pesan makanan / Pesan antar / Pesan jasa**, and a **Rute** button opens directions to the business. |
| 2026-12-01 | 0.12.143+159 | Business posts now show a **“Bisnis” chip** (never “UMKM” in the app UI) and **Chat / Rute** quick actions on the post card; post payloads include the business location so the route opens directly. |
| 2026-12-01 | 0.12.142+158 | UI improvements: map **search**, **business-type filter chips**, **list of nearby businesses**, and a filterable feed (Semua/Sekitar/Kontak); provider profile shows **Chat/Pesan actions at the top**; verification screen adds a **1-2-3 step guide**. |
| 2026-12-01 | 0.12.141+157 | Identity verification is the **first item in Settings**; once verified, the personal account name is locked in the app and enforced by the API (`PATCH /me` and personal account `PATCH` return `identity_locked` 403). The public CMS landing page is redesigned for **Sekitarin** (hero, features, advantages, download CTA using the app icon and latest APK version). |
| 2026-12-01 | 0.12.140+156 | Video calls keep the screen awake (`FLAG_KEEP_SCREEN_ON` while the call screen is open); voice calls only use the proximity sensor on the earpiece, and switch to keeping the screen on when speakerphone is active. |
| 2026-12-01 | 0.12.139+155 | Business type badges are **always blue** (`0xFF2563EB`) by default and **green** (`0xFF16A34A`) when the owner is verified — no per-type colours anywhere (chat list/room, contacts, calls/call log, feed, profile, settings, orders, map sheet). Backend call payloads now include `verified`. |
| 2026-12-01 | 0.12.138+154 | Verified badges refined: feed post cards show a **green check to the right of the personal-account name**, business avatars get a **green bottom-right badge** (type icon on green), and map markers drop the check badge — the **glyph itself turns green** (`0xFF16A34A`) for verified accounts. |
| 2026-12-01 | 0.12.137+153 | **Privacy hardening** for identity verification: NIK is stored encrypted (AES-256-GCM) and never returned by the API; consent is recorded in `sek_consent` (scope `identity`, policy version, device, timestamps) and can be withdrawn in-app (**Tarik persetujuan & hapus data** → deletes photos, NIK, identity and the green badge); KTP/selfie are purged automatically (90 d approved, 30 d rejected, 180 d pending) by the daily `sek_maintenance purge` cron; every admin document view is audited (`media_viewed`); new public **/privacy** policy page (linked from Settings and the verification screen). |
| 2026-12-01 | 0.12.136+152 | **Identity verification**: every user can submit their e-KTP and a selfie holding it (Setelan → Verifikasi identitas); admins review it in the CMS (`Application → Verifikasi Identitas`), approve/reject/revoke, and one approved NIK verifies the person; **all accounts owned by that user (personal + business, including accounts created later) inherit the verified badge**. Verified accounts show a **green check** on the map marker, business sheet chip, profile, chat header, contacts and Settings. Unique `nik_hash` enforces 1 NIK = 1 user. |
| 2026-12-01 | 0.12.135+151 | Map clustering (0.12.134) is **reverted**: markers and labels behave like 0.12.133 again (markers kept close together instead of a count bubble); `marker_cluster.dart`, its test and the cluster strings are removed. |
| 2026-12-01 | 0.12.133+149 | Map markers: the name label uses `Expanded` so it fills its slot and the glyph stays exactly on the coordinate when the label is on the **left** (a loose `Flexible` let the icon drift); the star badge on own accounts is removed (own accounts are identified by the grey glyph), verified accounts keep the small check. |
| 2026-12-01 | 0.12.132+148 | Map markers: the glyph sits exactly on the coordinate (flutter_map anchors `0.5*W*(1-alignment.x)` inside the marker, so the label no longer shifts the pin), icons are 20 % larger (≈20 px), own business accounts get a **grey** icon/star badge while other active businesses stay blue (inactive also grey). |
| 2026-12-01 | 0.12.131+147 | Map markers: the type glyph is half size and **blue** (grey when inactive), the own/verified badge is smaller, and the business name sits to the **left or right** of the icon depending on which half of the map the marker is on (labels stay on screen). |
| 2026-12-01 | 0.12.130+146 | **All app screens localized** in 16 languages: chat (room/list/groups/sheets, 111 keys), feed (37), profile (71), orders (58), contacts (29), calls (55), map + turn-by-turn (51), auth (28), home/settings/notifications (20) and shared helpers (status/type labels, time-ago, months, currency, distance); business/account type names use `businessTypeName()`; `UiText` transitional tables total ~456 keys. |
| 2026-12-01 | 0.12.129+145 | Settings is fully localized (sections, update statuses/hints, notification & location rows, business settings, add-business, orders, account badges, logout dialog) plus the profile/settings titles, so switching language changes the whole screen; 27 new keys translated in all 16 languages. |
| 2026-12-01 | 0.12.128+144 | Multi-language app (16 locales: id, en, ms, th, es, zh, ar, ja, ko, hi, vi, de, fr, pt, nl, fil): `flutter_localizations` + gen-l10n ARB files, `LocaleController` with **System default** and an in-app picker (Setelan → Bahasa), English fallback when the device language is not shipped, and the app shell/login/settings switched to `AppLocalizations`. |
| 2026-11-30 | 0.12.127+143 | Map markers (and the directions page markers) use `MarkerLayer(rotate: true)` so icons, badges and business names stay upright when the map is rotated for heading-up navigation instead of appearing upside down. |
| 2026-11-30 | 0.12.126+142 | Map markers follow Google Maps: the original account-type glyph with a white halo (no circular chip), a small own/verified badge, and the **business name** as a label under the icon; the old distance chip is gone (distance stays in the bottom sheet). |
| 2026-11-30 | 0.12.125+141 | Map shows **active businesses even when the owner's personal account is offline** (business availability = subscription active; location stays at its configured/last pin), and navigation survives leaving the route page: "Mulai" stays active when reopened from the app header, and the map rotates heading-up so the route/destination is always above the user. |
| 2026-11-30 | 0.12.124+140 | Directions navigation: "Mulai" on the route page starts guidance (map zooms to 18 and follows the user), an instruction card shows the next maneuver (turn/roundabout/arrive) with distance, and the app header shows a pulsing directions icon while a route is active that opens the route page. |
| 2026-11-30 | 0.12.123+139 | Map directions: a business sheet (accounts that are not yours) has **Rute ke sini**, opening `DirectionsScreen` (OSRM route on the shared Google tiles, current position, distance/ETA, recenter, straight-line fallback). The map header shows a directions icon while a route is active (tap reopens it). Only one route can be active: starting another asks for confirmation and replaces the old one. |
| 2026-11-30 | 0.12.122+138 | Fix saved-account sign-in: a repeated password login used to return no `login_key` (only its hash was stored), so the saved entry had an empty key and switch failed with "perlu masuk dengan password". Every password login now rotates and returns a fresh key, and `/auth/login-key` rotates too. |
| 2026-11-30 | 0.12.121+137 | "Berdering" now means the callee's incoming notification is actually visible: the eager online-based marking was removed, every call carries a `ring_token`, and both the foreground and the FCM background handler ack `POST /calls/{id}/ringing` with it after CallKit is shown. Status stays "Memanggil…" until that ack. |
| 2026-11-30 | 0.12.120+136 | Call ringing feedback: the call row records `delivered_at` when the callee is reachable (or acks `POST /calls/{id}/ringing` from its device), the backend publishes `call.ringing`, and the caller's calling screen + CallKit notification switch from "Memanggil…" to green "Berdering". |
| 2026-11-30 | 0.12.119+135 | Logout now drops every pushed page (`AuthGate` pops to the first route) so the login screen is visible immediately; the call log refreshes its online dots every 15 s while the tab is active (the API now returns `is_online`/`is_active` in the call peer summary); and consecutive missed/declined/cancelled calls with the same peer on the same day collapse into one row, e.g. "Masuk · Suara · Tidak terjawab 5×". |
| 2026-11-30 | 0.12.118+134 | Saved accounts also work for sessions created before the feature: the app fetches a `login_key` for the current session on start (`POST /auth/login-key`) so the account appears in the sign-in list right after updating. |
| 2026-11-30 | 0.12.117+133 | Multi-user sign-in on one device: every login is saved (per-account long-lived `login_key`, independent of the session) and shown on the login screen with avatar/name/email and a delete button; tapping an entry signs in without a password via `POST /auth/switch`; Settings → Keluar now only leaves the account (it stays in the list) instead of exiting the app. A user can be signed in on one device only: login/switch revokes every other device and publishes `auth.revoked`, so the other device drops to the login list automatically. |
| 2026-11-30 | 0.12.116+132 | Speaker routing now re-applies `setSpeakerphoneOn` four times after media connects (the Android audio switch is created later, so the first request was ignored and speaker/earpiece sounded identical); the CallKit page opened from a notification tap also falls back to the last stored caller-photo URL, covering id mismatches. |
| 2026-11-30 | 0.12.115+131 | Call polish 4: video calls now start on the loudspeaker and voice calls on the earpiece (proximity applies to voice only); the CallKit incoming page is closed deterministically by the app itself (`CallkitIncomingActivity.finishIfOpen()` via a channel call) whenever a call is declined/cancelled/ended, covering the page opened from a heads-up notification tap; kept the per-call avatar cache fallback. |
| 2026-11-30 | 0.12.114+130 | Audio fix: the bridge-mapped audio source now **replaces** the original audio m-line (SSRC + msid) instead of adding a second audio m-line, which sometimes left the mapped SSRC unbound (`inAudio=0` while `outAudio` grew); CallKit cleanup also runs `endAllCalls()` on resume when no call is active; and `flutter_callkit_incoming` is vendored under `packages/` with patches so every CallKit page shows the caller photo: the Android 14 CallStyle `Person` icon is built from the loaded avatar (CallStyle ignores the large icon), the avatar URL is cached per call id and reused by the full-screen activity when the notification-tap intent lacks it, and `onNewIntent` reloads it. |
| 2026-11-30 | 0.12.113+129 | Call diagnostics/polish: inbound RTP stats now sum every receiver and report the audio SSRC (the previous "last report wins" showed `inAudio=0` even when audio played), CallKit teardown also calls `endAllCalls()` so a full-screen CallKit page opened from the notification is dismissed when the call is declined/cancelled, and CallKit avatar URLs are cache-busted (`?v=<ms>`) so Coil always fetches them (traceable in the server access log). |
| 2026-11-30 | 0.12.112+128 | Fix regression from the video watchdog: re-applying the remote SDP every 9 s reset the receivers and killed both audio and video (`inVideo=0` on both sides while `outVideo` grew). The watchdog no longer renegotiates; the call screen no longer hides video based on the stats flag, and tile names fall back to the call payload's peer name instead of "Peserta 1"; peer names/mute are keyed by the presence `stats-id` endpoint. |
| 2026-11-30 | 0.12.111+127 | Call polish 3: the call screen uses the peer's display name from the call payload (no more "Peserta 1") and shows the peer's profile photo instead of initials when their camera is off; the mini window is larger (168×232) with rounded corners and no overscan for a clearer picture; native picture-in-picture now reports its mode to Flutter (`pipModeChanged`) so the stage renders the crisp cover video without the blurred fill and hides the chrome; and CallKit avatar URLs are logged (`callkit-avatar`) to diagnose missing photos. |
| 2026-11-30 | 0.12.110+126 | Call polish 2: the mini window shows the remote speaker when the bridge delivers video and falls back to the local camera otherwise, with an expand button back to the call; mute/camera state is reported both in MUC presence (with Jitsi namespaces, sent twice) and as an `EndpointMessage` (`sekitarin-mute`) so a camera-off peer shows initials instead of a black frame; a video watchdog re-requests constraints/source negotiation when no frames arrive for 6 s (intermittent no-video diagnosis); the mini window no longer draws a line under its timer; and ending a call closes the local session and finishes a picture-in-picture window immediately. |
| 2026-11-30 | 0.12.109+125 | Call polish: statistics/diagnostics removed from the call menu; two-letter initials when a camera is off and remote mute state now comes from MUC presence (the client resends presence on mute/camera changes) so turning a camera off shows initials instead of a black/frozen frame; avatar media is readable without a bearer token (native CallKit could not load it on a cold start) and the outgoing screen passes the token; the corner preview overscans 4 % to hide decoder edge lines; auto picture-in-picture is owned by `CallSession` (stays enabled while minimised) with `onUserLeaveHint` fallback for Android < 12; and a remote hang-up closes the local session immediately (previously the screen stayed black until Jicofo timed out). |
| 2026-11-30 | 0.12.108+124 | Call UX: camera-off shows initials with no corner preview, voice calls turn the screen off via the proximity sensor (earpiece only) and show the peer photo on the outgoing and CallKit screens (authenticated avatar headers), the red button hangs up immediately (menu moved to long-press), remote video is never cropped (`FitVideoView`: blurred mirrored fill), the local preview grows while controls are visible, statistics/diagnostics sit on top of the More sheet, and the chevron/back now minimises into an in-app floating mini call window over the chat instead of leaving the app (CallSession keeps the WebRTC client alive). |
| 2026-11-30 | 0.12.107+123 | Fix two app windows when accepting a call: the activity used `launchMode=singleTop` with an empty `taskAffinity`, so CallKit's full-screen intent (and the bring-to-front launch) created a second task/instance. It is now `launchMode=singleTask` with the default affinity, so accepting always reuses the running app. |
| 2026-11-30 | 0.12.106+122 | Callee fix (real cause): CallKit accepts from a heads-up notification leave the app in the background, so the call route was pushed while paused, never built, and the call was ended — the callee landed back on the chat. The activity is now brought to the front (`bringToFront`) and the app waits up to 20 s for `AppLifecycleState.resumed` before pushing the call screen; if it is still backgrounded, the call stays answered with no route and the resume retry opens the screen when the user returns. |
| 2026-11-30 | 0.12.105+121 | Calling screen (`Panggilan video…`) rebuilt as a centred full-screen dark page (avatar, name, state, red hang-up), CallKit is dismissed right after answering so it cannot cover the call screen, and a resume-time retry opens the call screen for an answered call that never reached it (cold-start accepts). |
| 2026-11-30 | 0.12.104+120 | Call screen: a fatal signalling failure (cannot connect, or the WebSocket dies mid-call) is shown as an error pill and closes the call after 6 s instead of leaving a frozen screen. |
| 2026-11-30 | 0.12.103+119 | Call fixes: an XMPP ping every 20 s keeps the Cloudflare/proxy WebSocket alive (it closed after exactly 60 s idle, removing the participant and freezing video), the callee waits up to 15 s for the root navigator before opening the call screen (first accepted CallKit call no longer skips it), dock buttons scale down to fit narrow phones with 16 px side padding, grid/spotlight modes with animated switches (tap a tile to spotlight, dominant speaker from the bridge), Jitsi endpoint reactions with floating emoji, and Android picture-in-picture: back/chevron shrinks the call to the system mini window and auto-PiP on home (Android 12+). |
| 2026-11-30 | 0.12.102+118 | Video-call screen redesigned to match InfinityOne Flutter: auto-hiding top bar (name, timer, connection dot, participant count), full-screen stage with draggable/snapping picture-in-picture and double-tap swap, participant grid for group calls, avatar fallbacks, status pills, gradient control dock (mute, speaker switch popup, camera with flip badge, More sheet, end menu), participants sheet and copyable call diagnostics. Media/negotiation logic unchanged. |
| 2026-11-30 | 0.12.101+117 | Put every bridge source-map SSRC on its own m-line like lib-jitsi `addMlineForNewSource` (fresh mid, `remote-video-N` msid, `sendonly`), since a second SSRC on an existing m-line is ignored by libwebrtc; the call screen now shows the real `remote-video-N` track instead of the never-fed mixed track, and periodic `webrtc-stats` (in/out video bytes, frames decoded/encoded, renderer ids) is uploaded for diagnosis. |
| 2026-11-30 | 0.12.100+116 | Bind bridge source-map SSRCs to the **existing** audio/video m-line (like lib-jitsi `processSourceMap`) instead of a new m-line, which libwebrtc never fed with RTP; add diagnostics for source-map, negotiation start/applied/error and remote track events. |
| 2026-11-30 | 0.12.99+115 | Fix voice/video calls that connect but carry no media: the synthesized Jingle offer now marks the first audio and video m-line `sendrecv`, so the WebRTC answer includes local SSRCs and the session-accept keeps both audio and video instead of dropping audio; Jicofo's `focusjid` attribute is parsed so peer presence and video source requests are no longer swallowed as focus. iOS adds the microphone usage description plus audio/VoIP background modes. |
| 2026-11-30 | 0.12.98+114 | Chat date separators are no longer pinned: each day shows a single rounded date chip that scrolls with the conversation, so old dates never stack or leave a white header panel. |
| 2026-11-30 | 0.12.97+113 | Added `AppNetworkImage` (loading progress + error placeholder) and applied it everywhere, including avatars (lowest-quality `cacheWidth`), feed/profile/chat thumbnails; full-resolution only in the photo viewer. |
| 2026-11-30 | 0.12.96+112 | Tablet/landscape feed uses `MasonryGridView` with 12 px side padding: variable-height cards pack without empty gaps at new rows; feed images decode at 720 px with `FilterQuality.low` and a progress placeholder, while the photo viewer loads the full-resolution image with its own progress indicator. |
| 2026-11-30 | 0.12.95+111 | Chat sticky date headers no longer show two dates at once: only the chip has an opaque backing (scaffold colour) that covers the previous pinned chip, while the rest of the header stays transparent. |
| 2026-11-30 | 0.12.94+110 | Tablet feed grid fills the full content width (no side padding and no 1240 dp clamp), so the last column touches the right edge. |
| 2026-11-30 | 0.12.93+109 | Instagram-style comment replies (one-level threading, `parent_comment_id`), comment like buttons with time-ago in the comments sheet, and aggregated notifications: one unread row per post/comment target with "Asep Kamaludin dan N lainnya …" for post likes/comments and comment likes/replies; tapping a notification opens the post and highlights the related comment. |
| 2026-11-30 | 0.12.92+108 | Feed: business-type badge on avatars, tap photo opens the standard zoom viewer, multi-photo posts render as a swipeable PageView with dot pagination, post creation allows up to 5 photos with drag-to-reorder (upload order preserved), comment rows show time-ago and a heart like button (new `POST /comments/{id}/like` + migration), and the post three-dot menu sits slightly further right. |
| 2026-11-29 | 0.12.91+107 | Profile polish: name/handle vertically centred with the avatar, the lower profile content has 12 px side padding while the profile panel stays full-bleed, the switch-account sheet shows each account avatar with a business-type badge, and the photo viewer is extracted to `showPhotoViewer` (no action buttons). |
| 2026-11-29 | 0.12.90+106 | Own profile: switch-account button moves to the AppBar beside Settings, account type text is removed, business accounts show a type badge on the avatar, the profile panel is full-bleed with square corners, and tapping the photo opens a zoomable viewer with a "Ganti foto" action for personal accounts. |
| 2026-11-29 | 0.12.89+105 | Tablet feed switches to two columns from 520 dp of content width (three from 1000 dp) so 7–8" tablets and split-screen also get columns, and the rounded panel has an outline border. |
| 2026-11-29 | 0.12.88+104 | Tablet feed uses a two-column grid from 680 dp of content width (tablet portrait with the nav rail now gets two columns) and each post is a rounded (16 px) panel with elevation/shadow and clipped edges. |
| 2026-11-29 | 0.12.87+103 | Tablet feed: distance is shown again, card heights vary (Wrap instead of fixed grid extent), cards use a distinct `surfaceContainerHigh` panel colour, and portrait posts are separated by a divider. |
| 2026-11-28 | 0.12.86+102 | Chat initial scroll keeps sticking to the bottom through late image/sliver changes until the user scrolls (10 retries + ScrollMetrics listener). Profile uses an explicit themed background (no transparent black in light mode). Feed: own posts hide distance and badge, contact source is icon-only, tablet grid hides source/distance, cards have equal height, edge-to-edge images without radius, and image width fills the card. |
| 2026-11-28 | 0.12.85+101 | Theme setting in Settings (Sistem / Terang / Gelap), persisted in SharedPreferences via `ThemeController` and applied to `MaterialApp.themeMode` immediately; maps stay light regardless. |
| 2026-11-28 | 0.12.84+100 | Contacts list is full-bleed (no side padding, no card radius, compact rows with dividers). Single-column (phone portrait) feed posts are full-bleed too: no card radius, edge-to-edge images, reduced padding. |
| 2026-11-28 | 0.12.83+99 | Maps stay light in both themes (Google tiles are no longer inverted in dark mode); POI badges remain hidden via `apistyle`. |
| 2026-11-28 | 0.12.82+98 | Auto update checks are no longer throttled to 6 hours: the app checks on open/resume at most every 15 minutes and the WorkManager periodic check runs hourly, so new releases surface without pressing "Cek update". |
| 2026-11-28 | 0.12.81+97 | Google map tiles use `apistyle=s.t:2|p.v:off` so Google's built-in POI badge icons are hidden while roads and street labels remain. |
| 2026-11-28 | 0.12.80+96 | Update badge now appears without closing the app: `queued` status is persisted, `UpdateService` polls it while the app is open and, after ~15s on Wi-Fi, downloads in-app (with progress) if WorkManager is delayed; status also refreshes on every resume. Settings shows download progress. |
| 2026-11-28 | 0.12.79+95 | Settings shows the installed app version/build so update state is easy to verify; no functional change to the updater (version-name comparison from 0.12.78). |
| 2026-11-28 | 0.12.78+94 | Fix update detection: split APKs add 1000×ABI to `versionCode` (arm64 = +2000) so `PackageInfo.buildNumber` cannot be compared with the manifest's base build; updates are now decided by version name (`isNewerVersion`). Manifest build for this release is `2094` (2000+94) so already-installed 0.12.76/0.12.77 clients, which still compare versionCode, also see the update. |
| 2026-11-28 | 0.12.77+93 | All maps use Google road-map tiles (`mt{s}.google.com/vt?lyrs=m`, no API key) through the shared `ThemeMapTileLayer`; dark mode still inverts the tiles. |
| 2026-11-28 | 0.12.76+92 | Automatic background updates: `UpdateService` checks `/app/latest` on start/resume and enqueues a **WorkManager** download constrained to Wi-Fi (continues when the app is closed), verifies the APK SHA-256/size and stores it in app support; a Badge update icon appears in the header only when the APK is ready (tap → Pasang), Settings uses the same service with background status, and the installer asks for "install unknown apps" once. Manifest now carries `sha256`/`size`. |
| 2026-11-28 | 0.12.75+91 | Member picker, new-chat and add-contact now accept **personal accounts only**; plain text filters the saved contacts, while username search requires a leading `@` and is an exact handle lookup (`@aska` never returns `askam`). Reactions have no border/background at all. |
| 2026-11-28 | 0.12.74+90 | Reaction chips lose the outer pill border/background (only the blue selected outline remains); group add-member opens a sheet with saved contacts plus live username search for non-contacts; forwarding uses a dedicated picker (recent chats + contacts + username search, no "Buat grup") and a WhatsApp-style mirrored reply icon. |
| 2026-11-28 | 0.12.73+89 | Chat list: pin icon is blue and mute is red, the unread badge sits beside the three-dot menu (same centre line). Chat: long-press → Teruskan forwards text/location/media to any chat (media is downloaded and re-uploaded as a private copy). Server: new `POST /conversations/{id}/delivered` lets the receiver mark messages delivered as soon as they arrive over WebSocket (not only when the thread is opened), so one/two/blue ticks update live; the chat list also refreshes its preview when the last message is deleted. |
| 2026-11-28 | 0.12.72+88 | Chat opening now really starts at the newest message (initial positioning jumps and re-jumps while images/slivers settle, stopping as soon as the user scrolls); reactions are drawn as an overlay in the bubble margin so they no longer change row height; sticky date headers have a transparent background (only the date chip is visible); typing a message saves a per-conversation draft that the chat list shows as green `Draft: …` with no time or ticks, restored when reopening the chat and cleared on send/logout. |
| 2026-11-28 | 0.12.71+87 | WhatsApp-like chat opening: messages are cached on disk (`ChatCache` JSON files under app support, 200 per chat, written debounced and cleared on logout) and hydrated before the first frame, so reopened chats paint instantly without a spinner; the first positioning uses `jumpTo` instead of an animated scroll (no downward slide), auto-scroll only runs when near the bottom or for your own message, and scrolling up loads older pages (`before_id`) while keeping the position steady. |
| 2026-11-28 | 0.12.70+86 | Chat list polish: the time follows the last-message preview after a middle-dot separator (not pinned to the right edge), pin/mute icons move before the conversation name, and the three-dot menu is vertically centred again instead of top-aligned. |
| 2026-11-28 | 0.12.69+85 | Contacts list keeps only the name/username search field (Semua/Personal/Bisnis/Online chips removed); chat-list filter chips use compact padding with a 10 px rounded border; chat rows are a custom Material/InkWell layout with the three-dot menu overlaying the name line at the right edge and the time at the far right of the last-message line. Server: conversation payloads include the last message's delivery/read receipts so the chat-list tick matches the room (one/double/blue). Not deployed yet (build on hold). |
| 2026-11-28 | 0.12.68+84 | Chat-list preview shows the outgoing message tick before the last-message text (one check sent, double check delivered, blue double check read); `message.created`, `messages.delivered` and `read.updated` now update the preview in place instead of reloading the whole conversation list, so sending no longer makes the list flash/jump. |
| 2026-11-28 | 0.12.67+83 | Contacts get a top text filter (name/username); add-contact result text and Tambah button no longer collapse (inline `minimumSize` overrides the theme's infinite-width `Size.fromHeight`), so the name is visible in dark mode and the button sits on the right; chat-list three-dot menu aligns with the name line. Server: fix post comments failing with `Unknown column 'handle'` (viewer account is resolved before the query chain) so comments post and the post owner gets a `post_comment` notification. |
| 2026-11-28 | 0.12.66+82 | Contacts list: per-row message, voice, video and three-dot actions (delete contact with icon) plus Semua/Personal/Bisnis/Online filters. Chat list: top text filter (name or message body) and Semua/Personal/Grup/Bisnis chips. Add-contact results now scroll into view after the keyboard closes (name and Tambah button were below the fold) with a fallback for single-account responses; new-chat results show only the green online dot, no status text. |
| 2026-11-28 | 0.12.65+81 | Remove the Server API row from Settings; add icons to chat-list and chat-room menus; add-contact and new-chat results only show `Online` (never `Offline`) and the add-contact card drops the account type and puts `Tambah` on the right. Server: account lookup/search now carry presence/location/device activity and the API treats recent authenticated activity as online, so online status is correct without location sharing. |
| 2026-11-28 | 0.12.64+80 | Tablet landscape (>=980 dp) Chat tab is a two-pane master/detail: conversation list on the left, the selected room on the right with the row highlighted, an empty-state pane before selecting, and notification taps selecting the thread instead of pushing a route. |
| 2026-11-28 | 0.12.63+79 | Update row uses a custom Row so the `Pasang` button no longer squeezes `Cek update` downwards (row tap installs when ready); the Post feed becomes a 2/3-column grid on tablet landscape; add-contact results show the name, handle, online/offline status and a full-width `Tambah ke kontak` button. |
| 2026-11-28 | 0.12.62+78 | New-chat search by username for anyone (not only saved contacts), live as you type, with online/offline dots and labels (personal `is_online`, business `is_active`) plus voice/video call buttons that first create the direct conversation so calling a non-contact is allowed. Own accounts are filtered out. |
| 2026-11-28 | 0.12.61+77 | Tablet rail no longer repeats the logo (it is already in the header). Add-contact/search fixes: the keyboard is dismissed and the list scrolls to the result, the result name/handle stay on one line, and the new-chat sheet height follows the visible area so results are not pushed below the keyboard. |
| 2026-11-28 | 0.12.60+76 | Tablet/landscape layout: screens from 700 dp wide use a left NavigationRail (with the app mark and labels) instead of the bottom bar, and the chat list, feed, call log and chat bubbles are width-capped so they stay readable on tablets in portrait and landscape. |
| 2026-11-28 | 0.12.59+75 | New glossy pin/map/chat brand icon: replaced the in-app header/login logo, all Android launcher icons (including a white adaptive icon) and all iOS AppIcon sizes; the original upload was removed after generating the assets. |
| 2026-11-28 | 0.12.58+74 | Keep users signed in like a messenger: refresh tokens are long-lived (10 years) and no longer rotate on every refresh (the server only rotates the 1-hour access token), the app retries a 401 with the just-renewed token for 15s instead of refreshing again, and secure storage writes the refresh token first. Fixes the repeated logout after login caused by cached media requests returning 401 with the previous token. |
| 2026-11-28 | 0.12.57+73 | Send `ReceiverVideoConstraints` on every remote track event (audio and video, including tracks that were already rendered) like ISP-2194, instead of only once per video track. |
| 2026-11-28 | 0.12.56+72 | Request video for the peer endpoint source (`<endpoint>-v0`, as ISP-2194's `sendSourceVideoTypeMessage` does) instead of only the JVB mixed source, and resend `ReceiverVideoConstraints` after media connects, when peer presence joins, when a remote video track arrives, and after source-map renegotiation (with the 2.5s/4.5s retries Jitsi uses). |
| 2026-11-28 | 0.12.55+71 | Fix media end to end: the data m-line is now part of the BUNDLE group (it was appended after the remote SDP was generated, so libwebrtc negotiated an unbundled DTLS transport JVB never completed and no SCTP/data channel ever opened); render remote video tracks that arrive without an attached MediaStream; keep a camera track on voice calls so the in-call camera button works without renegotiation; ignore the CallKit ACTION_CALL_ENDED emitted while dismissing the incoming screen until the in-app call reports media connected (it ended freshly answered calls after ~1s). |
| 2026-11-27 | 0.12.54+70 | Use the exact unordered `custom` Colibri auxiliary data channel from ISP-2194 (the browser-only JVB label produced no source-map events in our native client); request bridge + participant sources and upload data-channel state diagnostics. |
| 2026-11-27 | 0.12.53+69 | Use Jitsi's required `JVB data channel` label and Colibri protocol; explicitly request the bridge video source (`jvb-v0`) while also requesting mapped participant sources. |
| 2026-11-27 | 0.12.52+68 | Keep receive-only video in the Jingle answer and map it to `senders=initiator`; fix CallKit end-event race that could decline an answered call, dedupe active CallKit IDs, and mark CallKit connected only after media opens. |
| 2026-11-27 | 0.12.51+67 | Keep recvonly video in Jingle session-accept (without requiring local video SSRC), mark it `senders=initiator`, and retain per-m-line audio/video/data ICE credentials. Added regression test. |
| 2026-11-27 | 0.12.50+66 | Send SourceVideoTypeMessage and ReceiverVideoConstraints on JVB data-channel open and when peers join; preserve call-debug uploads (fix broken retention that deleted every diagnostic row). |
| 2026-11-27 | 0.12.49+65 | Delay opening the WebRTC call screen until the app is resumed (CallKit accept leaves the Flutter activity in the background, which previously dropped the route on the callee). CallKit's incoming notification is dismissed before joining. |
| 2026-11-27 | 0.12.48+64 | Use our local ICE credentials/fingerprint for the data content in the Jingle session-accept (it previously carried JVB's credentials from the offer, causing 401 connectivity checks and DTLS timeouts). |
| 2026-11-27 | 0.12.47+63 | Fix duplicate incoming-call notifications: dedupe by call id across WS/FCM, suppress WS ringing while backgrounded, and dismiss the CallKit incoming UI immediately on accept. |
| 2026-11-27 | 0.12.46+62 | Use the applied local description (not the raw createAnswer SDP) for the Jingle session-accept and escape transport attributes; fixes ICE 401/DTLS timeout when the answer credentials were not yet final. |
| 2026-11-27 | 0.12.45+61 | Temporary call diagnostics: the client uploads the Jingle offer, remote SDP, local SDP and session-accept to `/me/call-debug` so the DTLS/media failure can be inspected server-side. |
| 2026-11-27 | 0.12.44+60 | Apply Jitsi source-map renegotiation (VideoSourcesMap/AudioSourcesMap from the data channel) so JVB starts sending RTP; added media renegotiation diagnostics. |
| 2026-11-27 | 0.12.43+59 | Announce audio/video sources in the XMPP presence (`SourceInfo`) so Jicofo includes media sections in the session-initiate. |
| 2026-11-27 | 0.12.42+58 | Show live WebRTC media diagnostics (ICE/DTLS state, inbound/outbound KB, remote track counts) on the call screen to debug missing audio/video. |
| 2026-11-27 | 0.12.41+57 | Fix the Jitsi XMPP WebSocket handshake: connect with the `xmpp` subprotocol (the server rejects connections without it with HTTP 501) and add on-screen connection diagnostics. |
| 2026-11-27 | 0.12.40+56 | Removed the Jitsi WebView fallback and `flutter_inappwebview`: calls use only the custom WebRTC screen; a failed connection now ends the call with a message. |
| 2026-11-27 | 0.12.39+55 | Custom WebRTC call screen (flutter_webrtc + Jitsi XMPP/Jingle, ported from InfinityOne ISP-2194) with mute/camera/speaker/switch controls; falls back to the Jitsi web view if the connection cannot be established. |
| 2026-11-27 | 0.12.38+54 | Request microphone/camera permissions before the native Jitsi join (the SDK starts a mic foreground service) and fall back to the WebView when the native conference drops with an error within 45s. |
| 2026-11-27 | 0.12.37+53 | Pin `jitsi_meet_flutter_sdk` 12.1.5 (matching the 2.0.11031 server) for the native Jitsi call UI, with automatic WebView fallback when the SDK cannot connect. |
| 2026-11-27 | 0.12.36+52 | Full-screen Jitsi call UI (our AppBar removed) so the call looks like the Jitsi app; only a small floating back button remains. |
| 2026-11-27 | 0.12.35+51 | Leaving a call from Jitsi's own hangup button is detected in the WebView and ends the call for both sides; the other device closes its call screen immediately. |
| 2026-11-27 | 0.12.34+50 | Pass the Jitsi JWT in both the URL query and hash; WebViews that drop the fragment no longer show "Authentication required". |
| 2026-11-27 | 0.12.33+49 | Calls now run the Jitsi web app inside an in-app WebView (native Jitsi SDK removed after "You have been disconnected"); mic/camera permissions requested in-app, browser fallback when the WebView cannot render, APK back to ~27 MB. |
| 2026-11-27 | 0.12.32+48 | Call liveness: while in a call the app sends `/calls/{id}/heartbeat`; the backend ends answered calls silent for 3 minutes, dismisses stale CallKit UI on launch, and hangs up Jitsi when the other side ends the call. |
| 2026-11-27 | 0.12.31+47 | Fix call start failing (push queue rejected NULL notification) and blank Jitsi screen (release build now unminified); Jitsi token `sub` matches the working webcasting token (`jitsi.ckamal.com`). |
| 2026-11-27 | 0.12.30+46 | Call polish: outgoing call notification is marked connected while in Jitsi and cleared when the call ends. |
| 2026-11-27 | 0.12.29+45 | Voice/video calls via Jitsi (`jitsi.ckamal.com`): 1:1 calls ring through CallKit/full-screen notification, group calls only show an in-chat banner with join, Log Telepon filled with call history and call-back, mic/camera permissions. |
| 2026-11-27 | 0.12.28+44 | Chat menus in list + room (pin, mute, clear all, add contact, delete/leave), group notification mute, pin/mute icons by the name, wider name layout, logout exits app, login password visibility toggle. |
| 2026-11-27 | 0.12.27+43 | Pin/unpin personal and group chats; business availability requires owner personal online and hides inactive businesses from the map; UI polling pauses in background while GPS/WebSocket stay connected. |
| 2026-11-27 | 0.12.26+42 | Opening a chat marks that conversation read (incl. cached messages) and clears only its notification; chat list reloads on app resume; personal online dots derive from recent location/presence (2 min); business status dots reflect `is_active`. |
| 2026-11-27 | 0.12.25+41 | Reactions/copy on long-press, per-user/full message delete, group last-sender preview, compact bubble timestamps, faded deleted text, online/active dots for personal+business accounts in chat/contacts, login/settings cleanup, and chat badge suppression while on Chat tab. |
| 2026-11-27 | 0.12.24+40 | Release build: notification channel with sound/high priority; direct typing shows no name; chat scrolls above keyboard; touch sound + bubble fade/slide animation; full-bleed chat list; message status ticks (clock/sent/delivered/read); optimistic sending; long-press delete for me/everyone. Signed with debug key for internal testing. |
| 2026-11-27 | 0.12.23+39 | Fix login/register payload: `_devicePayload` is async and must be awaited, otherwise JSON encoding fails with “Instance of Future<Map>” and login never reaches the server. |
| 2026-11-27 | 0.12.22+38 | Login diagnostics: detailed network/TLS/timeout errors and a “Tes koneksi ke server” button on the login screen showing API URL/status. |
| 2026-11-27 | 0.12.21+37 | Force-reset FCM token from Settings to replace stale/invalid tokens (`deleteToken` + new token registration). |
| 2026-11-27 | 0.12.20+36 | Push diagnostics: device login now reports the real app version; FCM token registration retries after login/resume; Settings shows “Notifikasi push” status and a manual re-register action. |
| 2026-11-27 | 0.12.19+35 | Android relaunch as **Sekitarin** with package `com.kamal.sekitarin`; Firebase client config + FCM push (token registration, background notifications, notification-tap to chat), Android 13 permission; WebSocket auto-reconnect and live chat-list/badge refresh. Installing this build replaces the old `net.emetrotel` package, so the old app must be uninstalled first. |
| 2026-11-27 | 0.12.18+34 | One combined Chat list for all accounts: incoming business chats render “my business avatar/name < sender”, outgoing business chats show the target business; replies use the thread’s own account. Profile edit button hidden for business accounts. |
| 2026-11-27 | 0.12.17+33 | Group avatars visible to every member and refreshed live; map follows dark mode via a free tile filter and marker icons scale with zoom; direct chats are scoped per account (all account types) with an active-account chip; chat supports photo and file attachments (PDF/Word/Excel/TXT/ZIP). |
| 2026-11-27 | 0.12.16+32 | Fix random logouts: refresh is single-flight (parallel 401s share one rotation) and only a rejected refresh token clears the session — network/timeout/429/5xx keep it. Backend refresh rotation now updates only if the old token still matches, returning 401 on races. |
| 2026-11-27 | 0.12.15+31 | Map driver markers use bare vehicle icons (no circle); the header profile button shows the active account photo and, for non-personal accounts, a bottom-right badge with that account type's icon; nearby distance is now returned for own/contact posts too and shown whenever known. |
| 2026-11-27 | 0.12.14+30 | Tapping a profile that belongs to any of your accounts (not just the active one) switches to it and opens the existing Profile page; other accounts open the read-only posts profile. |
| 2026-11-27 | 0.12.13+29 | Map self marker is now a location icon; chat headers show call + video-call buttons (group: video only, no-op for now); feed/post/comment avatars and names open a read-only profile with the same post grid, or the existing Profile page when it is your active account. |
| 2026-11-27 | 0.12.12+28 | Maps reverted to light OSM tiles even in dark mode (CARTO dark tiles need a key); shared `ThemeMapTileLayer` kept for a future keyed provider. |
| 2026-11-27 | 0.12.11+27 | Group avatars are now visible to every group member (backend media access allows group-avatar media for conversation members); all maps use CARTO dark tiles in dark mode and OSM light tiles otherwise. |
| 2026-11-27 | 0.12.10+26 | Update progress is inline on the Settings “Cek update” row (no progress dialog) with adaptive MB/percent and cancel; downloaded APKs are cached per version so “Pasang” retries the installer without re-downloading. Bottom navigation is now Chat / Peta / Post / Log Telepon (empty placeholder); profile opens from the header icon, and Settings from the profile AppBar. |
| 2026-11-27 | 0.12.9+25 | Nearby posts show their distance in the feed card (“Sekitar 850 m / 1,2 km dari kamu”, with a near-me icon) and on the post detail header; detail preserves feed distance metadata after reloading the post. |
| 2026-11-27 | 0.12.8+24 | Personal accounts now publish their position when “Bagikan lokasi” is on (business fixed pins stay put), so nearby feed works for personal users; feed falls back to public posts from the last 7 days labeled “Terbaru” when nobody is nearby; the chat list shows “sedang mengetik…” per conversation (direct and group) over WebSocket with ref-counted subscriptions. |
| 2026-11-27 | 0.12.7+23 | Feed always requests the viewer position when loading (consent no longer blocks “posts around me”) and uses a 2 km radius; backend feed default radius is now 2000 m. |
| 2026-11-27 | 0.12.6+22 | Group map opens on the user's own GPS position (with a recenter button and 1-hour share that auto-grants consent); Android header shows only the Sekitarin mark without the adjacent wordmark. |
| 2026-11-27 | 0.12.5+21 | Chat header shows the conversation photo before the name for both direct and group chats (no avatar in AppBar actions); group avatars get a group badge overlay in the header, chat list, and Group Info. |
| 2026-11-27 | 0.12.4+20 | Feed posts and direct-chat rows now show the poster/peer profile photo (backend peer payload includes handle + avatar); new Contacts list screen replaces the empty search page, with add-contact FAB; direct chat offers “add to contact” when the peer is not saved; sent bubbles use a darker container in dark mode with readable metadata text. |
| 2026-11-27 | 0.12.3+19 | In-app update shows download progress (percentage, MB downloaded/total, status, cancel/close) before opening the installer; header/login logo now uses the blue app icon (`assets/brand/app_icon.png`) instead of the custom teal mark. |
| 2026-11-27 | 0.12.2+18 | Per-group location sharing switch in Group Info (profile-level toggle removed); any member can change the group photo; group chat always shows the group avatar at the top-right with the standard back button restored; contacts button only on the Chat tab; chat badge clears server-side when the Chat tab is opened; unread chats highlighted with bold text + badge; Sekitarin logo on the home header and login screen. |
| 2026-11-27 | 0.12.1+17 | Chat list uses relative “time ago”; chat room adds sticky date headers (day+month, or day+month+year across years) and message timestamps show minutes-ago under 60 minutes, then wall-clock `HH:mm`. |
| 2026-11-27 | 0.12.0+16 | Group live-location map (consent-gated) + share toggle; typing indicator in direct and group chats; tap group name for Group Info, info icon removed; editable group photo; business account photo/name/username editing with business-scoped usernames (not usable for login); commenter avatar, tappable profile, delete own comment; chat notifications moved to Chat tab badge and excluded from the bell; light/dark theme following system; offline "cannot connect to server" screen with retry; in-app update checker. |
| 2026-11-26 | 0.11.3+15 | Map viewport loading, distance labels, own-location tag, relative post times, post detail/actions, business activation countdown, settings account layout. |
| 2026-11-25 | 0.11.0+14 | Orders/rides, provider catalog, business location settings, notifications, comments and post detail. |
| 2026-11-24 | 0.10.0+13 | Chat + WebSocket, contacts/blocks, group create/manage, profile photo, usernames, feed. |
| 2026-11-23 | 0.9.0+12 | MVP auth, chat list, map, feed, profile, settings. |

## Localization (mandatory)

- **Every user-facing string must be localized.** New code uses
  `AppLocalizations` (`lib/l10n/app_<code>.arb`). Legacy screens migrated in this
  round use the transitional `UiText.t(context, 'teks Indonesia', [args])`
  (`lib/l10n/ui_text.dart`) with per-module tables in
  `lib/l10n/modules/<module>_strings.dart`; convert those to ARB when a module is
  revisited. Never hardcode Indonesian or English text in widgets, dialogs,
  snackbars, buttons, empty states or notification titles.
- Business/account type names are localized with
  `businessTypeName(context, typeCode, fallback)` from
  `lib/l10n/business_types.dart` — never show the raw `type_label` from the API.
- The app ships **16 languages**: `id, en, ms, th, es, zh, ar, ja, ko, hi, vi,
  de, fr, pt, nl, fil`. Keep the list in sync between `lib/state/locale_controller.dart`,
  this file and the Settings picker.
- Workflow for any UI text change:
  1. Add/update the key in `lib/l10n/app_en.arb` (template) and `app_id.arb`.
  2. Add the same key to **all** other `app_*.arb` files.
  3. Run `flutter gen-l10n` and `flutter test test/l10n_test.dart`.
  4. `flutter analyze` must stay clean.
- Default is **Ikuti sistem** (`LocaleController.systemCode`); the choice is
  stored in SharedPreferences (`sekitar_locale`). A device language outside the
  shipped list falls back to **English** (`localeListResolutionCallback`).
- **Remove a language that is no longer maintained**: delete its
  `lib/l10n/app_<code>.arb`, remove its entry from
  `LocaleController.languages`, regenerate (`flutter gen-l10n`) and update this
  list. Do not keep a partial/empty ARB — the l10n test fails on missing keys.
- **Arabic is RTL**: use directional padding/alignment (`EdgeInsetsDirectional`,
  `AlignmentDirectional`) and check RTL screens when touching layout.
- Thai/Devanagari/CJK need the right font coverage; test those locales on a
  device or emulator.
- Backend error messages, push titles/bodies and aggregated notification
  sentences are localized separately (`Accept-Language` + the user's locale);
  never assume the server replies in Indonesian. **Still pending**: the API
  currently returns Indonesian messages and the push/CallKit background
  "missed call" label is Indonesian.
- `flutter gen-l10n` runs automatically on build (`generate: true`); generated
  files live in `lib/l10n/generated/` and must not be edited by hand.

## Conventions

- One tab per top-level feature under `lib/ui/`; shared widgets in
  `lib/ui/widgets/`; API access through `lib/core/api_client.dart`.
- Theme colors come from `Theme.of(context).colorScheme`; never hardcode white
  or black backgrounds so dark mode keeps working.
- Business account state is per active account (`activeAccountId`); business
  handles live in the `business` scope and must not be used to log in.
- **Business availability = the business account is active** (`is_active`,
  subscription/period). It no longer depends on the owner's personal account
  being online: active businesses stay on the map at their configured/last
  known location (fixed pin, or live presence when `location_mode=realtime`).
- Location sharing requires the `me/consents/location` consent; group map and
  live location only render members who granted it.
- Times from the API are UTC; display relative labels with helpers in
  `lib/ui/common.dart`.
- **Chat header:** show the conversation photo **before the name** for both
  direct and group chats, keep the default back button on the left, and never
  put the avatar in the AppBar actions. Group avatars always carry a small
  group badge (`lib/ui/widgets/group_avatar.dart`) in the header, chat list, and
  Group Info.
- **Location sharing is per group.** Configure it from Group Info; do not add a
  profile-level share toggle. Enabling it also grants the location consent
  needed by the API.
- **Group photo** can be changed by any member; only the group name stays
  owner-only. Backend mirrors this rule.
- **Branding:** the ByDerr logo (`lib/ui/widgets/byderr_logo.dart`) sits at
  the top-left of the home header and on the login screen. It uses the iconic
  pin + chat-bubble app icon at `assets/brand/app_icon.png` (1024 px,
  transparent, blue `#1D4ED8` squircle with a green accent). Launcher icons live
  in `android/app/src/main/res/mipmap-*/` (legacy PNG plus
  `ic_launcher_foreground.png` for the adaptive icon on `#1D4ED8`) and
  `ios/Runner/Assets.xcassets/AppIcon.appiconset/` (opaque blue background).
  The wordmark uses Plus Jakarta Sans ExtraBold (`ByDerrBrand`, OFL) and is
  spelled **ByDerr**. The notification icon is
  `android/app/src/main/res/drawable/ic_stat_byderr.png`.
  Replace all of them together when the brand icon changes.
- Chat list timestamps use time-ago; never show absolute dates there.
- **Connection retry:** when a stored session cannot reach the server (e.g. right
  after the screen wakes up), the retry screen auto-retries every 3 seconds; do
  not log the user out for network errors.
- **Battery:** map, chat-list, badge, and fallback chat polling pause while the
  app is backgrounded; GPS/presence tracking and WebSocket stay connected.
  Polling resumes and data refreshes on foreground.
- **Chat badge:** never show the bottom Chat badge while the Chat tab is
  selected; chat notifications received while the Chat tab is active are marked
  read (also when leaving the tab). Opening a conversation marks only that
  conversation's chat notifications read; resume reloads the chat list.
- **Active dots:** chat list, chat header, and contacts show a green dot at the
  avatar's top-right for active/online accounts (personal uses `is_online`,
  business uses `is_active`), grey otherwise.
- **Chat cache:** messages are cached per conversation in `ChatCache`; opening a
  chat uses the cache and only fetches messages after the last cached id. Clear
  the cache on logout, clear-chat, and delete/leave.
- **Typing label:** direct chats show only “sedang mengetik…”; groups include the
  typing member names. Keep the keyboard from hiding the last message by
  scrolling to the bottom when input focus/metrics change.
- **Message feedback:** play `MessageSound` for new incoming/sent messages and
  animate newly added bubbles once (fade + slide). Suppress the chat-list sound
  when that conversation is already open (`ChatPresence`).
- **Reactions/copy:** long-press any message opens the emoji row, “Salin pesan”
  (text only), and delete options for own messages. Reaction counts render as
  chips below the bubble; tapping a chip toggles it.
- **Message delete:** long-press an own message → “Hapus untuk saya”
  (`sek_message_hidden`, per user) or “Hapus untuk semua” (soft delete + WS
  `message.deleted`, bubble becomes “Pesan ini dihapus”).
- **Message status:** outgoing bubbles show clock (pending), one check (sent),
  double check (delivered), double check blue (read). Sending inserts an
  optimistic pending bubble immediately; replace it with the server message.
  `messages.delivered` and `read.updated` WS events update counts.
- **Chat list styling:** full-bleed rows with no card radius or side padding;
  use dividers between rows.
- **Pin:** personal and group chats can be pinned per user from the three-dot
  menu (`conversations/{id}/pin`); pinned chats sort first and show a pin icon
  next to the name. Group mute (`/mute`) suppresses chat notifications.
- **Calls:** 1:1 voice/video calls ring through CallKit (`flutter_callkit_incoming`)
  and open the custom WebRTC call screen; group calls never ring, they only publish an
  `active_call` marker on the group. Join uses a short-lived JWT minted by the
  backend; never commit the Jitsi secret. Primary call path is the custom
  WebRTC screen (`lib/services/jitsi/`, flutter_webrtc + Jitsi XMPP/Jingle).
  There is no WebView fallback.
- **Call screen:** follow the InfinityOne design (top bar, gradient dock with
  labels, draggable PiP, grid/spotlight modes, reactions, participants sheet,
  diagnostics). Back/chevron shrinks the call into Android picture-in-picture
  (`PipService`, auto-PiP on Android 12+) instead of closing it. Keep the
  signalling socket alive: the public Jitsi endpoint sits behind a proxy that
  closes idle WebSockets after 60 s, so `JitsiCallClient` sends an XMPP ping
  every 20 s; without it the participant is removed and video freezes.
- **Chat actions:** the three-dot menu exists in both the chat list and chat
  room (pin, mute for groups, clear all, add contact for unknown personal
  peers, delete/leave). Logout exits the app instead of showing login; login
  password has a visibility toggle.
- **Clear vs delete:** “Bersihkan pesan” is per-user (`cleared_before_message_id`)
  and never deletes for other members. Direct “Hapus percakapan” and group
  “Keluar grup” use the existing conversation DELETE/leave endpoint.
- **Social notifications (aggregated):** never create one notification row per
  like/comment. Use `Sek_notifier::notify_aggregated()` in
  `cms_sekitarin/web/application/libraries/Sek_notifier.php` with one
  `aggregate_key` per target:
  - `post:<post_id>:like` → “<actor> dan N lainnya menyukai post anda”
  - `post:<post_id>:comment` → “<actor> dan N lainnya mengomentari post anda”
  - `comment:<comment_id>:like` → “<actor> dan N lainnya menyukai komentar anda”
  - `comment:<comment_id>:reply` → “<actor> dan N lainnya mengomentari komentar anda”
  - Sentence rule: the first unique actor, followed by
    “dan <count-1> lainnya” when more actors exist. The same actor repeating
    (unlike/relike, multiple comments) must not inflate the count.
  - Aggregate into the existing **unread** row for that
    `user_id + type + aggregate_key` (update title/body/`data_json` and
    `created_at`). Once it is read, the next event starts a new group.
  - Skip notifying the actor about their own action. Replies notify the parent
    comment owner; a reply does not also create a `post_comment` notification.
  - Only the first row creation enqueues a push (`sek_push_queue`); updates to
    an existing group do not push again.
  - `data_json` must carry `post_id` and, for comment events, `comment_id`
    (plus `parent_comment_id` for replies). The app's notifications screen
    reads these: tapping opens `PostDetailScreen` and passes `focusCommentId`
    so the comment is highlighted/scrolled into view.
  - Titles/body are capped by the notifier (150/500 chars). Keep the sentence
    as the title; use a short excerpt (post caption/comment body) as body.
- **Landing-page screenshots:** when a UI change affects the public landing
  page, retake the screenshots from the real app and refresh the landing
  content. The phone status bar must stay clean: only the clock and the
  signal/Wi-Fi/battery cluster; no message/notification, fake-GPS, Google, or
  warning icons near the clock. Replace `cms_sekitarin/web/assets/app/*.png`,
  bump the `?v=` query and update the copy/version so the page matches the
  release.
- **Images:** always use `AppNetworkImage` (`lib/ui/widgets/app_network_image.dart`)
  so every image shows a loading progress indicator and an error placeholder.
  Profile photos/avatars must use the **lowest quality** (`lowQuality: true`,
  `thumbnailWidth` = avatar diameter in logical pixels); feed/profile grids and
  chat thumbnails also use `lowQuality` with a small `thumbnailWidth`. Only the
  full-screen viewer loads the original resolution.
- **Photo viewer:** use `showPhotoViewer` (`lib/ui/widgets/photo_viewer.dart`)
  for every in-app photo preview: black backdrop, pinch zoom 0.5×–4×, close
  button, and no extra action buttons inside the viewer. It loads the
  full-resolution image with a progress indicator.
- **Profile edit:** show the Edit button only for the personal account. Business
  accounts change name/photo/location from the business settings screen, not
  from the Profile edit sheet.
- **Direct chats are account-scoped.** Each pair of accounts has its own
  conversation, but the Chat tab shows **all threads in one list** (groups stay
  user-level). Do not add an active-account filter or a “Chat sebagai …” chip.
  Direct rows are rendered from `my_account` + `peer`:
  - message received by my business account → my business avatar/name `<` sender
    avatar/name;
  - chat I started with a business account → that business avatar/name;
  - personal-to-personal → the other person.
  Reply identity uses the conversation's `my_account_id`, never the globally
  active account.
- **Navigation:** four tabs — Chat, Peta, Post, Log Telepon. Phones show them
  in a bottom `NavigationBar`; screens 700 dp wide or more (tablets, phone
  landscape) show the same tabs in a left `NavigationRail`. On screens 980 dp
  wide or more the Chat tab is a two-pane master/detail (list left, room right,
  highlighted row, empty-state pane). Profil is opened from the top-right
  header icon; Setelan is opened from the Profil AppBar. Do not add
  Profil/Setelan back to the navigation.
- **Updater:** keep update progress inline on the Settings row, never in a
  dialog; cache the APK per version so installing can be retried without a new
  download.
- **Email verification:** new accounts stay locked in `VerifyEmailScreen`
  until `email_verified` is true. `POST /auth/register` creates a
  `verify_email` token and `Sek_mailer` sends it through the Brevo API
  (`BREVO_API_KEY`) or SMTP (`SMTP_HOST`/`SMTP_USER`/`SMTP_PASS`), falling back
  to `application/logs/sekitar-mail.log` only when neither is configured. The
  link points to `/verify-email?token=…`, which consumes the token and marks
  the user verified; the app refreshes on resume. Email and the public pages
  follow the `Accept-Language` header (`id`/`en`, everything else falls back to
  English), and the link carries `&lang=` for the browser page. Configure
  `MAIL_FROM` with a Brevo-verified sender and force IPv4 egress because only
  the IPv4 address is allowlisted. Do not re-expose `dev_verification_token` in
  production.
- **Push:** Android package is `com.kamal.sekitarin` with display name
  **Sekitarin**. Firebase config comes from `android/app/google-services.json`
  (Git-ignored) or `--dart-define`; never hardcode credentials. Push must stay
  optional so the app runs without Firebase config; FCM token
  registration/logout is handled in `AuthStore`.
- **Directions:** only **one** route may be active (`DirectionService`). Starting
  a route to another account must ask first ("Rute ke X sedang aktif. Matikan
  rute itu dan buat rute baru ke Y?") and only then replace it — never switch
  silently. The map header shows a directions icon while a route is active (tap
  to reopen `DirectionsScreen`). The business sheet exposes "Rute ke sini" only
  for accounts that are not yours. `DirectionsScreen` draws the OSRM driving
  route on the shared `ThemeMapTileLayer` and falls back to a straight line with
  the Haversine distance when the routing service is unreachable. The route page
  has a **Mulai** button: navigation zooms to 18, follows the user and shows the
  next OSRM maneuver ("Belok kanan ke …", "120 m") in a bottom card. While a
  route is active the **app header** (HomeShell) shows a pulsing directions icon
  (`ActiveDirectionButton`) that reopens the route page. Navigation state lives in
  `DirectionService.navigating`, so reopening the page keeps guidance active
  (no second "Mulai") and the map stays heading-up (rotated so the route ahead
  is above the user).
- **Identity verification:** one person = one `sek_user`. The app submits
  `e-KTP` + a selfie holding the e-KTP to `POST /api/v1/me/verification`; admins
  review it in the CMS (`Admin_verification`, menu `sek_verification`) and
  approve/reject/revoke. Approval writes `sek_identity` (unique `user_id` and
  `nik_hash`, so 1 NIK = 1 person) and verifies **every account** owned by that
  user, including business accounts created later. `verified` in API payloads is
  derived from the owner's `identity_status` (fallback `sek_account.verified_at`),
  never from a per-account manual flag. Verified badges are **green**
  (`0xFF16A34A`) on the map, business sheet, profile, chat header, contacts and
  Settings. Identity documents are private: served only to the owner and to
  admins through an authorised CMS endpoint, never in public media.
- **Business verification:** drivers/couriers verify from Setelan (shield
  button on the business account row → `BusinessVerificationScreen`). The screen
  requires an approved personal identity, uploads STNK + vehicle photo (plate
  visible) + selfie with the vehicle, and shows pending/rejected/approved.
  `business_verify_status` comes from the account payload; never derive badge
  colour from `identity_status` for business accounts.
- **Earnings/payouts:** `DriverEarningsScreen` (Bisnis → Laporan → balance card) reads `GET /me/earnings` and posts
  `POST /me/payouts` (aggregated across all driver/courier accounts). Available balance = completed paid orders
  (`amount - platform_fee`) not yet requested. Never let the app compute the
  balance locally; the server ledger is the source of truth.
- **Payment WebView:** open `payment_url` in `PaymentWebViewScreen`
  (webview_flutter). Only http(s) is rendered; other schemes (ovo://, dana://)
  are launched externally. Close when the merchant return URL is reached and
  then refresh `GET /payments/{id}`. Keep the external-browser fallback.
- **Payment badge:** the business order list renders `payment_status` +
  `payment_channel` from the API (`Lunas/Menunggu/Gagal/Tunai/Belum dibayar`).
  The channel code is mapped in the app; never derive paid state locally.
- **WebSocket resilience:** `WsClient` sends an app-level `ping` every 25 s
  and forces a reconnect when no `pong` arrives for 70 s. After a reconnect it
  emits a local `reconnected` event; screens reload silently. Do not rely on a
  single socket for critical state — push and pull-to-refresh remain fallbacks.
- **Keep the app light:** never add a repeating animation, timer or poll that
  runs while its screen is not visible. Gate `AnimationController.repeat()` on
  real activity, use the shared `CountdownText` ticker instead of per-row
  timers, avoid `setState` on whole screens for countdowns, and slow down or
  skip location sync when the position has not changed. Screens inside the
  `IndexedStack` stay alive on every tab, so their timers cost battery even
  when hidden.
- **Background location (opt-in):** `AuthStore.backgroundLocation` persists a
  single per-device switch (Setelan → Privasi → Bagikan lokasi realtime) that also grants the location consent
  and starts `Geolocator.getPositionStream` when the app is paused. Android uses
  a foreground service (`FOREGROUND_SERVICE_LOCATION`,
  `ACCESS_BACKGROUND_LOCATION`, medium accuracy, 5-minute interval) and iOS uses
  `UIBackgroundModes: location`. Sends are throttled to 290 s and stop on
  logout, revoked consent or a disabled toggle. Do not enable it by default —
  it costs roughly 1% battery per hour.
- **Map start position:** never hardcode a city centre. `LastLocation` caches
  the last successful fix (in memory + SharedPreferences, loaded in `main`);
  screens start there, then refine with `LocationService.lastKnown()` and
  `LocationService.quick()` (medium accuracy, 6 s). `sample()` stays the
  high-accuracy fix for orders. Without any position the map opens on Indonesia
  (zoom 5) with a "finding location" chip, and auto-centring is skipped once the
  user has panned the map.
- **Saved-account PIN (device only):** a 6-digit PIN locks saved-account
  sign-in. It is **never sent to the server**: the app stores `salt:hash`
  (30,000 SHA-256 rounds) per user in secure storage (`TokenStore.savePinHash`) and
  verifies locally before calling `POST /auth/switch`. `AuthStore.pinSet` reflects the signed-in user's PIN after `/me`;
  the login screen checks `hasPinFor(userId)` before switching; `PinGate` overlays `PinSetupScreen` only when the device
  has no PIN yet, and logout keeps it. Forgot PIN = clear app data or reinstall.

- **No connection = full-screen state:** `NetworkStatus` watches
  `connectivity_plus`; `NetworkGate` (installed in `MaterialApp.builder`) paints
  `NoInternetScreen` over the app when the device has no transport at all. It is
  an overlay, not a replacement, so navigation state survives the outage. On
  reconnect it calls `auth.reconnectRealtime()` and `refresh()`. A connected
  network that cannot reach the server still uses the existing
  `_ConnectionRetry` screen in `AuthGate`.
- **Order from the map lands in the chat:** `ChatOrderScreen` returns the
  created order; `MapScreen._openOrderFor` publishes the conversation through
  `openConversationRequest`, and `HomeShell` switches to the Chat tab (two-pane
  selection on tablets, pushed room on phones). Never leave the requester on the
  map after a successful order — the order card lives in the chat.
- **Badges are event-driven:** do not poll `/me` or the notification list.
  `Sek_notifier` publishes `notification.created` to the owner via
  `publish_user`; `AuthStore` debounces a single `refresh()`. HomeShell reloads
  order counts on `chat_order.updated`/`reconnected`, and the call log reloads
  on `call.*`. Polling remains only where no event exists (map business
  positions, chat presence dots).
- **Payments:** approved orders can be paid from the chat order card
  (`OrderPaymentScreen` → `POST /chat-orders/{id}/pay`). Show the VA number /
  payment URL, poll `GET /payments/{id}` every 5 s, and trust only the server
  status (callback). Never mark an order paid locally.
- **Order verification:** the chat order card shows the server-verified distance
  and a warning when `route_mismatch` is true. Drivers get **Tujuan tidak
  sesuai** (visible on approved orders) which calls
  `POST /chat-orders/{id}/destination-report`; the order is cancelled and the
  requester's mismatch counter increases.
- **Fake GPS:** `LocationService.sample()` sends `mock_location`, accuracy, speed
  and heading. The backend blocks drivers for 24 hours and the chat order card
  shows the red `driver_location_blocked` warning. Keep sending these flags.
- **Map areas:** businesses joined to an area are **hidden as individual markers**; the map shows one building (blue) or zone (green) icon at the area anchor, with a count badge. Tapping it opens `AreaBusinessSheet` (search + pagination) and the chosen business opens its normal detail sheet. Area polygons are only drawn in the CMS editor; the app map shows just the icon/badge. Businesses outside an area keep their normal icon; there is no automatic clustering. Admin overrides (`area_locked` / `area_excluded`) are managed in the CMS and must be respected by any new assignment logic.
- **Map markers:** use `MarkerLayer(rotate: true)` so labels/icons stay upright
  when the map is rotated. Google-Maps style — use the original `typeIcon` glyph
  at **20 px** in **blue** (`0xFF2563EB`) for other businesses and **grey**
  (`0xFF6B7280`) for your own accounts or inactive businesses, with a white
  halo. Verified accounts have **no check badge**: the glyph itself is
  **green** (`0xFF16A34A`). Own accounts without verification are grey. Use
  `Expanded` for the label so the glyph stays anchored when the label is on the
  left. The glyph must sit exactly on
  the coordinate: flutter_map places the point at `0.5*W*(1-alignment.x)` inside
  the marker, so compute `alignment.x = 1 - 2*iconCenter/width`. Put the business
  **name** beside the icon: right when the marker is on the left half of the
  map, left when it is on the right half (so labels stay on screen), from zoom
  15.5. Do
  not put a distance chip on the marker; the distance lives in the bottom
  sheet.
- **Maps:** use the shared `ThemeMapTileLayer`. Light mode uses the public
  Google road-map tiles (`mt{s}.google.com/vt?lyrs=m`, no API key) with
  `apistyle=s.t:2|p.v:off` to hide Google's POI badge icons. Dark mode applies
  an invert + hue-rotate filter to the same tiles. Area markers use a white
  rounded badge with a coloured border and show a white label in dark mode so
  they stay legible. Keep all map screens on this widget so the style can change
  in one place.
