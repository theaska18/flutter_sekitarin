# Fluent 2 Full UI Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Memigrasikan seluruh UI ByDerr (Flutter dan surface native yang disebut di spec) dari Material 3 ke Microsoft Fluent 2 memakai package `fluent_ui`, tanpa kehilangan fitur, 16 bahasa, atau dukungan platform.

**Architecture:** `FluentApp` + `FluentThemeData` menjadi akar aplikasi; semua layar menggunakan kontrol Fluent atau adaptor tipis di `lib/ui/widgets/fluent/` yang dibangun dari primitif Fluent. `SekitarPaletteScope` menggantikan `ThemeExtension` agar warna semantik harmonis tetap tersedia lewat `context.sekitar`. Navigasi/state tetap Provider + StatefulWidget + Navigator.

**Tech Stack:** Flutter 3.50.1, Dart 3.14, `fluent_ui` 4.18.x, `dynamic_color`, `flutter_test`, Kotlin/Swift/desktop plugin files yang sudah ada.

**Spec:** `docs/superpowers/specs/2026-12-30-fluent-ui-migration-design.md`

## Global Constraints

- SDK minimum naik ke Dart `>=3.8.0`; Flutter `>=3.32.0` (proyek memakai Flutter 3.50.1).
- Tetap Provider + StatefulWidget + Navigator; jangan migrasi ke Riverpod/Bloc/GoRouter.
- Semua string user-facing tetap lewat `AppLocalizations`/`UiText`; 16 locale dan RTL Arab utuh.
- Default ukuran/layout Fluent 2 menang saat bentrok dengan aturan compact lama.
- Pola Material tanpa padanan Fluent boleh diganti pola Fluent setara.
- UI native termasuk lingkup: CallKit incoming call, notifikasi Android, desktop tray/window/notifier, splash/launcher; ikon launcher tetap brand ByDerr.
- Android adalah target verifikasi utama; iOS/Linux/Windows/macOS/Web wajib tetap terkompilasi.
- Warna fixed yang dipertahankan: overlay gelap panggilan/live, struk monokrom, label/marker peta, viewer foto hitam.
- Tidak rilis APK/versi tanpa perintah eksplisit user.

## Review Focus

- Teks panjang/email pada layar sempit dengan kontrol Fluent tidak boleh overflow.
- Keyboard + input di bottom sheet/dialog Fluent tidak boleh menutupi tombol aksi.
- RTL Arab pada `NavigationView`/CommandBar/TextBox/ContentDialog tidak boleh membalik ikon atau memotong teks salah arah.
- Safe area + tombol navigasi HP Fluent harus menghormati gesture bar/status bar.
- Semua 155 pemanggilan `showDialog` dan 67 bottom sheet harus tetap bisa ditutup back/escape/barrier dan mengembalikan nilai yang sama.

---

## File Structure

- `lib/ui/theme.dart`: `SekitarColors`, `SekitarPaletteScope`, `buildSekitarFluentTheme`, `context.sekitar`.
- `lib/ui/widgets/fluent/`: adaptor komponen (`app_scaffold.dart`, `app_buttons.dart`, `app_inputs.dart`, `app_dialogs.dart`, `app_sheets.dart`, `app_messenger.dart`, `app_navigation.dart`, `app_icon.dart`, `app_surface.dart`).
- `lib/app.dart`: `FluentApp`, `DynamicColorBuilder`, palette scope, NetworkGate/ChatWallpaper wrappers.
- `lib/ui/**`: 149 file layar dimigrasikan bertahap.
- Native: `packages/flutter_callkit_incoming`, `android/app/src/main/res`, `lib/services/desktop_shell*`, `desktop_notifier*`, splash/manifest/Info.plist.
- Tests: `test/theme_test.dart`, `test/fluent_adapters_test.dart`, update tests yang memakai Material scaffolding.

---

### Task 1: Fondasi dependency, theme Fluent, palette scope

**Files:**
- Modify: `pubspec.yaml`, `lib/ui/theme.dart`, `lib/app.dart`
- Test: `test/theme_test.dart`

**Interfaces:**
- Produces: `Color buildSekitarAccent({Color? dynamicPrimary})`; `FluentThemeData buildSekitarFluentTheme(Brightness brightness, {Color? accentColor})`; `SekitarColors buildSekitarColors(Color accent, Brightness brightness)`; `class SekitarPaletteScope { static SekitarColors of(BuildContext); }`; `extension SekitarThemeContext on BuildContext { SekitarColors get sekitar; }`.

