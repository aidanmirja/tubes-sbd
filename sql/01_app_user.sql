-- Akun khusus aplikasi dengan hak seminimal mungkin (least privilege).
-- Jalankan sebagai root di phpMyAdmin / terminal MySQL. Ganti password sebelum dijalankan.
CREATE USER IF NOT EXISTS 'app_user'@'localhost' IDENTIFIED BY 'qwert';
-- Baca saja
GRANT SELECT ON olist_sbd.users                       TO 'app_user'@'localhost';
GRANT SELECT ON olist_sbd.sellers                     TO 'app_user'@'localhost';
GRANT SELECT ON olist_sbd.product_category_translation TO 'app_user'@'localhost';

-- Master yang di-CRUD aplikasi
GRANT SELECT, INSERT, UPDATE, DELETE ON olist_sbd.customers TO 'app_user'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON olist_sbd.products  TO 'app_user'@'localhost';

-- Transaksi (checkout): tidak ada UPDATE/DELETE pada data transaksi
GRANT SELECT, INSERT ON olist_sbd.orders         TO 'app_user'@'localhost';
GRANT SELECT, INSERT ON olist_sbd.order_items    TO 'app_user'@'localhost';
GRANT SELECT, INSERT ON olist_sbd.order_payments TO 'app_user'@'localhost';

-- Audit: hanya boleh menambah log
GRANT INSERT ON olist_sbd.audit_log TO 'app_user'@'localhost';

FLUSH PRIVILEGES;
SHOW GRANTS FOR 'app_user'@'localhost';
