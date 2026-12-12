"""Загрузка Olist, контроль качества и команды прикладного доступа."""
import argparse
import csv
import hashlib
import json
import os
import sys
from datetime import datetime
from pathlib import Path
from uuid import UUID
from zipfile import ZipFile

import pandas as pd
import psycopg
from psycopg import sql
from psycopg.types.json import Jsonb


# Таблица, файл, точный порядок заголовков, ключ для проверки дублей.
SOURCES = {
    "customers": (
        "olist_customers_dataset.csv",
        "customer_id customer_unique_id customer_zip_code_prefix customer_city customer_state",
        "customer_id",
    ),
    "geo_observations": (
        "olist_geolocation_dataset.csv",
        "geolocation_zip_code_prefix geolocation_lat geolocation_lng geolocation_city geolocation_state",
        "zip_prefix latitude longitude city state",
    ),
    "order_items": (
        "olist_order_items_dataset.csv",
        "order_id order_item_id product_id seller_id shipping_limit_date price freight_value",
        "order_id item_no",
    ),
    "payments": (
        "olist_order_payments_dataset.csv",
        "order_id payment_sequential payment_type payment_installments payment_value",
        "order_id payment_no",
    ),
    "reviews": (
        "olist_order_reviews_dataset.csv",
        "review_id order_id review_score review_comment_title review_comment_message "
        "review_creation_date review_answer_timestamp",
        "review_id order_id",
    ),
    "orders": (
        "olist_orders_dataset.csv",
        "order_id customer_id order_status order_purchase_timestamp order_approved_at "
        "order_delivered_carrier_date order_delivered_customer_date order_estimated_delivery_date",
        "order_id",
    ),
    "products": (
        "olist_products_dataset.csv",
        "product_id product_category_name product_name_lenght product_description_lenght "
        "product_photos_qty product_weight_g product_length_cm product_height_cm product_width_cm",
        "product_id",
    ),
    "sellers": (
        "olist_sellers_dataset.csv",
        "seller_id seller_zip_code_prefix seller_city seller_state",
        "seller_id",
    ),
    "categories": (
        "product_category_name_translation.csv",
        "product_category_name product_category_name_english",
        "category_name",
    ),
}

LOAD_ORDER = (
    "buyers", "customers", "categories", "products", "sellers",
    "geo_observations", "orders", "order_items", "payments", "reviews",
)
CHUNK_SIZE = 1024 * 1024


def source_quality(cursor, table, column_names, key_columns):
    identifiers = [sql.Identifier(column) for column in column_names]
    count_nulls = sql.SQL(", ").join(
        sql.SQL("count(*) FILTER (WHERE {} IS NULL)").format(column)
        for column in identifiers
    )
    staging = sql.Identifier("pg_temp", table)
    cursor.execute(sql.SQL("SELECT count(*), {} FROM {}").format(count_nulls, staging))
    rows, *nulls = cursor.fetchone()
    keys = sql.SQL(", ").join(map(sql.Identifier, key_columns))
    cursor.execute(
        sql.SQL("SELECT coalesce(sum(n - 1), 0)::bigint FROM "
                "(SELECT count(*) AS n FROM {} GROUP BY {}) duplicates").format(staging, keys)
    )
    duplicates = cursor.fetchone()[0]
    if duplicates and table != "geo_observations":
        raise ValueError(f"{table}: дубли по ключу ({', '.join(key_columns)}): {duplicates}")
    return {"rows": rows, "nulls": dict(zip(column_names, nulls)), "duplicates": duplicates}


def stage_source(cursor, archive, table, source):
    filename, expected_header, key_columns = source
    staging = sql.Identifier("pg_temp", table)
    cursor.execute("SELECT column_name FROM information_schema.columns "
                   "WHERE table_schema = 'market' AND table_name = %s "
                   "AND is_identity = 'NO' ORDER BY ordinal_position", (table,))
    columns = [row[0] for row in cursor.fetchall()]
    cursor.execute(sql.SQL("CREATE TEMP TABLE {} ON COMMIT DROP AS SELECT {} FROM {} WITH NO DATA").format(
        sql.Identifier(table), sql.SQL(", ").join(map(sql.Identifier, columns)),
        sql.Identifier("market", table),
    ))
    with archive.open(filename) as stream:
        header = next(csv.reader([stream.readline().decode("utf-8-sig")]))
        if header != expected_header.split() or len(header) != len(columns):
            raise ValueError(f"{filename}: неожиданный заголовок")
        with cursor.copy(sql.SQL("COPY {} FROM STDIN (FORMAT csv, ENCODING 'UTF8')").format(staging)) as copy:
            while block := stream.read(CHUNK_SIZE):
                copy.write(block)
    quality = source_quality(cursor, table, columns, key_columns.split())
    return columns, quality


