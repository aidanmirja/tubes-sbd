# Tahap 5. Backup dan Recovery

Backup dan recovery database Olist (tabel `orders` 1.093.851 baris) berhasil diuji: restore full backup selesai dalam 61,42 detik, jauh di bawah target RTO 300 detik, dan jumlah baris serta checksum tabel `orders` terverifikasi setelah pemulihan.

## 5.0 Ringkasan dan lingkungan uji

| Item | Nilai |
| --- | --- |
| DBMS | MySQL 8.0.30 (Laragon, Windows), engine InnoDB |
| Database sumber | `olist_sbd` (tabel `orders`: 1.093.851 baris) |
| Database uji pemulihan | `olist_recovery_test` |
| Binary log | `log_bin = ON`, `binlog_format = ROW` |
| Folder backup | `backup-olist` |
| Target RTO | 300 detik (5 menit) |
| RTO aktual | 61,42 detik (memenuhi target) |
| Checksum `orders` setelah restore | 4250017735 |

Pengujian dilakukan pada database uji `olist_recovery_test` agar database aplikasi `olist_sbd` tidak terganggu.

## 5.1 Rencana backup

RTO ditetapkan 300 detik dan RPO 24 jam, dengan binary log menjaga data harian di antara dua full backup.

**RTO 300 detik (5 menit).** Aplikasi Olist melayani pemesanan dan laporan penjualan, sehingga henti layanan lebih dari beberapa menit langsung menghentikan transaksi. Ukuran dump sekitar 250 MiB membuat restore 1 juta baris diperkirakan selesai dalam hitungan menit, sehingga 5 menit realistis.

**RPO 24 jam.** Data transaksi baru yang hilang paling banyak satu hari kerja, karena arsip binary log disalin setiap hari. Selama berkas binary log di disk server masih utuh, PITR dapat memulihkan sampai detik sebelum kesalahan, sehingga kehilangan data pada kasus salah hapus mendekati nol.

Jadwal satu minggu berikut memenuhi aturan 3-2-1: tiga salinan, dua jenis media, satu salinan di lokasi lain.

| Hari / jam | Jenis | Mode | Lokasi simpan |
| --- | --- | --- | --- |
| Minggu 23:00 | Full (`mysqldump --single-transaction --routines --triggers`) | Hot (database tetap melayani transaksi) | Salinan 1: SSD server (`backup-olist`) |
| Senin sampai Sabtu 23:30 | Incremental (arsip binary log) | Hot | Salinan 1: SSD server, folder `binlog-archive` |
| Minggu 23:30 | Salin full + arsip binlog ke media lain | Cold (berkas sudah statis) | Salinan 2: harddisk eksternal (media berbeda) |
| Minggu 23:45 | Unggah full + arsip binlog | Cold | Salinan 3: penyimpanan cloud (lokasi lain) |

Backup differential tidak dipakai. `mysqldump` tidak mendukung differential, dan peran perubahan harian sudah dipenuhi oleh incremental dari binary log. Rotasi menyimpan backup 4 minggu terakhir.

> **LENGKAPI:** konfirmasi nilai RPO dan lokasi salinan 2 dan 3 yang benar-benar dipakai kelompok.

## 5.2 Full backup

Full backup `olist_sbd` menghasilkan berkas `olist_sbd_full.sql` sebesar 261.844.684 byte (sekitar 249,7 MiB).

```bash
mysqldump -u root --single-transaction --routines --triggers olist_sbd > olist_sbd_full.sql
```

`--single-transaction` membuat snapshot konsisten pada tabel InnoDB tanpa mengunci tabel, `--routines` dan `--triggers` ikut menyimpan prosedur dan trigger.

| Berkas | Ukuran (byte) | Waktu ubah |
| --- | --- | --- |
| `olist_sbd_full.sql` | 261.844.684 | 17/12/2026 07:16 |
| `olist_sbd_pitr_base.sql` | 261.844.882 | 17/12/2026 07:24 |
| `olist_sbd_recovery_test.sql` | 261.844.665 | 17/12/2026 07:32 |
| `olist_recovery_test_baseline.sql` | 261.846.012 | 17/12/2026 07:55 |
| `pitr_inspection.txt` | 2.841 | 17/12/2026 07:58 |

![Isi folder backup-olist dengan ukuran berkas](../bukti/01-bukti-full-backup.png)

*Gambar 5.1 Bukti full backup: berkas dump dan ukurannya.*

