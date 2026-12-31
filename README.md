# ByDerr Beta — Flutter app

Aplikasi mobile iOS/Android untuk backend `cms_sekitarin`. Status rilis:
**0.12.737+753** (APK rilis terbaru 0.12.737 build 2753) (APK rilis ditandatangani `android/app/sekitar-release.jks`;
AAB Play tersedia lewat `flutter build appbundle --release`).

Fitur utama:

- **Fitur utama rilis 0.12.737**:
  - **Polesan UI Fluent 2, landscape & dark mode**: rute/navigasi (legenda titik awal→tujuan, pin tujuan presisi, tombol Mulai ringkas, panah rute bersih), peta (filter & toolbar kompak, ikon rute panah belok, tombol rute aktif solid), feed & komentar (panel solid, border halus, tombol header solid), lembar tempat/chat baru/buat grup/info grup/peta grup, kontak, tambah kontak, kontak diblokir, log telepon, profil bisnis (rating + tombol **Pesan / Etalase / Order** sesuai jenis bisnis), checkout order dua kolom di landscape.
  - **Mention grup**: ketik `@` menampilkan saran anggota + `@all`; mention disorot beda font di bubble; anggota yang di-tag (termasuk `@all`) tetap menerima notifikasi walau grup di-silent.
  - **Peta offline**: dialog unduh bisa ditutup/dibatalkan dan tertutup otomatis setelah selesai.
- **Fitur utama rilis 0.12.736**:
  - **Polesan UI Fluent 2 + landscape hemat ruang**: sheet detail bisnis, pilih titik & hasil titik di peta, bisnis sekitar, favorit; tab Bisnis (Pesanan, Laporan, Rating); Feed (filter/live/stories/header/media landscape); Start Live & layar siaran host (dua panel di landscape + kontrol lebih rapat).
  - **Konsistensi & aksesibilitas**: ikon lokasi/fokus/rute/titik tujuan diseragamkan, tombol aksi 44 dp, kartu solid Fluent dengan radius 8, segmented control & ToggleButton standar, dukungan light/dark dan 16 bahasa.
- **Fitur utama rilis 0.12.735**:
  - **Label filter Log Telepon**: `Missed / Incoming / Outgoing` memakai kunci terlokalisasi `Tidak dijawab / Panggilan masuk / Panggilan keluar` (sebelumnya label keluar memakai string “Sign out”).
- **Fitur utama rilis 0.12.734**:
  - **Perbaikan back button & header ganda**: hapus AppBar ganda di Log Telepon (header + back dari ChatList + body CallLog), tombol back otomatis `AppBar` untuk halaman pushed, pemulihan back di detail order saat loading dan status panggilan; halaman Appearance & Settings terverifikasi punya tombol Back di perangkat.
  - **Verifikasi perangkat**: APK release dipasang di HP TECNO LF7n dan dicek langsung (Chat, Settings, Appearance, Log Telepon, menu docked).
- **Fitur utama rilis 0.12.733**:
  - **Menu docked (tidak floating)** + audit desain paralel seluruh layar Fluent 2: pencarian/header/overflow, spacing, radius 4/8, sheet/dialog scroll-safe, padding bawah untuk bottom bar docked.
  - **Back button otomatis** di shared `AppBar` untuk semua halaman pushed, plus perbaikan tombol back/close yang hilang (Log Telepon, detail order loading, status panggilan, dll).
  - **Bebas Material di UI**: seluruh ikon Material diganti `FluentIcons`, `MaterialLocalizations` diganti helper Fluent/intl, `material.dart` dihapus total dari `lib` & test, `showAppToast` memakai `displayInfoBar` bawaan Fluent, `AppButton`/`AppTextField`/`AppIcon` custom dihapus, `uses-material-design: false`.
- **Fitur utama rilis 0.12.732**:
  - **Polesan Fluent 2 + menu floating**: `AppScaffold` tanpa padding ganda (default nol), `AppBar` Fluent dengan safe-area status bar, title 17 w600, spacing leading/actions dan hairline bawah, `VisualDensity.compact`; **menu bawah kembali floating** sebagai pill mica translusen dengan efek hover/selected, badge angka, avatar profil, dot notifikasi, dan konten yang mengalir di belakang menu dengan inset aman.