- [ ] **Step 1:** Tambah `fluent_ui: ^4.18.2+1`; sesuaikan `dynamic_color` ke versi material_ui-compatible dan constraint SDK `>=3.8.0`; `flutter pub get`.
- [ ] **Step 2:** Tulis test yang gagal: `buildSekitarFluentTheme(Brightness.light)` mengembalikan brightness light, accent default `#1D4ED8`, `SekitarPaletteScope` memberi `sekitar.danger == error` harmonized.
- [ ] **Step 3:** Implementasikan `SekitarColors` tanpa `ThemeExtension` (InheritedWidget scope), theme Fluent dengan `AccentColor` dari warna dinamis/fallback, dan `SekitarPaletteScope` di root.
- [ ] **Step 4:** `flutter test test/theme_test.dart` lulus.
- [ ] **Step 5:** Commit fondasi tema.

### Task 2: Adaptor Fluent inti

**Files:**
- Create: `lib/ui/widgets/fluent/app_scaffold.dart`, `app_buttons.dart`, `app_inputs.dart`, `app_dialogs.dart`, `app_sheets.dart`, `app_messenger.dart`, `app_navigation.dart`, `app_icon.dart`
- Modify: `lib/ui/widgets/app_dialog.dart`, `lib/ui/common.dart`, `lib/services/call_service.dart`
- Test: `test/fluent_adapters_test.dart`

**Interfaces:**
- `Widget AppScaffold({PreferredSizeWidget? appBar, required Widget body, Widget? bottomNavigationBar, Widget? floatingActionButton, Widget? drawer, bool resizeToAvoidBottomInset = true, Color? backgroundColor})`.
- `Future<T?> showAppDialog<T>({required BuildContext context, required WidgetBuilder builder, bool barrierDismissible = true})`.
- `Future<T?> showAppSheet<T>({required BuildContext context, required WidgetBuilder builder, bool isScrollControlled = false})`.
- `void showAppToast(BuildContext context, String message, {bool error = false})` + global messenger fallback.

- [ ] **Step 1:** Tulis widget test adaptor: AppScaffold renders header+body, dialog returns value and dismisses back, sheet scrolls with keyboard inset, toast shows via InfoBar overlay.
- [ ] **Step 2:** Implementasikan adaptor memakai `ScaffoldPage`, `PageHeader`, `CommandBar`, Fluent buttons, `TextBox`, `ContentDialog`, `showDialog`, `displayInfoBar`; sheet kustom `showDialog` bottom-aligned `Acrylic`/surface.
- [ ] **Step 3:** Ganti global `ScaffoldMessenger` key di `CallService` dengan `AppMessenger` overlay key.
- [ ] **Step 4:** `flutter test test/fluent_adapters_test.dart` lulus.
- [ ] **Step 5:** Commit adaptor.

### Task 3: Root app + shell navigasi Fluent

**Files:**
- Modify: `lib/app.dart`, `lib/ui/home/home_shell.dart`, `lib/ui/onboarding_gate.dart`, `lib/ui/auth/auth_gate.dart`
- Test: widget test shell/navigasi.

**Interfaces:**
- Memakai `FluentApp`, `FluentThemeData`, `SekitarPaletteScope`, `NetworkGate`, `ChatWallpaper`, `FluentPageRoute`.
- HP: bottom command bar Fluent; ≥700dp `NavigationPane`/`NavigationView`.

- [ ] **Step 1:** Test navigasi 5 tab + badge + tampilan dua panel chat ≥980dp.
- [ ] **Step 2:** Implementasi shell Fluent dan `FluentPageRoute` pada navigasi utama.
- [ ] **Step 3:** Ganti semua `MaterialPageRoute` di `lib/ui` ke helper route Fluent.
- [ ] **Step 4:** Test + build debug.
- [ ] **Step 5:** Commit.

### Task 4: Onboarding, auth, PIN, verifikasi

**Files:** `lib/ui/auth/**`, `lib/ui/onboarding_gate.dart`, `lib/ui/verify_email_screen.dart`, `lib/ui/auth/pin_setup_screen.dart`, widget terkait.
- [ ] Migrasikan form login/register/lupa password/PIN/QR/verifikasi ke TextBox/PasswordBox/FilledButton/ContentDialog Fluent.
- [ ] Pertahankan 16 bahasa, validasi, Caps Lock, show/hide password, PIN keypad.
- [ ] Test widget auth + `flutter test test/l10n_test.dart`; build debug; commit.

### Task 5: Chat, kontak, panggilan, log telepon