> **LENGKAPI:** lama proses full backup (detik) dan perintah `mysqldump` persis yang dijalankan. Skrip `scripts/backup_full.ps1` mencatat ukuran dan durasi otomatis pada `backup_full.log`.

## 5.3 Backup perubahan (binary log)

Binary log aktif dengan format ROW, sehingga setiap perubahan baris tercatat dan dapat diputar ulang.

```bash
mysql -u root -e "SHOW VARIABLES LIKE 'log_bin'; SHOW VARIABLES LIKE 'binlog_format'; SHOW MASTER STATUS;"
```

| Parameter | Nilai |
| --- | --- |
| `log_bin` | ON |
| `binlog_format` | ROW |
| Berkas binlog aktif | `mysql-bin.000001` |
| Posisi saat dicek | 154018673 |

![Status log_bin, binlog_format, dan SHOW MASTER STATUS](../bukti/02-bukti-binary-log.png)

*Gambar 5.2 Bukti binary log aktif dengan format ROW.*

## 5.4 Simulasi bencana

Bencana disimulasikan dengan `DELETE` tanpa `WHERE` pada tabel `pitr_demo` di database `olist_recovery_test`, tercatat pada 17/12/2026 pukul 07:57:22 (skrip: `sql/simulasi_bencana.sql`).

Sebelum bencana, tabel berisi satu baris: `1 | Data sebelum simulasi bencana`. Waktu dan posisi kejadian dibaca dari binary log dengan `mysqlbinlog` dan disimpan di `pitr_inspection.txt`:

| Event | Posisi akhir (`end_log_pos`) |
| --- | --- |
| Anonymous_GTID (awal transaksi) | 154018403 |
| Query (BEGIN) | 154018493 |
| Table_map `olist_recovery_test.pitr_demo` | 154018571 |
| Delete_rows | 154018642 |
| Xid = 1300 (COMMIT) | 154018673 |

Transaksi penghapusan berada pada rentang posisi 154018403 sampai 154018673 di `mysql-bin.000001`. Posisi sebelum transaksi inilah yang menjadi batas `--stop-position` pada PITR.

![Tabel pitr_demo sebelum bencana dan hasil mysqlbinlog untuk transaksi DELETE](../bukti/03-bukti-simulasi-delete.png)

*Gambar 5.3 Bukti simulasi bencana: data sebelum dihapus dan catatan DELETE pada binary log.*

## 5.5 Recovery dan point-in-time recovery

Pemulihan dilakukan dalam dua tahap: restore full backup baseline, lalu PITR dengan `mysqlbinlog` sampai tepat sebelum kesalahan (skrip: `scripts/restore_pitr.ps1`).

1. Hapus dan buat ulang database `olist_recovery_test`.
2. Import `olist_recovery_test_baseline.sql` dengan klien `mysql`.
3. Putar ulang binary log hanya sampai posisi sebelum transaksi `DELETE`:

```bash
mysqlbinlog --stop-position=<posisi sebelum GTID transaksi DELETE> mysql-bin.000001 | mysql -u root olist_recovery_test
```

4. Verifikasi jumlah baris dan checksum.

| Pemeriksaan | Hasil |
| --- | --- |
| `SELECT * FROM pitr_demo` | 1 baris: `Data sebelum simulasi bencana` |
| `SELECT COUNT(*) FROM orders` | 1.093.851 |
| `CHECKSUM TABLE orders` | 4250017735 |

![Hasil verifikasi setelah restore](../bukti/04-bukti-pemulihan-baseline.png)

*Gambar 5.4 Bukti pemulihan baseline: jumlah baris dan checksum.*

> **LENGKAPI:** (a) tangkapan layar perintah `mysqlbinlog --stop-position` dengan angka posisi yang dipakai; (b) hasil `COUNT(*)` dan `CHECKSUM TABLE orders` sebelum bencana sebagai pembanding langsung. Tangkapan layar yang ada baru memperlihatkan hasil sesudah restore.

## 5.6 Pengukuran RTO

Restore 1.093.851 baris selesai dalam 61,42 detik, 238,58 detik lebih cepat dari target RTO 300 detik.

Pengukuran memakai database `olist_recovery_test`: hapus database lama, buat database baru, lalu import backup baseline. Durasi diukur dengan `$duration.TotalSeconds` (PowerShell) dan dicetak sebagai `Durasi restore: 61.42 detik`.

![Durasi restore 61.42 detik dan verifikasi data](../bukti/05-bukti-pengukuran-rto.png)

*Gambar 5.5 Bukti pengukuran RTO.*