- **Fitur utama rilis 0.12.731**:
  - **Migrasi penuh UI ke Fluent 2 (`fluent_ui`)**: seluruh 149 file UI dimigrasikan dari widget Material ke Fluent 2 (FluentApp, FluentThemeData, NavigationView/command bar, ContentDialog, InfoBar, TextBox, ComboBox, ToggleButton, DatePicker/TimePicker, FluentPageRoute, MenuFlyout); aksen dinamis OS dipertahankan dengan fallback biru ByDerr `#1D4ED8`; palet semantik harmonis lewat `SekitarPaletteScope`/`context.sekitar`; jembatan Material dihapus.
  - **Surface native Fluent**: splash Android light `#F3F3F3`/dark `#202020`, CallKit accept `#107C10`/decline `#C42B1C`, iOS launch background adaptif, web manifest/index, dan window desktop diperbarui.
- **UI Fluent 2 (`fluent_ui`)**: seluruh layar Flutter dimigrasikan ke bahasa desain Microsoft Fluent 2 — `FluentApp`/`FluentThemeData`, aksen dinamis OS (fallback biru ByDerr), `SekitarPaletteScope` + `context.sekitar`, `NavigationView`/bottom command bar, `ContentDialog`, `InfoBar`, `TextBox`, `ComboBox`, `ToggleButton`, `ProgressRing`, serta surface native (CallKit, notifikasi Android, splash/launcher, window desktop) bernuansa Fluent. Overlay gelap panggilan/live, struk monokrom, marker peta, dan logo tetap fixed.
- **Fitur utama rilis 0.12.730**:
  - **Material You menyeluruh**: seluruh warna aksen dan semantik UI (success/verified, warning/promo, danger, info, accent, muted, container/border) dipusatkan di `SekitarColors` ThemeExtension, diharmonisasi dengan `colorScheme.primary` dinamis, dan seluruh 59 file UI tidak lagi memakai hex hardcode untuk warna non-layout. Overlay gelap panggilan/live, struk monokrom, marker peta, dan logo tetap fixed demi kontras.
- **Fitur utama rilis 0.12.729**:
  - **Material You**: tema mengikuti palet dinamis wallpaper/aksen OS (Android 12+, Linux/Windows/macOS bila didukung) lewat `dynamic_color`; fallback konsisten ke `ColorScheme.fromSeed` dengan seed biru ByDerr `#1D4ED8` di iOS/Android lama/web. Mode terang/gelap tetap mengikuti pilihan pengguna.
- **Fitur utama rilis 0.12.728**:
  - **Perbaikan GIF chat**: bottom sheet GIF ditulis ulang sebagai StatefulWidget dengan lifecycle controller yang benar, pencarian live debounce 350 ms, guard respons async, dan endpoint backend `/api/v1/gifs/search` (pengganti API key Giphy publik yang diblokir).
  - **GIF search berfungsi kembali**: endpoint `GET /api/v1/gifs/search` (proxy backend) menggantikan API key Giphy publik yang sudah diblokir.
  - Perbaikan kecil stabilitas UI chat dan pengujian ulang layar Event sekitar.
- **Fitur utama rilis 0.12.727**:
  - **Event & tiket lokal**: buat event di aplikasi bisnis, tiket gratis/berbayar dengan pembayaran online Duitku (VA/QRIS/e-wallet), kode tiket unik, daftar peserta + check-in via kode, pengingat event, notifikasi pembatalan event, dan menu CMS **Events & Tickets**.
  - **Integrasi & keamanan**: API key partner ber-scope + Partner API (order/event/check-in) terdokumentasi di `/developers`, webhook dengan rotasi secret + kirim ulang delivery, E2EE penuh multi-perangkat dengan media terenkripsi, backup code 2FA admin, serta menu CMS **Integrations & Webhooks**.
  - **Bisnis**: resep/BOM + HPP otomatis per menu, supplier/PO/COGS, payroll + absensi geofence, webhook/auto-reply/affiliate/forecast stok.
  - **UI**: feed Post & stories lebih hemat ruang, dialog/form lebih rapat, layar API key partner & peserta event, serta branding CMS penuh **ByDerr**.
