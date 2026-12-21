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

## Analisis Ancaman Keamanan (CIA)

Analisis keamanan dilakukan berdasarkan tiga aspek CIA, yaitu Confidentiality, Integrity, dan Availability.

| No. | Aspek CIA | Ancaman | Dampak | Mitigasi |
|---|---|---|---|---|
| 1 | Confidentiality | Pengguna tidak berwenang mengakses data pribadi pelanggan. | Data pelanggan seperti nomor telepon dapat diketahui pihak yang tidak berhak. | RBAC, pembatasan hak akses, dan enkripsi data sensitif. |
| 2 | Integrity | Pengguna mengubah data pesanan tanpa izin. | Informasi pesanan dan transaksi menjadi tidak akurat. | Pembatasan hak UPDATE, validasi backend, dan audit log. |
| 3 | Availability | Gangguan server atau kerusakan database. | Aplikasi tidak dapat digunakan dan data sulit diakses. | Backup berkala, binary log, serta prosedur pemulihan database. |

### Kesimpulan

Penerapan keamanan berdasarkan CIA bertujuan menjaga kerahasiaan data, memastikan keakuratan informasi, dan mempertahankan ketersediaan sistem. Mitigasi diterapkan melalui kontrol akses, enkripsi, audit log, serta mekanisme backup dan recovery.
## Struktur repositori

```
backend/    server.js, db.js, seed.js, .env.example, Dockerfile
frontend/   index.html
sql/        01_app_user.sql  (tambahkan schema.sql dan skrip generator data)
jmeter/     (rencana .jmx, Tahap 4)
```

## Pengujian SQL Injection

Pengujian dilakukan menggunakan database terpisah `sql_injection_lab` agar tidak mengganggu database utama `olist_sbd`.

### Metode pengujian
- Membuat tabel dummy `users` dengan dua akun contoh.
- Menjalankan query menggunakan prepared statement melalui `mysql2`.
- Menguji input yang tidak valid untuk memastikan input diperlakukan sebagai nilai parameter.

### Hasil pengujian

| Skenario | Hasil |
|---|---|
| Kredensial contoh yang valid | 1 data ditemukan |
| Input tidak valid | 0 data ditemukan |
| Prepared statement | Berhasil |

### Kesimpulan
Prepared statement memisahkan struktur perintah SQL dari nilai input pengguna. Dengan demikian, input pengguna tidak diproses sebagai bagian dari sintaks SQL.

File pengujian: `backend/sql_injection_demo.js`.

Catatan: Pengujian ini membuktikan perilaku prepared statement, bukan demonstrasi eksploitasi query rentan.

## Pengujian REVOKE (Pencabutan Hak Akses)

Pengujian REVOKE dilakukan menggunakan akun khusus `revoke_test` agar tidak mengganggu akun utama aplikasi.

### Langkah pengujian

1. Membuat akun `revoke_test`.
2. Memberikan hak SELECT pada tabel `customers`.
3. Menguji akses sebelum REVOKE dan berhasil membaca 99.443 data pelanggan.
4. Menjalankan perintah REVOKE untuk mencabut hak SELECT.
5. Memeriksa hak akses menggunakan SHOW GRANTS.
6. Menguji kembali akses setelah REVOKE dan mendapatkan penolakan akses.

### Hasil pengujian

| Kondisi | Hasil |
|---|---|
| Sebelum REVOKE | SELECT berhasil |
| Setelah REVOKE | Akses ditolak (ERROR 1044) |
| SHOW GRANTS | Hanya tersisa USAGE |

### Kesimpulan

Perintah REVOKE berhasil mencabut hak SELECT akun `revoke_test` pada tabel `customers`. Pengujian membuktikan bahwa hak akses pengguna dapat dicabut sesuai kebutuhan keamanan database.