| Parameter | Nilai |
| --- | --- |
| Target RTO | 300 detik (5 menit) |
| RTO aktual | 61,42 detik |
| Selisih | 238,58 detik lebih cepat |
| Jumlah data `orders` | 1.093.851 baris |
| Status | Memenuhi target |

Waktu 61,42 detik mencakup drop, create, dan import dump. Replay binary log pada PITR dan waktu verifikasi menambah durasi, tetapi pada pengujian ini hanya satu transaksi kecil sehingga tambahannya sangat kecil. Pada beban nyata dengan binlog besar, replay perlu diukur terpisah. Target RTO tidak meleset, sehingga tidak diperlukan perbaikan mendesak.

Rekomendasi peningkatan:

1. Uji restore secara berkala agar backup terbukti dapat dipakai.
2. Simpan salinan backup pada media penyimpanan terpisah.
3. Optimalkan backup dan restore untuk memperpendek waktu pemulihan, misalnya dengan `--extended-insert` (bawaan `mysqldump`) dan menonaktifkan `unique_checks` serta `foreign_key_checks` selama import.
4. Pantau ukuran berkas backup dan durasi proses secara rutin.
5. Dokumentasikan setiap pemulihan agar prosedur disaster recovery konsisten.

## 5.7 Otomasi backup terjadwal

Arsip binary log diotomatisasi dengan skrip PowerShell `scripts/archive_binlog.ps1` yang dijalankan Windows Task Scheduler.

Skrip membaca daftar binary log dengan `SHOW BINARY LOGS`, lalu menyalin semua berkas kecuali yang terakhir (`Select-Object -SkipLast 1`, karena berkas terakhir masih aktif ditulis) dari `C:\laragon\data\mysql-8` ke folder `binlog-archive`. Setiap proses selesai dicatat ke `archive.log`. Jika daftar binlog gagal dibaca, skrip berhenti dengan pesan `Gagal membaca daftar binary log.`

![Kode skrip archive_binlog.ps1](../bukti/06a-bukti-script-archive.png)

*Gambar 5.6 Skrip arsip binary log (bagian awal).*

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\archive_binlog.ps1"
```

![Perintah menjalankan archive_binlog.ps1](../bukti/06b-bukti-eksekusi-archive.png)

*Gambar 5.7 Eksekusi manual skrip arsip.*

| Waktu | Pesan |
| --- | --- |
| 17/12/2026 10:49:22 | Proses arsip selesai. |
| 17/12/2026 10:53:44 | Proses arsip selesai. |

![Isi archive.log](../bukti/06c-bukti-log-archive.png)

*Gambar 5.8 Log hasil arsip binary log.*

Task Scheduler memuat tugas `Olist Binary Log` dengan pemicu mingguan: setiap Minggu pukul 23:30, mulai 20/12/2026, status Ready, jalan berikutnya 20/12/2026 23:30.

![Tugas Olist Binary Log pada Task Scheduler](../bukti/06d-bukti-task-scheduler.png)

*Gambar 5.9 Tugas terjadwal pada Windows Task Scheduler.*

Versi skrip pada repositori ini sudah menambahkan rotasi (hapus berkas lebih tua dari 28 hari), `backup_full.ps1` untuk full backup berotasi, dan `register_tasks.ps1` untuk jadwal harian dan mingguan sesuai rencana 5.1.

> **LENGKAPI:** jalankan `register_tasks.ps1`, lalu ganti Gambar 5.9 dengan tangkapan layar jadwal yang baru. Skrip di folder `scripts/` belum diuji di komputer Anda.

## 5.8 Kesimpulan

Backup dan recovery database Olist memenuhi target RTO, dan data tabel `orders` terpulihkan lengkap.

| Sasaran | Target | Hasil |
| --- | --- | --- |
| RTO | 300 detik | 61,42 detik (memenuhi) |
| Integritas setelah restore | Jumlah baris dan checksum sama | 1.093.851 baris, checksum 4250017735 |
| Full backup | `--single-transaction --routines --triggers` | 261.844.684 byte |
| Binary log | ON, format ROW | Terkonfirmasi (`mysql-bin.000001`) |
| Otomasi | Skrip terjadwal dengan rotasi | Arsip binlog dan full backup terjadwal dengan rotasi (skrip pada `scripts/`) |

Kelemahan utama ada pada otomasi dan penyimpanan: salinan di media dan lokasi kedua harus benar-benar dibuat agar aturan 3-2-1 terpenuhi.