**Files:** `lib/ui/chat/**`, `lib/ui/contacts/**`, `lib/ui/calls/**` (kecuali overlay gelap dipertahankan), `lib/ui/widgets/photo_viewer.dart`.
- [ ] Ganti Scaffold/AppBar/input/bubble/chip/sheet/menu/dialog dengan Fluent; pertahankan chat cache, E2EE, GIF, poll, voice note, wallpaper.
- [ ] Layar panggilan tetap gelap tetapi kontrol Fluent; CallKit native menyusul Task 12.
- [ ] Test message preview, widget chat, build debug; commit.

### Task 6: Peta, rute, lokasi

**Files:** `lib/ui/map/**`, `lib/ui/profile/business_location_screen.dart`, `lib/ui/orders/location_picker_screen.dart` terkait peta, `lib/ui/chat/group_map_screen.dart`.
- [ ] Ganti overlay kontrol/pencarian/sheet/dialog ke Fluent; marker dan tile tetap; `ThemeMapTileLayer` tidak diubah.
- [ ] Test route ETA/format, build debug; commit.

### Task 7: Feed, post, stories, reels, media viewer

**Files:** `lib/ui/feed/**`, `lib/ui/widgets/video_attachment.dart`, `lib/ui/widgets/reel_filter.dart`, `lib/ui/settings/saved_posts_screen.dart`.
- [ ] Migrasi feed/actions/comments/stories/reels/create post/photo viewer ke Fluent; pertahankan gesture yang dipetakan ke pola Fluent setara.
- [ ] Test `test/format_test.dart`, widget feed; commit.

### Task 8: Profil dan setelan

**Files:** `lib/ui/profile/**`, `lib/ui/settings/**`, `lib/ui/widgets/follow_button.dart`, `expandable_bio.dart`, `profile_stats.dart`.
- [ ] Migrasi profil sendiri/akun lain, daftar follow, edit profil, settings, appearance, keamanan/2FA, safety, support, referral, channels, affiliate.
- [ ] Test locale switch + theme; commit.

### Task 9: Bisnis dan order

**Files:** `lib/ui/business/**`, `lib/ui/orders/**`, widget terkait.
- [ ] Migrasi tab Bisnis, katalog, POS, checkout, detail order (struk tetap monokrom), pembayaran, event, resep, keuangan, payroll, stok, outlet, booking, pelanggan, webhook, API key.
- [ ] Test helper/test terkait, build debug; commit.

### Task 10: Live dan layar media/panggilan lanjutan

**Files:** `lib/ui/live/**`, `lib/ui/calls/webrtc_call_screen.dart`, `mini_call_screen.dart`, `incoming_call_screen.dart`, `call_status_screen.dart`, `lib/ui/widgets/theme_map_tile_layer.dart` tidak diubah.
- [ ] Ganti kontrol/chrome ke Fluent kecuali overlay gelap tetap; test/build; commit.

### Task 11: Ikon, dialog/sheet legacy, pembersihan Material

**Files:** seluruh `lib/ui/**` dan `lib/ui/widgets/**`.
- [ ] Ganti `Icons.*` ke `AppIcon`/FluentIcons dengan fallback; hapus seluruh import `package:flutter/material.dart` di `lib/ui`, `lib/app.dart`, dan widget.
- [ ] Pastikan `flutter analyze` dan `flutter test` hijau; commit.

### Task 12: Native UI (CallKit, notifikasi Android, desktop, splash/launcher)

**Files:** `packages/flutter_callkit_incoming/**`, `android/app/src/main/**`, `ios/Runner/**`, `linux/**`, `macos/**`, `windows/**`, `lib/services/desktop_shell*`, `desktop_notifier*`.
- [ ] Selaraskan warna/typography CallKit incoming call dan notifikasi Android ke Fluent (logo brand tetap).
- [ ] Tray/menu/window/notifier desktop dan splash background mengikuti tema Fluent; launcher icon tetap asset brand.
- [ ] Build Android debug, Linux bila toolchain tersedia, cek compile iOS/desktop; commit.

### Task 13: Verifikasi akhir dan dokumentasi

**Files:** `README.md`, `AGENTS.md`, test suite.
- [ ] `flutter gen-l10n`, `flutter analyze`, `flutter test` (termasuk l10n), build debug Android.
- [ ] Verifikasi visual HP bila terdeteksi (hot reload), screenshot layar utama; catat batasan platform.
- [ ] Update README/AGENTS; commit; rilis hanya bila diminta.
