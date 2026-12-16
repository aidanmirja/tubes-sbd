# Tugas Besar Sistem Basis Data: Aplikasi Olist (MySQL 8, InnoDB)

Aplikasi web sederhana (frontend HTML + JS, backend Node.js/Express) di atas database `olist_sbd`
yang berisi tabel `orders` lebih dari 1 juta baris.

## Fitur

| Kebutuhan | Implementasi |
|---|---|
| Login dengan role berbeda | `POST /api/login` (bcrypt + JWT). Role: `admin`, `operator`, `manajer` |
| CRUD minimal 2 tabel | `customers` dan `products` (hapus hanya admin) |
| Pencarian + filter + paginasi tabel besar | `GET /api/orders` (maks 50 baris per halaman) |
| Transaksi multi-tabel | `POST /api/checkout`: orders, order_items, order_payments, products (stok), audit_log |
| Laporan agregasi | `GET /api/reports/monthly`, `GET /api/reports/top-products` |

Hak per role: `manajer` hanya membaca dan melihat laporan; `operator` boleh tambah/ubah dan checkout;
`admin` juga boleh menghapus dan melihat telepon customer (didekripsi).

## Menjalankan (Laragon / Windows)

Prasyarat: Node.js 18+ dan MySQL (Laragon) dengan database `olist_sbd` sudah terisi.

1. Buat akun aplikasi: edit password di `sql/01_app_user.sql`, jalankan di phpMyAdmin (tab SQL) sebagai root.
2. Siapkan konfigurasi:
   ```
   cd backend
   copy .env.example .env
   ```
   Isi `.env`: `DB_PASS` (sama dengan langkah 1), `JWT_SECRET` (string acak panjang), dan `ENC_KEY`:
   ```
   node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
   ```
3. Pasang dependensi dan buat akun awal:
   ```
   npm install
   npm run seed
   ```
   `seed` membuat `admin`, `operator1`, `manajer1` dengan password dari `SEED_PASSWORD`
   (memakai akun `SEED_DB_USER`, biasanya root; aplikasi sendiri tidak memakai root).
4. Jalankan:
   ```
   npm start
   ```
5. Buka http://localhost:3000

### Alternatif: Docker

```
docker-compose up --build
```
MySQL tetap di mesin host. Ubah host akun menjadi `'app_user'@'%'` di `sql/01_app_user.sql`.

## Arsitektur

```
Browser (frontend/index.html)
        | HTTP + JWT
Backend Express (backend/server.js, pool koneksi mysql2)
        | akun app_user (hak minimal, prepared statement)
MySQL 8 (olist_sbd)  --- backup: mysqldump + binary log (Tahap 5)
```

## Catatan keamanan yang sudah ada

- Tidak memakai `root`; akun `app_user` hanya punya hak yang dipakai (lihat `sql/01_app_user.sql`).
- Semua query memakai prepared statement (`execute` dengan parameter).
- Password di-hash bcrypt; telepon customer dienkripsi AES-256-GCM; kunci dari environment variable.
- Perubahan customers/products dan checkout dicatat di `audit_log` (siapa, kapan, apa).
- Harga dan penjual pada checkout diambil dari database, bukan dari klien; stok dikurangi atomik
  (`UPDATE ... WHERE stock_qty >= qty`) sehingga tidak pernah negatif.

## Struktur repositori

```
backend/    server.js, db.js, seed.js, .env.example, Dockerfile
frontend/   index.html
sql/        01_app_user.sql  (tambahkan schema.sql dan skrip generator data)
jmeter/     (rencana .jmx, Tahap 4)
```
