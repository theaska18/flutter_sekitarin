> **ARSIP HISTORIS — JANGAN DIIKUTI SEBAGAI INSTRUKSI AKTIF.**
> Plan ini mendokumentasikan desain lama (`_MarketOrderCard` + endpoint
> `GET /conversations/{id}/market-orders`). Sejak 0.12.707 kartu tersebut
> dihapus dari timeline dan order/aksi marketplace dirender sebagai bubble chat
> lewat `Sek_orders::post_order_event()` / `_liveOrderForMessageBody()`; lihat
> `AGENTS.md` untuk perilaku terkini.

# Kartu Order Marketplace di Chat — Implementation Plan

**Goal:** Semua order bisnis (`sek_order`: warung/jasa) punya kartu order di percakapan chat pemesan ↔ penyedia, seperti kartu order driver (`broadcast`).

**Architecture:**
- Backend `Sek_orders` membuat/memakai percakapan direct pasangan akun personal pemesan + akun usaha penyedia saat order dibuat, dan menyediakan `GET /conversations/{id}/market-orders` yang mengembalikan `order_payload()` untuk order pasangan akun tersebut (termasuk yang selesai/dibatalkan sebagai riwayat).
- Flutter `ChatRoomScreen` mengambil daftar tersebut, merender `_MarketOrderCard` (ringkasan + status + pembayaran + aksi cepat + buka Detail Order), dan menyegarkan saat event `order.updated`/`market_order.card`.

**Tech Stack:** CodeIgniter 3 PHP + PostgreSQL (`cms_sekitarin`), Flutter/Dart (`flutter_sekitarin`).

**Global Constraints:** Teks UI baru wajib dilokalkan 16 bahasa via `UiText`; jangan hapus perubahan lain yang belum di-commit; hot reload di HP yang terhubung; `flutter analyze` bersih; `flutter test` lulus.

## Tasks

### Task 1: Backend conversation + endpoint
- Files: `cms_sekitarin/web/application/controllers/api/v1/Sek_orders.php`, `cms_sekitarin/web/application/config/routes.php`.
- `ensure_conversation($order)` dipanggil setelah order dibuat: cari `find_direct_accounts(customer_account_id, provider_account_id)`, buat direct conversation bila belum ada (`create_conversation`), publish `conversation.revived` ke pemesan & pemilik akun usaha, publish `market_order.card` ke room percakapan.
- `conversation($conversation_id)` untuk route `conversations/(:num)/market-orders`: cek membership, hanya direct, ambil pasangan akun percakapan, query `sek_order` dengan pasangan `(customer_account_id, provider_account_id)` dua arah urut `order_id DESC` limit 50, render via `sek_order_model->find_order()` + `order_payload()`.
- Verification: `php -l` pada file controller; cek endpoint via curl/log setelah login.

### Task 2: Flutter market order card in chat
- Files: `flutter_sekitarin/lib/ui/chat/chat_room_screen.dart`, `flutter_sekitarin/lib/ui/common.dart`.
- `_loadActiveOrder()` fetch `conversations/$_conversationId/market-orders` → `_marketOrders`; listen `order.updated`/`market_order.card` (user channel) dan `order.updated` in room → reload.
- Render `_MarketOrderCard` untuk setiap order (termasuk selesai/dibatalkan sebagai riwayat): nama usaha/@handle, kode/status chip, total, ringkasan item, badge pembayaran (channel jika ada), aksi cepat (pemesan: **Bayar sekarang** bila transfer belum lunas dan status accepted/in_progress; penyedia: **Terima** saat pending, **Proses** accepted, **Antar** in_progress dengan delivery, **Selesai** delivering/completed? serta **Lihat detail**); tap kartu membuka `OrderDetailScreen` lalu reload.
- Helper `paymentChannelName(code)` di `common.dart` untuk label channel (BCA VA, OVO, DANA, ShopeePay, LinkAja, Nobu QRIS).
- Verification: hot reload di HP, screenshot chat yang menampilkan kartu order marketplace; `flutter analyze`; `flutter test`.

### Task 3: End-to-end verification
- Buat order atau buka percakapan yang ada dengan order marketplace; pastikan card tampil di chat pemesan/penyedia.
- Pastikan aksi cepat mengubah status via endpoint yang sama dengan Detail Order (`orders/{id}/accept|progress|deliver|complete`, `OrderPaymentScreen(kind: 'market')`).
- Jalankan `php -l`, `flutter analyze`, `flutter test`.
