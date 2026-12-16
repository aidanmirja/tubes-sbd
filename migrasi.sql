USE olist_sbd;
SET foreign_key_checks = 0;

INSERT INTO product_category_translation
SELECT * FROM olist_db.product_category_translation;

INSERT INTO customers
  (customer_id, customer_unique_id, customer_zip_code_prefix, customer_city, customer_state)
SELECT customer_id, customer_unique_id, customer_zip_code_prefix, customer_city, customer_state
FROM olist_db.customers;

INSERT INTO sellers
SELECT * FROM olist_db.sellers;

INSERT INTO products
  (product_id, product_category_name, product_name_lenght, product_description_lenght,
   product_photos_qty, product_weight_g, product_length_cm, product_height_cm, product_width_cm)
SELECT p.product_id, t.product_category_name, p.product_name_lenght, p.product_description_lenght,
       p.product_photos_qty, p.product_weight_g, p.product_length_cm, p.product_height_cm, p.product_width_cm
FROM olist_db.products p
LEFT JOIN olist_db.product_category_translation t
       ON t.product_category_name = p.product_category_name;

INSERT INTO orders SELECT * FROM olist_db.orders;
INSERT INTO order_items SELECT * FROM olist_db.order_items;
INSERT INTO order_payments SELECT * FROM olist_db.order_payments;

INSERT IGNORE INTO order_reviews
SELECT review_id, order_id, review_score, review_comment_title, review_comment_message,
       review_creation_date, review_answer_timestamp
FROM olist_db.order_reviews;

SET foreign_key_checks = 1;