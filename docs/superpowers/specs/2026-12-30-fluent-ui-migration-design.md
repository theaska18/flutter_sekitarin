# Migrasi Penuh UI ByDerr ke Fluent 2 (`fluent_ui`)

Tanggal: 2026-12-30
Status: Draf untuk persetujuan

## Intent & why

ByDerr saat ini adalah aplikasi Flutter dengan Material 3 + tema Material You
dinamis. Pengguna memilih untuk memigrasikan **seluruh UI aplikasi** ke bahasa
desain **Microsoft Fluent 2** memakai package `fluent_ui`, bukan sekadar
mengganti warna.

Tujuan: seluruh chrome, kontrol, tipografi, bentuk, dialog, menu, notifikasi,
form, dan navigasi terasa Fluent 2/WinUI 3 di Android/iOS maupun desktop, tanpa
mengurangi fitur, dukungan 16 bahasa, aksesibilitas, atau kepadatan layout.

## Scope

Termasuk:
- Seluruh `lib/ui/**` (149 file), `lib/app.dart`, widget bersama, dialog,
  bottom sheet, toast/snackbar, ikon, tombol, input, kartu, navigasi utama,
  layar auth, chat, peta/rute, feed, profil, setelan, bisnis, order, live,
  panggilan, dan layar pendukung.
- **UI native di luar Flutter** yang termasuk dalam lingkup: CallKit incoming
  call (plugin vendored `packages/flutter_callkit_incoming`), notifikasi
  Android/channel/ikon, tray/menu/notifier/window chrome desktop
  (`lib/services/desktop_shell*`, `desktop_notifier*`), serta permukaan
  splash/launcher (ikon launcher tetap aset brand ByDerr; background/theme
  splash/window mengikuti Fluent).
- Migrasi import dari `package:flutter/material.dart` ke
  `package:fluent_ui/fluent_ui.dart` (dan `material_ui` hanya bila diperlukan
  oleh `dynamic_color` 2.x).
- Tes yang menyentuh widget/tema serta dokumentasi release.

Tidak termasuk:
- Perubahan backend/API, model data, WebSocket, E2EE, pembayaran, peta,
  media pipeline, atau logika bisnis.
- Migrasi state management/navigasi ke Riverpod/Bloc/GoRouter; tetap
  Provider + StatefulWidget + Navigator.
- Mengganti font/aset brand **ByDerr** atau ikon 3D floating order/rute.
- Pengujian visual penuh di semua platform desktop/Web; platform selain
  Android hanya wajib tetap terkompilasi/kompatibel (Android adalah target
  verifikasi utama).

## Keputusan yang sudah diambil

- **Package**: `fluent_ui` versi stabil terbaru yang kompatibel dengan Flutter
  proyek (saat ini 4.18.2+1, butuh Flutter >=3.32/Dart >=3.8; proyek memakai
  Flutter 3.50.1 sehingga batas SDK `pubspec.yaml` dinaikkan ke >=3.8).
- **Root app**: `FluentApp` menggantikan `MaterialApp`.
- **Tema**: `FluentThemeData` light/dark; `accentColor` tetap mengambil warna
  dinamis Material You dari `dynamic_color` (fallback biru ByDerr `#1D4ED8`)
  sehingga preferensi Material You sebelumnya tidak hilang. Warna semantik
  (`success`, `warning`, `danger`, `info`, `accent`, `muted`) tetap dipusatkan
  dan diharmonisasi dengan accent aktif.
- **Palet**: `SekitarColors` tetap menjadi satu-satunya sumber warna semantik;
  karena `FluentThemeData` tidak memakai `ThemeExtension`, palet disediakan
  lewat InheritedWidget/scope `SekitarPaletteScope` dengan getter
  `context.sekitar` yang kompatibel dengan pemakaian sekarang.
- **Navigasi akar**: `Navigator` tetap; route memakai `FluentPageRoute`.
- **Pola interaksi**: pola Material tanpa padanan Fluent boleh diganti pola
  Fluent yang setara, bukan dipertahankan 1:1. Contoh: swipe-to-delete ->
  mode pilih + `CommandBar`; pull-to-refresh -> tombol/CommandBar refresh;
  FAB geser -> tombol aksi Fluent; `MaterialBanner` -> `InfoBar`; action sheet
  -> `ContentDialog`/`MenuFlyout`; filter chip -> `ToggleButton`/`ComboBox`/
  `MenuFlyout`; date/time picker -> `DatePicker`/`TimePicker` Fluent.