- **Fitur utama rilis 0.12.726**:
  - **Bisnis & keuangan**: keuangan bisnis (pengeluaran, laba-rugi, estimasi pajak, ekspor CSV), refund manual terpandu dengan status di detail order, absensi/shift + komisi + log aktivitas staf, izin akses staf granular, multi-outlet harga/stok per outlet + transfer stok, stok opname + filter kartu stok, saluran broadcast, booking, loyalitas, promo/voucher, ulasan & rating produk di katalog, faktur pajak + NPWP.
  - **Chat & panggilan**: Chat Rahasia E2EE untuk teks/gambar/file + kunci pemulihan, media E2EE, jadwal panggilan grup + pengingat, rekaman panggilan via LiveKit Egress + penyimpanan lokal, worker pengiriman pesan terjadwal + pengingat panggilan di latar belakang, story highlights 24 jam, referral/undang teman, riwayat & pencarian lebih lengkap.
  - **Peta & landing**: lalu lintas real-time opsional (TomTom) dengan fallback estimasi jam sibuk; landing page dua bahasa (ID/EN) otomatis mengikuti bahasa browser untuk halaman utama, fitur, tentang, kontak, privasi, cookie, Linux, syarat, refund, dan kebijakan produk.
- **Fitur utama rilis 0.12.725**:
  - **Operasional bisnis**: POS/kasir offline dengan antrean lokal dan sinkron
    otomatis; voucher/promo umum di checkout; multi-staff dengan peran
    owner/manager/staff/kasir/kurir; multi-outlet; loyalty dengan tier
    Bronze/Silver/Gold + cashback poin; analitik bisnis lanjutan (tren,
    perbandingan periode, retensi pelanggan, produk terlaris, per outlet, jam
    sibuk); impor produk dari foto (AI) dan template CSV; struk PDF di
    web/desktop.
  - **Order**: komplain/refund in-app dengan foto bukti dan tanggapan penjual;
    bukti pengantaran berupa OTP + foto; OTP tampil untuk pemesan.
  - **Chat**: edit pesan, hapus media terpisah, pencarian pesan global, stiker,
    GIF picker, poll anonim + batas waktu, serta **Chat rahasia (E2EE)** teks
    dengan kode rahasia bersama (PBKDF2 + AES-256-GCM, kunci tidak pernah ke
    server).
  - **Post & media**: video post diputar inline, tab **Reels** vertikal,
    **Stories** 24 jam.
  - **Panggilan & peta**: screen sharing di panggilan LiveKit, izin kamera/mic
    web/desktop tidak lagi memblokir; unduh peta offline (radius 1/3 km) dengan
    cache tile disk; chip info lalu lintas di rute.
- **Web (`app.byderr.com`) & desktop (macOS/Windows/Linux)**: login QR dari HP,
  PIN 6 kotak (web/desktop), panggilan masuk lewat WebSocket + Web Push FCM
  (tombol Terima/Tolak), system tray + notifikasi native desktop, pembayaran
  lewat browser eksternal, tema terang/gelap netral.
- **Iklan**: AdSense di landing page (`byderr.com`) dan AdMob banner di Profil
  serta Feed (1 banner setiap 30 post) dengan consent UMP.
- **Notifikasi order berulang** dengan chime custom (`order_chime_loop.wav`)
  dan pengingat push +15/+30/+45/+60 detik yang berhenti saat order ditangani.
- **Cek sibuk saat menelepon**: panggilan voice/video dibatalkan dengan pesan
  sibuk bila penerima/pemanggil sedang dalam panggilan ByDerr, panggilan grup,
  atau live streaming.
