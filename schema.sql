DROP DATABASE IF EXISTS olist_sbd;
CREATE DATABASE olist_sbd CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE olist_sbd;

-- ================= MASTER =================
CREATE TABLE product_category_translation (
  product_category_name         VARCHAR(100) NOT NULL,
  product_category_name_english VARCHAR(100) NOT NULL,
  PRIMARY KEY (product_category_name)
) ENGINE=InnoDB;

CREATE TABLE customers (
  customer_id              CHAR(32)     NOT NULL,
  customer_unique_id       CHAR(32)     NOT NULL,
  customer_zip_code_prefix INT          NULL,
  customer_city            VARCHAR(100) NOT NULL,
  customer_state           CHAR(2)      NOT NULL,
  customer_phone_enc       VARBINARY(255) NULL,
  PRIMARY KEY (customer_id)
) ENGINE=InnoDB;

CREATE TABLE sellers (
  seller_id              CHAR(32)     NOT NULL,
  seller_zip_code_prefix INT          NULL,
  seller_city            VARCHAR(100) NOT NULL,
  seller_state           CHAR(2)      NOT NULL,
  PRIMARY KEY (seller_id)
) ENGINE=InnoDB;

CREATE TABLE products (
  product_id                 CHAR(32)     NOT NULL,
  product_category_name      VARCHAR(100) NULL,
  product_name_lenght        INT NULL,
  product_description_lenght INT NULL,
  product_photos_qty         INT NULL,
  product_weight_g           INT NULL,
  product_length_cm          INT NULL,
  product_height_cm          INT NULL,
  product_width_cm           INT NULL,
  stock_qty                  INT NOT NULL DEFAULT 1000,
  PRIMARY KEY (product_id),
  CONSTRAINT fk_prod_cat FOREIGN KEY (product_category_name)
    REFERENCES product_category_translation (product_category_name),
  CONSTRAINT chk_stock CHECK (stock_qty >= 0)
) ENGINE=InnoDB;

-- ================= TRANSAKSI =================
CREATE TABLE orders (
  order_id                      CHAR(32)    NOT NULL,
  customer_id                   CHAR(32)    NOT NULL,
  order_status                  VARCHAR(30) NOT NULL,
  order_purchase_timestamp      DATETIME    NOT NULL,
  order_approved_at             DATETIME    NULL,
  order_delivered_carrier_date  DATETIME    NULL,
  order_delivered_customer_date DATETIME    NULL,
  order_estimated_delivery_date DATETIME    NULL,
  PRIMARY KEY (order_id),
  CONSTRAINT fk_orders_cust FOREIGN KEY (customer_id) REFERENCES customers (customer_id),
  CONSTRAINT chk_status CHECK (order_status IN
    ('created','approved','invoiced','processing','shipped','delivered','unavailable','canceled'))
) ENGINE=InnoDB;

CREATE TABLE order_items (
  order_id            CHAR(32)      NOT NULL,
  order_item_id       INT           NOT NULL,
  product_id          CHAR(32)      NOT NULL,
  seller_id           CHAR(32)      NOT NULL,
  shipping_limit_date DATETIME      NULL,
  price               DECIMAL(10,2) NOT NULL,
  freight_value       DECIMAL(10,2) NOT NULL,
  PRIMARY KEY (order_id, order_item_id),
  CONSTRAINT fk_oi_order   FOREIGN KEY (order_id)   REFERENCES orders (order_id),
  CONSTRAINT fk_oi_product FOREIGN KEY (product_id) REFERENCES products (product_id),
  CONSTRAINT fk_oi_seller  FOREIGN KEY (seller_id)  REFERENCES sellers (seller_id),
  CONSTRAINT chk_price CHECK (price >= 0 AND freight_value >= 0)
) ENGINE=InnoDB;

CREATE TABLE order_payments (
  order_id             CHAR(32)      NOT NULL,
  payment_sequential   INT           NOT NULL,
  payment_type         VARCHAR(30)   NOT NULL,
  payment_installments INT           NOT NULL,
  payment_value        DECIMAL(10,2) NOT NULL,
  PRIMARY KEY (order_id, payment_sequential),
  CONSTRAINT fk_pay_order FOREIGN KEY (order_id) REFERENCES orders (order_id),
  CONSTRAINT chk_pay CHECK (payment_value >= 0 AND payment_installments >= 0)
) ENGINE=InnoDB;

CREATE TABLE order_reviews (
  review_id               CHAR(32) NOT NULL,
  order_id                CHAR(32) NOT NULL,
  review_score            TINYINT  NOT NULL,
  review_comment_title    TEXT NULL,
  review_comment_message  TEXT NULL,
  review_creation_date    DATETIME NULL,
  review_answer_timestamp DATETIME NULL,
  PRIMARY KEY (review_id, order_id),
  CONSTRAINT fk_rev_order FOREIGN KEY (order_id) REFERENCES orders (order_id),
  CONSTRAINT chk_score CHECK (review_score BETWEEN 1 AND 5)
) ENGINE=InnoDB;

-- ================= APLIKASI & KEAMANAN =================
CREATE TABLE users (
  user_id       INT AUTO_INCREMENT PRIMARY KEY,
  username      VARCHAR(50)  NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  role          ENUM('admin','operator','manajer') NOT NULL,
  created_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_username (username)
) ENGINE=InnoDB;

CREATE TABLE audit_log (
  log_id     BIGINT AUTO_INCREMENT PRIMARY KEY,
  table_name VARCHAR(50)  NOT NULL,
  action     ENUM('INSERT','UPDATE','DELETE') NOT NULL,
  record_pk  VARCHAR(100) NOT NULL,
  old_value  JSON NULL,
  new_value  JSON NULL,
  changed_by VARCHAR(100) NOT NULL,
  changed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- ================= INDEX TAMBAHAN =================
CREATE INDEX idx_orders_status   ON orders (order_status);
CREATE INDEX idx_orders_purchase ON orders (order_purchase_timestamp);
CREATE INDEX idx_cust_city       ON customers (customer_city);