- **Geometri**: default Fluent 2/WinUI menang saat bertabrakan dengan aturan
  compact lama. Ukuran kontrol, `PageHeader`/`CommandBar`, dialog, dan layout
  mengikuti standar Fluent; adaptor tidak memaksa geometri material lama.
- **Shell utama**:
  - Tablet/desktop (>=700 dp): `NavigationView`/`NavigationPane` Fluent.
  - HP: bottom command bar Fluent kustom (5 tujuan yang sama: Chat, Peta,
    Bisnis kondisional, Post, Profil) dengan ukuran/target sentuh mengikuti
    standar Fluent; badge tetap ada; bukan `NavigationBar` Material.
  - Layout dua panel chat tablet >=980 dp dipertahankan.
- **Komponen bersama**: dibuat lapisan adaptor di `lib/ui/widgets/fluent/` agar
  layar tidak menulis API Fluent berulang dan tetap konsisten:
  - `AppScaffold` / `AppPageHeader` di atas `ScaffoldPage` + `PageHeader` +
    `CommandBar`.
  - `AppButton` varian filled/outlined/subtle/danger di atas `FilledButton`,
    `Button`, `OutlinedButton`, `HyperlinkButton` Fluent.
  - `AppIconButton`, `AppTextField`, `AppPasswordBox`, `AppSearchBox`
    (`AutoSuggestBox`), `AppDropdown` (`ComboBox`), `AppSwitch`
    (`ToggleSwitch`), `AppCheckbox`, `AppSlider`, `AppProgress`.
  - `AppDialog` (ContentDialog Fluent), `showAppDialog`, `showAppSheet`
    (modal bottom sheet Fluent kustom karena `fluent_ui` tidak menyediakan
    bottom sheet), `showAppMenu` (`MenuFlyout`/`Flyout`).
  - `AppToast`/`AppMessenger` berbasis overlay + `InfoBar` untuk menggantikan
    149 `SnackBar` dan `ScaffoldMessengerKey` (FluentApp tidak punya
    `scaffoldMessengerKey`).
  - `AppIcon` dengan pemetaan `Icons.*` -> `FluentIcons.*`/`WindowsIcons`,
    fallback Material icon hanya untuk glyph yang belum ada padanan; ikon
    custom existing tetap.
- **Bentuk & tipografi Fluent 2**: radius tombol 4, input 4, kartu/dialog 8,
  surface mengikuti `FluentThemeData`; tipografi default Fluent (Segoe UI
  Variable dengan fallback sistem), `ByDerrBrand` tetap untuk wordmark.
  Ukuran/padding mengikuti default Fluent; tetap menjaga tidak ada overflow di
  layar sempit dan dukungan keyboard/safe-area.
- **Layar khusus tetap mempertahankan warna fixed** yang sudah disepakati:
  overlay gelap panggilan/live, struk thermal monokrom, label/marker peta,
  viewer foto hitam. Kontrol di atasnya memakai ikon/tombol Fluent.
- **Bahasa**: delegasi `FluentLocalizations.delegate` ditambahkan bersama
  delegasi `AppLocalizations`; 16 locale dan RTL Arab tetap diuji.

## Pendekatan yang dipertimbangkan

1. **Migrasi penuh package `fluent_ui` (dipilih)**: seluruh widget Material
   diganti kontrol Fluent atau adaptor Fluent. Kompromi: effort besar dan
   beberapa pola mobile (bottom sheet, bottom nav, toast) harus dibuat sendiri
   di atas primitif Fluent, tetapi hasilnya benar-benar Fluent 2 dan tidak ada
   campuran visual Material.
2. **Hybrid skin Material (ditolak)**: mempertahankan widget Material lalu
   meniru warna/bentuk Fluent lewat theme. Lebih cepat dan aman, tetapi bukan
   migrasi penuh ke Fluent 2.
3. **`fluent_ui` hanya untuk desktop, Material untuk mobile (ditolak)**:
   duplikasi UI dan pengalaman tidak konsisten antar perangkat.

## Rencana bertahap (satu branch, commit per fase)

1. **Fondasi**: tambah `fluent_ui` + naikkan constraint SDK; ganti root ke
   `FluentApp`; buat tema Fluent + `SekitarPaletteScope` + `context.sekitar`;
   migrasi import; adaptor dasar (scaffold, tombol, input, dialog, sheet, toast,
   ikon); update `theme_test`/widget test; aplikasi masih bisa dites.