- Registrasi/login email + password, verifikasi email, lupa/ganti password,
  username publik (mis. `@aska.development`), dan PIN 6 digit per perangkat.
- Beranda 5 tab: **Chat**, **Peta**, **Bisnis** (bila punya akun bisnis),
  **Post**, **Profil**. **Log Telepon** dibuka dari tombol melayang di tab
  Chat; Setelan dari halaman Profil. Log berisi riwayat panggilan suara/video
  dengan tombol hubungi lagi.
- **Live + Join Live (LiveKit)**: host bisa membuka flag **Gabung**; penonton meminta bergabung, host menerima/menolak, dan peserta yang disetujui otomatis tampil live dengan kamera/mikrofon di tile video host/penonton. Akun **personal** bisa langsung siaran tanpa mengisi judul,
  produk, atau jadwal; akun bisnis tetap memakai katalog/promo/voucher. Tombol
  suka gaya TikTok bisa ditekan berkali-kali dengan animasi hati di layar
  penonton dan host; share live membawa tautan `/live/{id}`. Audiens live dan
  feed sama: kontak, diikuti, dan sekitar 2 km. Host streaming memakai
  LiveKit WebRTC (simulcast 360p adaptif, UDP/TCP fallback) agar tetap
  real-time di jaringan seluler; video ditampilkan utuh dengan latar mirror
  ringan tanpa blur berat.
- **Katalog bisnis**: kategori, SKU, berat, jadwal ketersediaan per zona waktu
  akun, opsi/varian bergrup, stok, diskon, pratinjau pelanggan, ekspor/impor
  CSV, filter/sortir, serta grid dua kolom di tablet.
- **Buat/feed Post**: pilih akun personal/bisnis + promo, audiens
  **Publik/Sekitar 2 km/Hanya kontak**, pratinjau, draft otomatis, kamera +
  galeri; feed punya simpan/bagikan/salin tautan/laporkan/sembunyikan, suka
  ketuk-dua, badge audiens, dan pil “post baru”.
- **Order warung**: keranjang qty +/−, harga diskon, stok & minimal order,
  pilih **Ambil di tempat**, **Diantar**, atau **Kirim internal** (dikirim
  sendiri oleh usaha), ongkir otomatis/AI, tolak order dengan alasan berkode,
  order pending batal otomatis 3 menit, timeline pelacakan, dan tombol
  **Cari kurir**. Alur baru: penerima mengecek/mengubah item saat order masih
  **pending** lalu **Terima order** (item terkunci); untuk **transfer** pemesan
  membayar via Duitku (VA/QRIS/e-wallet) setelah diterima dan penerima baru
  bisa memproses setelah lunas, sedangkan **Bayar di tempat** bisa langsung
  diproses lalu ditandai lunas. Saat order **selesai**, pemesan otomatis
  mendapat dialog **Beri penilaian** (bintang + catatan, maks 2 pengingat)
  seperti selesai order driver; penilaian tampil di Detail Order dan tercermin
  ke ulasan/rating usaha penyedia.
- **Struk thermal Bluetooth**: Detail Order menampilkan struk monokrom gaya
  printer thermal dan tombol **Cetak struk** (ESC/POS 58 mm lewat Bluetooth
  SPP); printer yang dipilih diingat. Cetak hanya aktif setelah transfer lunas
  atau untuk pembayaran **Bayar di tempat**.
- **Broadcast driver**: tab Broadcast di halaman Bisnis untuk akun
  driver/kurir — tawaran ride/delivery sekitar, geser kanan untuk menahan
  60 detik, **Lanjut ambil** atau **Lepas**, pengantaran aktif + riwayat.
  Pemesan juga bisa menyebar order dari peta (selain chat order).
- Chat direct/grup, buat grup, kelola anggota, ganti nama/foto grup, kirim teks,
  read receipt, penanda **sedang mengetik** (direct & grup), WebSocket + polling
  fallback. Nama pengirim grup diambil dari anggota asli, bukan judul grup.
  Daftar chat juga menampilkan “sedang mengetik…” per percakapan (langsung
  maupun grup). Header chat punya tombol **panggilan suara** dan **panggilan
  video**.
