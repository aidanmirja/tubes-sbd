-- generator.sql : memperbesar tabel orders menjadi ±1,09 juta baris
-- Prasyarat: schema.sql dan migrasi.sql sudah dijalankan (orders = 99.441 baris)
-- Cara kerja: kloning orders asli 10x dengan order_id baru (MD5), customer_id
--   dipilih dengan distribusi miring, tanggal digeser 1-365 hari
-- Hasil: 99.441 + (99.441 x 10) = 1.093.851 baris

USE olist_sbd;

DROP TABLE IF EXISTS seed_orders, tmp_cust;
CREATE TABLE seed_orders AS SELECT * FROM orders;

CREATE TABLE tmp_cust (
  rn INT AUTO_INCREMENT PRIMARY KEY,
  customer_id CHAR(32) NOT NULL
);
INSERT INTO tmp_cust (customer_id) SELECT customer_id FROM customers;

DROP PROCEDURE IF EXISTS gen_orders;
DELIMITER //
CREATE PROCEDURE gen_orders(IN copies INT)
BEGIN
  DECLARE v_k INT DEFAULT 1;
  DECLARE n_cust INT;
    IF (SELECT COUNT(*) FROM orders) > 200000 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'orders sudah diperbesar. Jalankan ulang dari schema.sql dan migrasi.sql dulu.';
  END IF;
  SELECT COUNT(*) INTO n_cust FROM tmp_cust;

  SET foreign_key_checks = 0;
  SET unique_checks = 0;

  WHILE v_k <= copies DO
    INSERT INTO orders
      (order_id, customer_id, order_status, order_purchase_timestamp, order_approved_at,
       order_delivered_carrier_date, order_delivered_customer_date, order_estimated_delivery_date)
    SELECT
      MD5(CONCAT(x.order_id, '-', v_k)),
      c.customer_id,
      x.order_status,
      x.order_purchase_timestamp      + INTERVAL x.shift_d DAY,
      x.order_approved_at             + INTERVAL x.shift_d DAY,
      x.order_delivered_carrier_date  + INTERVAL x.shift_d DAY,
      x.order_delivered_customer_date + INTERVAL x.shift_d DAY,
      x.order_estimated_delivery_date + INTERVAL x.shift_d DAY
    FROM (
      SELECT so.*,
        MOD(CONV(SUBSTRING(MD5(CONCAT(so.order_id,'-',v_k)),1,6),16,10),365) + 1 AS shift_d,
        FLOOR(POW(CONV(SUBSTRING(MD5(CONCAT(so.order_id,'-',v_k,'c')),1,7),16,10)/268435456, 2) * n_cust) + 1 AS rn
      FROM seed_orders so
    ) x
    JOIN tmp_cust c ON c.rn = x.rn;

    SET v_k = v_k + 1;
  END WHILE;

  SET unique_checks = 1;
  SET foreign_key_checks = 1;
END //
DELIMITER ;

SET @mulai = NOW(6);
CALL gen_orders(10);
SET @selesai = NOW(6);
SELECT TIMESTAMPDIFF(SECOND, @mulai, @selesai) AS detik_pembuatan_data;

DROP TABLE seed_orders, tmp_cust;