2. **Shell & auth**: shell navigasi utama (HP/tablet/desktop), onboarding,
   login/register/verify/PIN/QR login, layar pin/dialog global.
3. **Chat & kontak & panggilan**: daftar chat, ruang chat, lampiran, sheet GIF/
   lokasi/kontak/poll, pencarian pesan, info grup, peta grup, kontak, log
   telepon, layar panggilan (overlay tetap gelap).
4. **Peta & rute**: peta utama, sheet bisnis/area, rute, pencarian alamat,
   pemilih titik, pelacakan order, peta grup.
5. **Feed & media**: feed, buat post, detail/komentar, stories, reels,
   pencarian/discover, photo/video viewer, laporan.
6. **Profil & setelan**: profil sendiri/akun lain, daftar pengikut, edit
   profil, pengaturan, tampilan, keamanan/2FA, keselamatan, dukungan, referral,
   kanal, affiliate.
7. **Bisnis & order**: tab Bisnis (Pesanan/Tawaran/Akun/Laporan/Rating),
   katalog, keranjang/checkout, detail order (struk tetap monokrom), pembayaran,
   event, resep, keuangan, payroll, stok, outlet, booking, pelanggan, webhook,
   API key, dan layar manajemen lain.
8. **Live, panggilan & notifikasi**: host/viewer/guest/mini live window, layar
   panggilan/WebRTC/mini call, dialog & overlay notifikasi.
9. **Penyelesaian**: pastikan tidak ada import `flutter/material.dart`/widget
   Material tersisa di `lib/` (kecuali yang benar-benar diperlukan library
   eksternal), bersihkan kode lama, `gen-l10n`, `analyze`, `test` (termasuk
   l10n), build debug Android, verifikasi visual di HP bila terhubung, update
   README/AGENTS, lalu rilis hanya bila diminta.

## Risiko & mitigasi

- **Skala besar** (2564 pemakaian widget Material di 149 file): migrasi
  bertahap dengan adaptor; setiap fase harus analyze/test hijau dan bisa
  di-build.
- **Celah mobile `fluent_ui`** (bottom sheet, bottom navigation, toast,
  `ScaffoldMessengerKey`): implementasi tipis di atas primitif Fluent
  (`showDialog`, overlay, `InfoBar`, `ContentDialog`), diuji widget test.
- **Tipe `material_ui` vs `flutter/material`**: `fluent_ui` 4.18 memakai
  `material_ui`; seluruh import Material lama harus dipindahkan agar tidak ada
  bentrok tipe. `dynamic_color` disesuaikan ke versi yang cocok setelah migrasi.
- **Ikon**: pemetaan Material -> Fluent bertahap lewat `AppIcon`; ikon tanpa
  padanan tetap memakai fallback agar tidak ada glyph hilang.
- **Regresi visual/fungsional**: verifikasi per fase pada HP Android bila
  terhubung (debug build/hot reload), screenshot layar utama, dan build desktop
  Linux untuk shell.

## Kriteria selesai

- `flutter analyze` bebas error/warning; `flutter test` hijau; `gen-l10n` bersih.
- Tidak ada widget Material (`Scaffold`, `AppBar`, `MaterialApp`, `ThemeData`,
  `NavigationBar`, `SnackBar`, `showModalBottomSheet`, `TextField` Material,
  dll) yang dipakai di UI aplikasi.
- Semua layar utama berfungsi dengan kontrol Fluent, 16 bahasa tetap utuh,
  RTL tetap benar, target sentuh >=44 dp, dan build debug Android berhasil.
- Dokumentasi perilaku tema Material You/Fluent diperbarui.


## Jawaban atas pertanyaan builder check (2026-12-30)

1. **Pola interaksi**: pola Fluent yang setara dipakai bila Material tidak
   punya padanan Fluent; tidak perlu mempertahankan gesture 1:1. Perubahan
   perilaku didokumentasikan di changelog/help bila relevan.
2. **UI native**: termasuk lingkup. CallKit incoming call, notifikasi Android,
   tray/window/notifier desktop, dan splash/launcher ikut diselaraskan ke
   Fluent (ikon launcher tetap brand ByDerr).
3. **Platform**: Android adalah target verifikasi utama (build debug + HP bila
   terdeteksi); iOS/Linux/Windows/macOS/Web wajib tetap terkompilasi dan tidak
   regresi, tanpa QA visual penuh per platform.
4. **Geometri**: default Fluent 2/WinUI menang saat berbenturan dengan aturan
   compact lama; layout dan ukuran kontrol mengikuti Fluent.