- **Panggilan suara/video**: panggilan 1:1 berdering lewat notifikasi CallKit
  dan bisa dijawab dari layar kunci. Media memakai **LiveKit WebRTC SFU**
  (token call dari backend, kamera/mikrofon publish langsung, simulcast 540p,
  dukungan reaksi via data channel); UI panggilan ByDerr menyediakan mute,
  kamera, speaker, durasi, dan mini window. Preview kamera sendiri hanya
  dicerminkan saat memakai kamera depan; kamera belakang tampil normal
  (peserta lain selalu melihat gambar normal). Panggilan grup tidak berdering,
  hanya menampilkan banner “Panggilan grup berlangsung” di dalam grup untuk
  gabung. Riwayat panggilan ada di tab **Log Telepon**.
  Kirim **foto** (galeri) dan **file** (PDF, Word, Excel, TXT, ZIP) lewat
  tombol lampiran. Chat direct terpisah per akun, tetapi semua thread tampil
  dalam **satu daftar Chat**: pesan masuk ke akun bisnis ditampilkan sebagai
  `akun bisnis < pengirim`, sedangkan pesan yang kita kirim ke akun bisnis
  menampilkan akun bisnis tujuan. Balasan memakai akun milik thread tersebut.
  Daftar chat memakai waktu relatif (“time ago”); di dalam chat ada header
  tanggal *sticky* (tanggal + bulan, atau + tahun bila beda tahun) dan jam pesan
  memakai “x menit lalu” hingga 60 menit lalu `HH:mm`.
- Ketuk nama grup untuk membuka **Info grup**; avatar grup tampil sebelum nama
  dan ikon peta di kanan membuka **peta
  anggota** yang hanya menampilkan anggota yang menyetujui share lokasi.
- **Bagikan lokasi diatur per grup** dari Info grup, jadi grup lain bisa
  ditolak. Foto grup dapat diganti oleh anggota mana pun; nama grup tetap
  khusus owner. Peta grup terbuka di posisi Anda sendiri dan punya tombol
  kembali ke lokasi saya.
- Logo ByDerr tampil di header beranda (kiri atas) dan layar login.
- **Harga awal order oleh AI**: saat pemesan memilih titik awal/tujuan lalu
  menekan **Berikutnya**, aplikasi meminta perkiraan harga ke AI (jarak,
  durasi, medan, kota, negara) dan mengisi kolom harga awal otomatis. Harga
  tetap bisa diubah. Jika AI nonaktif/gagal, kolom dibiarkan kosong atau memakai
  perkiraan dasar.
- **Verifikasi identitas**: Setelan → **Verifikasi identitas** untuk mengirim
  foto **kartu identitas** atau **SIM/driver license** + selfie memegang dokumen tersebut. Admin meninjau di CMS (Application →
  Verifikasi Identitas). Sekali disetujui, semua akun milik pengguna (personal
  dan bisnis) mendapat **badge centang hijau** di peta, panel bisnis, profil,
  header chat, kontak, dan Setelan. NIK disimpan terenkripsi, consent tercatat,
  dan **Tarik persetujuan & hapus data** menghapus foto/NIK/badge. Kebijakan
  privasi: `/privacy` (tautan di Setelan). Jika admin mengaktifkan **AI
  verification** di CMS, pengajuan dapat langsung disetujui/ditolak oleh AI;
  bila AI error atau nonaktif, pengajuan tetap menunggu peninjauan manual.
- **Kontak**: ikon kontak di topbar (khusus tab Chat) membuka daftar kontak;
  tambah kontak lewat username. Di chat personal yang belum tersimpan sebagai
  kontak, muncul ikon tambah kontak di header.
