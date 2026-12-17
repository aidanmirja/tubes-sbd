# Tahap 5: Backup dan Recovery (Olist, MySQL 8)

Folder ini berisi bukti dan skrip Tahap 5 Tugas Besar Sistem Basis Data. Salin seluruh isinya ke akar repositori `tubes-sbd`.

```
backup-recovery/
├── laporan/Laporan_Tahap5_Backup_Recovery.md   laporan lengkap (rencana, full backup, binlog, bencana, PITR, RTO, otomasi)
├── bukti/                                      tangkapan layar 01 sampai 06d
├── scripts/
│   ├── backup_full.ps1                         full backup + catat ukuran/durasi + rotasi
│   ├── archive_binlog.ps1                      arsip binary log + rotasi
│   ├── restore_pitr.ps1                        restore, ukur RTO, PITR dengan mysqlbinlog
│   └── register_tasks.ps1                      daftarkan jadwal di Task Scheduler
├── sql/simulasi_bencana.sql                    simulasi DELETE tanpa WHERE di database uji
└── backup-olist/                               tempat dump (isinya tidak diunggah, lihat .gitignore)
```

## Cara menjalankan

Prasyarat: Windows, MySQL 8 (Laragon) dengan `log_bin = ON` dan `binlog_format = ROW`, PowerShell. Jika `root` memakai kata sandi, set `MYSQL_PWD` di environment (jangan tulis di kode).

1. Full backup: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\backup_full.ps1`
2. Arsip binlog: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\archive_binlog.ps1`
3. Simulasi bencana: `mysql -u root < sql\simulasi_bencana.sql`
4. Restore + ukur RTO: `scripts\restore_pitr.ps1 -Dump backup-olist\<dump>.sql`
5. PITR: tambahkan `-Binlog <path mysql-bin.00000N> -StartPosition <posisi dari komentar dump> -StopPosition <posisi sebelum DELETE>`
6. Jadwal otomatis (PowerShell Administrator): `scripts\register_tasks.ps1`

## Hasil singkat

| Target RTO | RTO aktual | Baris `orders` | `CHECKSUM TABLE orders` |
| --- | --- | --- | --- |
| 300 detik | 61,42 detik | 1.093.851 | 4250017735 |

Dump 1 juta baris tidak diunggah ke GitHub/LMS (`backup-olist/.gitignore`).
