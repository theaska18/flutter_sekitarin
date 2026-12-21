# E2EE Architecture Plan — ByDerr Chat

Status: **design / not implemented yet** (hardening phase is implemented; see
"Current baseline"). This document describes how to move direct and group chat
to end-to-end encryption comparable to WhatsApp / Telegram Secret Chats without
breaking multi-account, business, order, media, or notification features.

## Current baseline (server-side security hardening)

- TLS/WSS in production, HSTS, `X-Frame-Options`.
- Auth: Bearer access token (1 jam, disimpan di secure storage) + **rotating
  refresh token** sliding **90 hari** (sebelumnya 10 tahun) dengan reuse
  detection (replay token lama di luar grace 60 detik mencabut semua sesi user);
  token hanya disimpan sebagai SHA-256 hash di server.
- Akses chat wajib anggota percakapan (`sek_conversation_member`), WS wajib
  token auth + subscribe member saja, media `purpose=chat` wajib login +
  pengecekan member percakapan.
- Isi `sek_message.body` di database dienkripsi **AES-256-GCM at-rest**
  (`Sek_message_crypto`, prefix `enc:v1:`; key diturunkan dari
  `SEKITAR_MESSAGE_KEY` atau fallback `SEKITAR_WS_SECRET`; legacy plaintext
  di-backfill).
- Cache chat **dan cache gambar/media** lokal di HP dienkripsi **AES-256-GCM**
  (`CacheCipher`, format `SKC1`, key di `flutter_secure_storage`); legacy
  plaintext dimigrasi/dihapus; cache media dibersihkan saat logout/ganti akun.
- Notifikasi `chat_message` (in-app `sek_notification` dan antrean push) hanya
  menyimpan body generik ("Pesan baru"/"New message"), tanpa preview pesan;
  data lama sudah di-scrub. Preview chat diambil dari pesan percakapan saat
  dibuka.
- Password Argon2id/bcrypt, rate limit login/register, verifikasi email.

Yang **belum**: E2EE. Server masih bisa membaca pesan (setelah dekripsi
at-rest), belum ada audit independen, dan pilot E2EE 1:1 belum dimulai.

## Target Level

- **WhatsApp-like / Telegram Secret Chats**: server hanya menyimpan ciphertext
  pesan dan media; kunci hanya di perangkat peserta.
- Telegram cloud chat biasa (server-readable) bukan target akhir E2EE, hanya
  baseline hardening di atas.

## Threat Model

Dilindungi:
- Kebocoran database/backup atau admin server yang membaca isi chat.
- Penyadapan transport (sudah dilindungi TLS, E2EE menambah lapisan).
- Perubahan ciphertext di server (AEAD + associated data).

Tidak dilindungi:
- Perangkat peserta yang sudah dikompromi/malware.
- Screenshot atau penerima yang meneruskan pesan.
- Metadata (siapa bicara dengan siapa, waktu, ukuran pesan) yang tetap terlihat
  server.

## Prinsip Kriptografi

- **Jangan membuat primitif crypto sendiri**. Gunakan library teruji untuk
  protokol (Signal Protocol / libsignal-compatible, atau MLS untuk grup).
- 1:1: **X3DH** (identity key X25519/Ed25519, signed prekey, one-time prekeys)
  + **Double Ratchet** untuk forward secrecy dan post-compromise security.
- Grup: **Sender Keys** (versi awal) atau **MLS** (target lebih kuat).
- Enkripsi payload: AEAD (AES-256-GCM / XChaCha20-Poly1305) dengan associated
  data `conversation_id|message_id|sender_account_id|type`.
- Setiap perubahan identitas/perangkat peserta membuat sesi baru.

## Kunci & Perangkat

- Identitas pengguna = identitas akun personal; akun bisnis milik user memakai
  identitas user yang sama dengan namespace `account_id` pada associated data.
- Aplikasi saat ini me-revoke sesi perangkat lain saat login baru. Ini
  menyederhanakan sinkronisasi kunci, tetapi tetap butuh:
  - keypair perangkat di secure storage/Keychain (non-exportable jika bisa),
  - prekey bundle di server (publik, bertanda tangan),
  - backup kunci terenkripsi (password/recovery key) agar reinstall/ganti HP
    bisa memulihkan riwayat; tanpa backup, riwayat lama hilang sesuai desain.