- Peta memakai tile Google road-map (tanpa API key) melalui
  `ThemeMapTileLayer`, dengan filter gelap saat mode gelap; memuat area yang
  sedang dilihat (pan/zoom, debounce 400 ms), akun freeze selalu tampil; akun realtime/driver muncul setelah
  “Bagikan lokasi” di Setelan aktif. Di bawah zoom 14.5 data tidak dimuat agar
  tidak menarik seluruh area. Update otomatis tiap 10 detik, marker “Akunmu”
  untuk akun sendiri, tap marker untuk chat/pesan. Marker pengemudi (mobil,
  motor, kurir) memakai ikon kendaraan tanpa lingkaran. Ukuran marker
  menyesuaikan zoom (mengecil saat zoom out, label jarak muncul mulai zoom 16).
  Peta otomatis memakai filter gelap pada tile OSM saat mode gelap, tanpa API
  key. Pencarian peta punya mode **Bisnis** dan **Alamat** (autocomplete
  Photon/OSM lewat backend, hasil negara perangkat diutamakan); tombol **Pilih tujuan** membuka crosshair presisi
  dengan alamat terdekat (reverse geocode) dan tombol **Rute ke sini**, tekan
  lama peta menaruh pin merah, dan ikon **bookmark** membuka daftar **titik
  favorit per pengguna** (simpan, rute, hapus). Ikon profil di header
  menampilkan foto akun aktif; akun non-personal diberi badge ikon tipe akun
  (mis. mobil untuk driver) di pojok kanan bawah.
- **Area peta**: admin menggambar poligon bangunan/wilayah di CMS
  (Application → Area). Usaha yang titiknya berada di dalam poligon otomatis
  masuk area dan di peta tampil sebagai **satu ikon bangunan** (biru) atau
  **wilayah** (hijau) dengan badge jumlah; ketuk ikon untuk membuka daftar usaha
  di area tersebut (bisa dicari) lalu buka detail usaha. Usaha yang belum punya
  area tetap memakai ikon sendiri. Poligon yang bertabrakan ditolak di CMS.
- Akun usaha: pilih **Realtime GPS** (lokasi diperbarui tiap 15 detik selama app
  aktif) atau **freeze** dengan titik yang dipilih di peta. Status
  **Aktif/Tutup** juga diatur di layar Pengaturan usaha dan tampil di peta.
  Foto, nama, dan username bisnis dapat diubah; username bisnis terpisah dari
  username personal dan tidak bisa dipakai untuk login. **Deskripsi usaha**
  dipakai sebagai kata kunci pencarian di peta, dan **lantai/unit** membantu
  driver menemukan usaha di dalam gedung.
- Feed post dari kontak + radius 2 km, label **Kontak / Sekitar (jarak) /
  Akunmu**, like, komentar, buat post, serta menu tiga titik untuk edit/hapus
  post milik sendiri. Detail post bisa dibuka dari feed atau grid profil, dengan
  daftar komentator dan aksi edit/hapus. Lokasi dipakai hanya untuk memfilter
  post sekitar (tidak dibagikan ke pengguna lain) dan diminta saat feed dimuat.
  Bila tidak ada akun yang berbagi lokasi di sekitar, feed menampilkan post
  publik 7 hari terakhir dengan label **Terbaru**. Post dengan lokasi akun
  diketahui menampilkan jarak, mis. **850 m dari kamu** — termasuk jika akun
  tersebut kontak atau akun sendiri. Post **Terbaru** tidak punya jarak karena
  lokasi akunnya tidak diketahui.
- Profil/grid post, edit nama/username, **ganti foto profil** (galeri/kamera),
  ganti password, dan **Pengaturan usaha** (aktif/tutup, realtime/freeze,
  titik peta). Tambah akun usaha ada di Setelan. Foto/nama pembuat post dan
  komentator bisa diketuk untuk membuka profil akun tersebut beserta grid
  post-nya; jika akun itu akun aktif sendiri, yang terbuka adalah halaman
  Profil yang sudah ada.
