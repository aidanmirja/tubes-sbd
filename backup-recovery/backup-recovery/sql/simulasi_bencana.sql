-- Tahap 5: simulasi bencana pada database uji (BUKAN olist_sbd)
-- Jalankan dengan: mysql -u root < sql/simulasi_bencana.sql
CREATE DATABASE IF NOT EXISTS olist_recovery_test;
USE olist_recovery_test;

-- Tabel kecil untuk mendemonstrasikan PITR
CREATE TABLE IF NOT EXISTS pitr_demo (
  id INT PRIMARY KEY,
  keterangan VARCHAR(100) NOT NULL
);
INSERT INTO pitr_demo VALUES (1, 'Data sebelum simulasi bencana')
  ON DUPLICATE KEY UPDATE keterangan = VALUES(keterangan);

-- Catat waktu sebelum bencana
SELECT NOW() AS waktu_sebelum_bencana;
SELECT COUNT(*) AS jumlah_orders FROM orders;
CHECKSUM TABLE orders;

-- BENCANA: DELETE tanpa WHERE
SELECT NOW() AS waktu_bencana;
DELETE FROM pitr_demo;