- Verifikasi kunci (safety number/QR) opsional fase awal, wajib fase akhir;
  tampilkan peringatan saat kunci lawan bicara berubah.

## Alur Pesan

1. Klien mengambil prekey bundle peserta (via API) dan membangun sesi X3DH.
2. Klien mengenkripsi body + metadata sensitif menjadi ciphertext envelope:
   `{v:2, alg, sender_key_id, ratchet_header, nonce, ciphertext}`.
3. Server menyimpan envelope sebagai `sek_message.body` (tanpa bisa membaca),
   menyimpan `body_is_e2ee=1`, dan meneruskan ke penerima lewat WS.
4. Penerima mendekripsi; jika sesi belum ada, proses prekey message.
5. Pesan sistem/order/call: payload order tetap perlu dipahami server untuk
   state transaksi. Fase awal: hanya **pesan teks/media/poll pengguna** yang
   E2EE; bubble order/aksi tetap server-generated (tanpa isi chat pribadi) dan
   ditandai jelas. Fase lanjut: payload tampilan order dienkripsi per peserta,
   server hanya menyimpan state transaksi.
6. Search: pencarian pesan menjadi lokal (indeks terenkripsi di perangkat),
   bukan server-side.
7. Notifikasi push: hanya "Pesan baru" (title pengirim boleh tetap), tanpa
   isi; preview dibuat lokal oleh aplikasi setelah dekripsi.
8. Media: klien enkripsi file dengan kunci acak per file (AES-GCM) sebelum
   upload; kunci + IV dikirim di envelope pesan; server menyimpan blob opaque
   dan tidak bisa membuat thumbnail server-side (thumbnail dibuat klien).

## Perubahan Skema/API (usulan)

- `sek_message`: tambah `crypto_version` (0=legacy plaintext, 1=at-rest,
  2=E2EE envelop), `sender_device_id`, `client_message_id` (unique per
  pengirim untuk idempotensi).
- Tabel `sek_device_key` (user_id, device_id, identity_public_key,
  signing_public_key, revoked_at) dan `sek_prekey` (signed prekey, one-time
  prekeys; sekali pakai).
- Endpoint: upload/fetch prekey bundle, rotate prekeys, backup kunci
  terenkripsi (`GET/PUT /me/key-backup` dengan blob terenkripsi password).
- `POST /conversations/{id}/messages` menerima envelope opaque (`v=2`);
  validasi ukuran/tipe, bukan isi.
- WS `message.created` membawa envelope; klien mendekripsi.

## Migrasi Bertahap

1. **Fase 0 (selesai di hardening ini)**: enkripsi at-rest body, cache lokal
   AES-GCM, refresh 90 hari, push generik, dokumentasi desain.
2. **Fase 1 (pilot)**: library E2EE + endpoint prekey + sesi 1:1 untuk chat
   personal baru; feature flag per percakapan; pesan lama tetap plaintext
   (label "belum terenkripsi E2EE").
3. **Fase 2**: grup (Sender Keys/MLS), media E2EE, backup kunci, verifikasi
   safety number, pencarian lokal.
4. **Fase 3**: migrasi percakapan lama secara opt-in saat kedua pihak
   mendukung; audit keamanan independen + penetration test; rotasi kunci.
5. **Fase 4**: E2EE panggilan (LiveKit E2EE) bila diperlukan.

## Risiko & Keputusan Produk

- Reinstall/ganti HP tanpa backup = riwayat E2EE hilang (kecuali backup
  terenkripsi).
- Server tidak bisa moderasi/scan konten otomatis, search server, atau melihat
  riwayat order chat untuk sengketa; perlu kebijakan moderation berbasis
  laporan (klien mengirim bukti) dan pencatatan transaksi tetap di server.
- Akun bisnis yang dipakai bergantian di satu HP berbagi kunci perangkat;
  pemisahan kunci per akun tetap disarankan di storage.
- Kompleksitas QA tinggi (multi-akun, multi-perangkat, rotasi prekey, offline
  queue); perlu test vector dari library dan uji dua perangkat nyata.