- Setelan (dibuka dari **Profil → ikon setelan**) menampilkan daftar akun
  dengan badge **Aktif/Nonaktif**, ikon GPS
  untuk akun live GPS, waktu berlaku aktif, tombol pengaturan usaha, dan aksi
  dalam layout ringkas. Akun bisnis aktif otomatis berakhir setelah 24 jam dan
  harus diaktifkan ulang dari Setelan.
- Katalog & order: lihat layanan akun dari peta, order makanan/jasa/ride,
  pembayaran tunai/transfer (transfer marketplace via Duitku setelah order
  diterima), cetak struk thermal Bluetooth, dan alur status (terima → proses →
  antar → selesai/batal).
- Notifikasi in-app: badge chat hilang saat tab Chat dibuka, dan daftar chat
  menandai percakapan yang belum dibaca (teks tebal + badge jumlah).

## Menjalankan

Butuh Flutter 3.50+ (Dart 3.14).

```bash
cd flutter_sekitarin
flutter pub get
flutter run
```

Default production:

- `API_BASE_URL` = `https://byderr.com/api/v1`
- `WS_URL` = `wss://ws.byderr.com`

Untuk development lokal di perangkat USB, siapkan port reverse dulu lalu
override lewat `--dart-define`:

```bash
adb reverse tcp:8089 tcp:8089 && adb reverse tcp:8090 tcp:8090
flutter run \
  --dart-define=API_BASE_URL=http://127.0.0.1:8089/api/v1 \
  --dart-define=WS_URL=ws://127.0.0.1:8090
```

WebSocket default memakai `wss://` (TLS) karena host sudah mendukungnya. Untuk
development lokal yang memakai gateway tanpa TLS, override dengan `ws://`.


## Build APK untuk uji perangkat

Dengan Android SDK + JDK 17 terpasang:

```bash
flutter build apk --debug
```

Hasil: `build/app/outputs/flutter-apk/app-debug.apk`. Kirim ke HP Android dan
pasang (izinkan “Install unknown apps”), atau lewat USB:

```bash
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

Debug APK memakai default production (`https://byderr.com/api/v1`,
`wss://ws.byderr.com`). Untuk mengarahkan ke server lokal saat build:

```bash
flutter build apk --debug \
  --dart-define=API_BASE_URL=http://127.0.0.1:8089/api/v1 \
  --dart-define=WS_URL=ws://127.0.0.1:8090
```

Aplikasi memakai HTTP/cleartext untuk development. Sebelum rilis produksi:

- gunakan HTTPS/WSS,
- hapus `android:usesCleartextTraffic="true"` dan `NSAllowsArbitraryLoads` di
  AndroidManifest/Info.plist,
- ganti tile OSM publik dengan tile server/penyedia yang sesuai kebijakan.

## Notifikasi push (Firebase)

Push sistem memakai Firebase Cloud Messaging dan **nonaktif jika kredensial
tidak diberikan** (aplikasi tetap berjalan normal).

1. Buat aplikasi Android `com.kamal.sekitarin` (dan iOS `net.emetrotel.sekitarApp`)
   di Firebase, lalu ambil nilai konfigurasi.
2. Salin `google-services.json` (package `com.kamal.sekitarin`) ke
   `android/app/google-services.json` (file ini di-ignore Git), lalu build:
   ```bash
   flutter build apk --debug --split-per-abi
   ```
   Alternatif tanpa file: berikan `--dart-define=FIREBASE_API_KEY=...`,
   `FIREBASE_APP_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_PROJECT_ID`.
3. Di server, simpan service account FCM sebagai
   `../cms_sekitarin/secrets/fcm-service-account.json`, lalu
   `docker compose restart sekitar-push`.
4. Setelah login, aplikasi otomatis meminta izin notifikasi dan mengirim FCM
   token ke `/me/push-token`. Tap notifikasi chat membuka percakapan terkait.

Repo sudah menyiapkan iOS: bundle `com.kamal.sekitarin`,
`ios/Runner/GoogleService-Info.plist` (di-ignore Git), entitlements
`aps-environment`, dan Background Mode **remote-notification**. Yang masih wajib
dilakukan di sisi Apple/Firebase: upload **APNs Auth Key (.p8)** ke Firebase,
set Development Team di Xcode, lalu build & signing di macOS.

