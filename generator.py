import mysql.connector
from faker import Faker
import random
import uuid
import time
from datetime import timedelta

DB_CONFIG = {
    "host": "localhost",
    "user": "root",
    "password": "",
    "database": "olist_sbd_test"
}

TARGET_ROWS = 1093851
BATCH_SIZE = 5000

fake = Faker("pt_BR")
Faker.seed(42)
random.seed(42)


def generate_orders():
    total_start = time.perf_counter()

    connection = mysql.connector.connect(**DB_CONFIG)
    cursor = connection.cursor()

    try:
        cursor.execute("SELECT COUNT(*) FROM orders")
        current_rows = cursor.fetchone()[0]

        remaining = TARGET_ROWS - current_rows

        if remaining <= 0:
            print(f"Data sudah mencapai target: {current_rows:,}")
            return

        print(f"Data awal       : {current_rows:,}")
        print(f"Data tambahan   : {remaining:,}")
        print(f"Target akhir    : {TARGET_ROWS:,}")

        cursor.execute("SELECT customer_id FROM customers")
        customers = [row[0] for row in cursor.fetchall()]

        if not customers:
            raise ValueError("Data customers kosong.")

        insert_query = """
            INSERT INTO orders (
                order_id,
                customer_id,
                order_status,
                order_purchase_timestamp,
                order_approved_at,
                order_delivered_carrier_date,
                order_delivered_customer_date,
                order_estimated_delivery_date
            )
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
        """

        statuses = [
            "delivered",
            "shipped",
            "processing",
            "approved",
            "invoiced",
            "canceled",
            "unavailable",
            "created"
        ]

        weights = [75, 8, 5, 3, 2, 3, 2, 2]

        batch = []
        generated = 0

        generation_start = time.perf_counter()

        while generated < remaining:
            purchase_date = fake.date_time_between(
                start_date="-10y",
                end_date="now"
            )

            status = random.choices(
                statuses,
                weights=weights,
                k=1
            )[0]

            approved_at = None
            carrier_date = None
            delivered_date = None

            if status not in ["created", "canceled", "unavailable"]:
                approved_at = purchase_date + timedelta(
                    hours=random.randint(1, 48)
                )

            if status in ["shipped", "delivered"]:
                carrier_date = approved_at + timedelta(
                    days=random.randint(1, 5)
                )

            if status == "delivered":
                delivered_date = carrier_date + timedelta(
                    days=random.randint(2, 20)
                )

            estimated_date = purchase_date + timedelta(
                days=random.randint(5, 30)
            )

            customer_id = random.choice(customers)

            order_id = uuid.uuid4().hex

            batch.append((
                order_id,
                customer_id,
                status,
                purchase_date,
                approved_at,
                carrier_date,
                delivered_date,
                estimated_date
            ))

            generated += 1

            if len(batch) >= BATCH_SIZE:
                cursor.executemany(insert_query, batch)
                connection.commit()

                print(
                    f"Berhasil memasukkan {generated:,} "
                    f"dari {remaining:,} data tambahan"
                )

                batch.clear()

        if batch:
            cursor.executemany(insert_query, batch)
            connection.commit()

        generation_end = time.perf_counter()

        cursor.execute("SELECT COUNT(*) FROM orders")
        final_rows = cursor.fetchone()[0]

        total_end = time.perf_counter()

        print("\n=== HASIL GENERATE DATA ===")
        print(f"Jumlah data akhir : {final_rows:,}")
        print(f"Data berhasil dibuat: {generated:,}")
        print(f"Waktu insert      : {generation_end - generation_start:.2f} detik")
        print(f"Waktu total       : {total_end - total_start:.2f} detik")

    except Exception:
        connection.rollback()
        raise

    finally:
        cursor.close()
        connection.close()


if __name__ == "__main__":
    generate_orders()