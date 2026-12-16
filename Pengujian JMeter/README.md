
## Hasil Pengujian Beban JMeter

File laporan lengkap:
[Hasil_Uji_Beban_JMeter.xlsx](Pengujian%20JMeter/Hasil_Uji_Beban_JMeter.xlsx)

### 1. Hasil Pengujian Keseluruhan

| Users | Sampel | Error (%) | Rata-rata (ms) | P95 (ms) | Throughput (/s) | Apdex |
|---:|---:|---:|---:|---:|---:|---:|
| 10 | 389 | 0 | 3.007,01 | 9.354 | 3,19 | 0,630 |
| 25 | 397 | 0 | 7.526,61 | 22.930,1 | 2,92 | 0,426 |
| 50 | 394 | 0 | 13.573,97 | 44.035 | 2,78 | 0,374 |
| 100 | 498 | 0 | 19.150,91 | 56.646,75 | 2,99 | 0,299 |
| 200 | 599 | 0 | 19.214,80 | 59.508 | 3,01 | 0,292 |

### 2. Hasil Pengujian Per Sampler

#### A. Search Orders

| Users | Rata-rata (ms) | P95 (ms) | Throughput (/s) | Apdex |
|---:|---:|---:|---:|---:|
| 10 | 8.418,42 | 10.625,1 | 1,09 | 0 |
| 25 | 19.965,10 | 24.899 | 1,02 | 0 |
| 50 | 32.988,34 | 46.452 | 0,93 | 0 |
| 100 | 41.065,34 | 58.157 | 1,05 | 0 |
| 200 | 43.410,72 | 63.606 | 1,01 | 0 |

#### B. Login

| Users | Rata-rata (ms) | P95 (ms) | Throughput (/s) | Apdex |
|---:|---:|---:|---:|---:|
| 10 | 356,72 | 561 | 1,13 | 0,919 |
| 25 | 1.662,81 | 3.765 | 1,16 | 0,353 |
| 50 | 6.982,92 | 15.477,8 | 1,11 | 0,194 |
| 100 | 11.569,89 | 23.157 | 1,41 | 0,143 |
| 200 | 12.662,97 | 25.679,7 | 1,52 | 0,182 |

#### C. Test Customers

| Users | Rata-rata (ms) | P95 (ms) | Throughput (/s) | Apdex |
|---:|---:|---:|---:|---:|
| 10 | 13,03 | 139,1 | 13,36 | 1,000 |
| 25 | 14,59 | 142,7 | 13,20 | 1,000 |
| 50 | 17,57 | 150,5 | 12,90 | 1,000 |
| 100 | 16,93 | 154,5 | 13,04 | 1,000 |
| 200 | 14,58 | 127,8 | 13,38 | 1,000 |

### 3. Analisis Hasil Pengujian

1. Tidak terdapat error pada seluruh tahap pengujian (0%). Namun, waktu respons meningkat seiring bertambahnya beban.
2. Search Orders menjadi bottleneck utama dengan rata-rata waktu respons meningkat dari 8,4 detik menjadi 43,4 detik.
3. Throughput total relatif stagnan pada kisaran 2,8–3,2 request/detik.
4. Login mulai mengalami penurunan performa ketika beban bertambah.
5. Test Customers menunjukkan performa relatif stabil pada seluruh tahap pengujian.

### 4. Kesimpulan

- Sistem menunjukkan indikasi kejenuhan sejak beban rendah.
- Search Orders merupakan bagian yang paling membutuhkan optimasi.
- Penambahan jumlah pengguna tidak meningkatkan throughput secara signifikan.
- Prioritas perbaikan adalah optimasi query database, penggunaan indeks, pagination, dan caching.
- Pengujian lanjutan diperlukan dengan pemantauan CPU, memori, dan koneksi database.

### 5. File Dokumentasi

| File | Keterangan |
|---|---|
| [Laporan Excel](Pengujian%20JMeter/Hasil_Uji_Beban_JMeter.xlsx) | Laporan lengkap hasil pengujian |
| [JMeter Test Plan](Pengujian%20JMeter/Tubes_SBD_Stress_Test.jmx) | Konfigurasi pengujian |