## Update aplikasi

Buka **Profil → Setelan → Cek update**. Aplikasi membandingkan versi terpasang
dengan `GET /api/v1/app/latest`; jika lebih baru, APK diunduh dari
`/api/v1/app/download` dengan progres langsung di baris **Cek update**
(persentase, MB terunduh/total, tombol Batal). Setelah selesai, installer
Android dibuka (izin `REQUEST_INSTALL_PACKAGES` sudah diminta di manifest).
APK yang sudah terunduh disimpan per versi; jika installer gagal/tidak sengaja
ditutup, tombol **Pasang** membuka ulang installer tanpa mengunduh lagi.

### Keamanan & privasi chat

- Cache pesan lokal di perangkat dienkripsi **AES-256-GCM** (`CacheCipher`,
  key di secure storage); cache plaintext lama dimigrasi/dihapus.
- Isi pesan chat di database server dienkripsi **AES-256-GCM at-rest**
  (`Sek_message_crypto`, prefix `enc:v1:`).
- Cache gambar/media lokal juga terenkripsi AES-256-GCM dan dihapus saat
  logout/ganti akun.
- Push & notifikasi chat hanya menyimpan **"Pesan baru"**, bukan cuplikan isi.
- Refresh token **berputar tiap refresh** dengan reuse detection (replay token
  lama di luar grace 60 detik mencabut semua sesi) dan sliding **90 hari**.
- Rencana E2EE ada di [`docs/security/e2ee-architecture.md`](docs/security/e2ee-architecture.md).

Proses rilis (checklist wajib saat rilis dilakukan): lihat `AGENTS.md` dan
`../cms_sekitarin/AGENTS.md`. Patuhi **Device-first workflow** di `AGENTS.md`:
selama HP terdeteksi, jangan bump versi/build release/publish sebelum user
memerintahkan rilis; cukup jalankan `flutter run` + hot reload.

## Struktur

```text
lib/
  main.dart                 bootstrap ApiClient, TokenStore, AuthStore, WsClient
  config.dart               API/WS URL dari --dart-define
  core/                     ApiClient, TokenStore, WsClient, ApiException
  state/auth_store.dart     sesi, akun aktif, refresh token
  services/location_service.dart
  ui/auth/                  login & register
  ui/home/                  bottom navigation
  ui/chat/                  daftar chat, chat room, chat baru, buat grup, info grup
  ui/contacts/              tambah kontak lewat username
  ui/map/                   peta OSM + nearby
  ui/feed/                  feed, komentar, buat post
  ui/profile/               profil, grid, buat akun usaha
  ui/orders/                katalog penyedia, buat order, daftar & detail order
  ui/settings/              akun, consent, logout
  ui/notifications/         feed notifikasi
```

Token akses disimpan di `flutter_secure_storage`; device UUID dan akun aktif di
`SharedPreferences`. Access token diperbarui otomatis lewat `/auth/refresh`
saat server membalas 401. Refresh bersifat *single-flight* (banyak request 401
berbarengan berbagi satu rotasi token), dan sesi hanya dihapus jika refresh
token benar-benar ditolak — gangguan jaringan/rate limit tidak membuat logout.

## Batasan saat ini

- Media post baru satu foto; video belum dipilih dari galeri.
- Push notification belum dihubungkan ke Firebase (backend sudah punya
  `/me/push-token` dan worker FCM). Diperlukan `google-services.json`,
  `GoogleService-Info.plist`, dan paket `firebase_messaging`.
- Tema terang/gelap mengikuti sistem; tidak ada pilihan tema manual.
- Realtime GPS berjalan saat aplikasi aktif (foreground); background location
  perlu foreground service/plugin tambahan.
- Tarif ride memakai harga layanan dari backend (belum dihitung per jarak).
- Belum ada pilihan multi-dropoff, jadwal order, atau pembayaran gateway.
- Tile OSM memakai server publik untuk development.
