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
## Backup dan Disaster Recovery (Tahap 5)

Tahap ini menerapkan mekanisme backup dan pemulihan database MySQL menggunakan `mysqldump` dan Binary Log.

### 1. Full Backup

Full backup dilakukan menggunakan `mysqldump` dengan opsi:
- `--single-transaction` untuk membuat backup konsisten pada tabel InnoDB.
- `--routines` untuk menyertakan stored procedure dan function.
- `--triggers` untuk menyertakan trigger.
- `--events` untuk menyertakan event scheduler.

File backup disimpan dalam folder `backup-olist`.

### 2. Restore Database

Restore dilakukan dengan mengimpor file SQL hasil backup ke database pengujian.

Hasil pengujian:
- Jumlah data tabel `orders`: 1.093.851 baris.
- Checksum tabel `orders`: 4250017735.
- Durasi restore baseline: 61,42 detik.
- Durasi pembuatan dump: 13,92 detik.

### 3. Point-in-Time Recovery (PITR)

PITR memanfaatkan Binary Log untuk melacak perubahan database setelah full backup dibuat.

Pengujian dilakukan pada tabel `pitr_demo` di database `olist_recovery_test`.

Hasil pemeriksaan Binary Log menunjukkan transaksi DELETE terhadap data `Data sebelum simulasi bencana`, pada posisi log 154018324 sampai 154018673.

Data berhasil dikembalikan melalui proses restore baseline.

### 4. Pengujian Recovery Point Objective (RPO)

Pengujian RPO menggunakan tabel `rpo_demo`.

Binary Log mencatat perubahan:
- Data: `Perubahan untuk pengujian RPO`.
- Waktu transaksi: 17 Desember 2026, 11:40:16.
- Posisi akhir transaksi: 154019340.

Catatan ini digunakan untuk mengidentifikasi perubahan yang tercatat dalam Binary Log. Nilai RPO aktual bergantung pada selisih waktu antara perubahan terakhir yang berhasil dipulihkan dan waktu terjadinya gangguan.

### 5. Otomatisasi Arsip Binary Log

Arsip Binary Log dijalankan menggunakan PowerShell dan Windows Task Scheduler.

Script utama:
- `scripts/archive_binlog.ps1`

Nama task:
- `Olist Binary Log Archive`

Jadwal:
- Setiap hari pukul 23:30.

Script memeriksa daftar Binary Log, melewati log yang masih aktif, mengarsipkan log yang sudah selesai, serta melakukan verifikasi SHA256.

### 6. Retensi Backup

Pengelolaan retensi dilakukan menggunakan:

- `scripts/rotate_backup.ps1`

Konfigurasi retensi:
- 28 hari.
- File backup SQL dan arsip Binary Log yang memiliki LastWriteTime lebih lama dari 28 hari akan dihapus.

Otomatisasi:
- Nama task: `Olist Backup Rotation`
- Jadwal: Setiap hari pukul 23:45.
- Script: `scripts/rotate_backup.ps1`
- Proses rotasi dijadwalkan 15 menit setelah arsip Binary Log pukul 23:30.

Aktivitas rotasi dicatat dalam `backup-olist/rotation.log`.

### 7. Hasil Pengujian

| Pengujian | Hasil |
|---|---|
| Full backup | Berhasil dibuat |
| Restore baseline | Berhasil |
| Validasi jumlah data orders | 1.093.851 baris |
| Validasi checksum orders | 4250017735 |
| Pemeriksaan Binary Log PITR | Transaksi DELETE teridentifikasi |
| Pemeriksaan Binary Log RPO | Transaksi INSERT teridentifikasi |
| Arsip Binary Log | Berhasil pada pengujian |
| Verifikasi format Binary Log | Exit code 0 |
| Eksekusi rotasi backup | Tercatat dalam rotation.log |

### Kesimpulan

Implementasi backup dan disaster recovery telah mencakup pembuatan full backup, pengujian restore, pemeriksaan Binary Log, simulasi PITR dan RPO, serta otomatisasi arsip dan rotasi backup. Mekanisme ini membantu menjaga ketersediaan data dan mendukung proses pemulihan ketika terjadi gangguan.