def load_archive(connection, archive_path, replace):
    with archive_path.open("rb") as stream:
        checksum = hashlib.file_digest(stream, "sha256").hexdigest()
        stream.seek(0)
        with ZipFile(stream) as archive, connection.transaction(), connection.cursor() as cursor:
            cursor.execute("SELECT pg_advisory_xact_lock(20261206, 1)")
            cursor.execute("SELECT archive_sha256 FROM control.import_runs ORDER BY run_id DESC LIMIT 1")
            previous = cursor.fetchone()
            if previous == (checksum,):
                print("Этот снимок уже опубликован.")
                return
            if previous and not replace:
                raise ValueError("Снимок уже есть. Ключ --replace разрешает замену рабочих таблиц.")

            columns_by_table = {}
            quality = {}
            for table, source in SOURCES.items():
                columns_by_table[table], quality[source[0]] = stage_source(cursor, archive, table, source)
            total = sum(check["rows"] for check in quality.values())
            if total < 1_000_000 or any(check["rows"] == 0 for check in quality.values()):
                raise ValueError(f"Недостаточно данных для учебного датасета: {total} строк")

            targets = sql.SQL(", ").join(sql.Identifier("market", table) for table in LOAD_ORDER)
            cursor.execute(sql.SQL("TRUNCATE {} RESTART IDENTITY").format(targets))
            for table in LOAD_ORDER:
                if table == "buyers":
                    cursor.execute("INSERT INTO market.buyers SELECT DISTINCT buyer_id FROM pg_temp.customers")
                else:
                    columns = sql.SQL(", ").join(map(sql.Identifier, columns_by_table[table]))
                    cursor.execute(sql.SQL("INSERT INTO {} ({}) SELECT {} FROM {}").format(
                        sql.Identifier("market", table), columns, columns, sql.Identifier("pg_temp", table),
                    ))
                if table == "categories":
                    cursor.execute("INSERT INTO market.categories (category_name) "
                                   "SELECT DISTINCT category_name FROM pg_temp.products "
                                   "WHERE category_name IS NOT NULL ON CONFLICT DO NOTHING")

            for table in LOAD_ORDER:
                cursor.execute(sql.SQL("ANALYZE {}").format(sql.Identifier("market", table)))
            cursor.execute("REFRESH MATERIALIZED VIEW reporting.seller_risk_mart")
            cursor.execute(
                "INSERT INTO control.import_runs (archive_sha256, quality) VALUES (%s, %s)",
                (checksum, Jsonb(quality)),
            )
    print(f"Опубликовано исходных строк: {total:,}")
    print(json.dumps(quality, ensure_ascii=False, indent=2))


def export_mart(connection, output):
    with connection.cursor() as cursor:
        cursor.execute("SELECT * FROM reporting.seller_risk_mart ORDER BY state, risk")
        frame = pd.DataFrame.from_records(cursor.fetchall(), columns=[col.name for col in cursor.description])
    output.parent.mkdir(parents=True, exist_ok=True)
    frame.to_csv(output, index=False, encoding="utf-8-sig")
    print(f"{len(frame)} строк → {output}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    load = commands.add_parser("load")
    load.add_argument("archive", type=Path)
    load.add_argument("--replace", action="store_true")
    show = commands.add_parser("order")
    show.add_argument("order_id", type=UUID)
    update = commands.add_parser("delivery")
    update.add_argument("order_id", type=UUID)
    update.add_argument("delivered_at", type=datetime.fromisoformat)
    export = commands.add_parser("export")
    export.add_argument("output", type=Path)
    commands.add_parser("quality")
    args = parser.parse_args()
    try:
        # Используются также стандартные PGHOST, PGPORT, PGDATABASE, PGUSER и pgpass.
        with psycopg.connect(os.environ.get("OLIST_DSN", ""), autocommit=True) as connection:
            if args.command == "load":
                load_archive(connection, args.archive, args.replace)
            elif args.command == "export":
                export_mart(connection, args.output)
            elif args.command == "order":
                row = connection.execute(
                    "SELECT order_id, status, purchased_at, estimated_at, delivered_at "
                    "FROM market.orders WHERE order_id = %s", (args.order_id,)
                ).fetchone()
                print(row if row else "Заказ не найден.")
            elif args.command == "delivery":
                if args.delivered_at.tzinfo is not None:
                    raise ValueError("Дата должна быть локальной, без смещения часового пояса.")
                with connection.transaction():
                    row = connection.execute(
                        "UPDATE market.orders SET delivered_at = %s WHERE order_id = %s "
                        "RETURNING order_id, delivered_at", (args.delivered_at, args.order_id)
                    ).fetchone()
                    if row is None:
                        raise ValueError("Заказ не найден.")
                print(row)
            elif args.command == "quality":
                row = connection.execute(
                    "SELECT quality FROM control.import_runs ORDER BY run_id DESC LIMIT 1"
                ).fetchone()
                print(json.dumps(row[0], ensure_ascii=False, indent=2) if row else "Импорта ещё не было.")
    except (OSError, ValueError, psycopg.Error) as error:
        print(f"Ошибка: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

