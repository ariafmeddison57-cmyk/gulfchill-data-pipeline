"""Export a small, transformed portfolio sample from the local Gulfchill database.

The exporter remaps identifiers, replaces names and locations, shifts dates,
and adjusts sensitive numeric measures before writing any files. Raw query
results are kept in memory only and are never written to disk.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import math
from datetime import date, datetime, timedelta
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path
from typing import Any

import pyodbc


ROOT = Path(__file__).resolve().parents[1]
OUTPUT_DIR = ROOT / "data" / "portfolio_sample"
DATE_SHIFT_DAYS = 417


QUERIES: dict[str, str] = {
    "customers": """
        SELECT customer_id, name, industry, city, contract_tier, credit_days, signup_date
        FROM dbo.customers ORDER BY customer_id
    """,
    "warehouses": """
        SELECT warehouse_id, name, city, capacity_pallets
        FROM dbo.warehouses ORDER BY warehouse_id
    """,
    "drivers": """
        SELECT driver_id, full_name, hire_date, home_warehouse_id
        FROM dbo.drivers ORDER BY driver_id
    """,
    "vehicles": """
        SELECT vehicle_id, plate, vehicle_type, capacity_pallets,
               temp_capability, purchase_date, status
        FROM dbo.vehicles ORDER BY vehicle_id
    """,
    "shipments": """
        WITH ranked AS (
            SELECT s.*,
                   ROW_NUMBER() OVER (
                       PARTITION BY customer_id, status
                       ORDER BY CHECKSUM(shipment_id, 202614), shipment_id
                   ) AS sample_rank
            FROM dbo.shipments AS s
        )
        SELECT shipment_id, customer_id, origin_warehouse_id, destination_city,
               vehicle_id, driver_id, temp_zone, temp_min_c, temp_max_c,
               scheduled_pickup, actual_pickup, scheduled_delivery, actual_delivery,
               status, distance_km, pallets, revenue_qar, fuel_cost_qar
        FROM ranked
        WHERE status <> 'Delivered'
           OR (customer_id % 15 <> 0 AND sample_rank <= 15)
        ORDER BY shipment_id
    """,
    "invoices": """
        WITH ranked AS (
            SELECT shipment_id, customer_id, status,
                   ROW_NUMBER() OVER (
                       PARTITION BY customer_id, status
                       ORDER BY CHECKSUM(shipment_id, 202614), shipment_id
                   ) AS sample_rank
            FROM dbo.shipments
        ), sample_shipments AS (
            SELECT shipment_id FROM ranked
            WHERE status <> 'Delivered'
               OR (customer_id % 15 <> 0 AND sample_rank <= 15)
        )
        SELECT i.invoice_id, i.shipment_id, i.customer_id, i.invoice_date,
               i.due_date, i.amount_qar, i.paid_date
        FROM dbo.invoices AS i
        INNER JOIN sample_shipments AS s ON s.shipment_id = i.shipment_id
        ORDER BY i.invoice_id
    """,
    "maintenance": """
        SELECT m.maintenance_id, m.vehicle_id, m.service_date,
               m.cost_qar, m.service_type, m.downtime_hours
        FROM dbo.maintenance AS m ORDER BY m.maintenance_id
    """,
    "temp_readings": """
        WITH ranked AS (
            SELECT shipment_id, customer_id, status,
                   ROW_NUMBER() OVER (
                       PARTITION BY customer_id, status
                       ORDER BY CHECKSUM(shipment_id, 202614), shipment_id
                   ) AS sample_rank
            FROM dbo.shipments
        ), sample_shipments AS (
            SELECT shipment_id FROM ranked
            WHERE status <> 'Delivered'
               OR (customer_id % 15 <> 0 AND sample_rank <= 15)
        )
        SELECT r.reading_id, r.shipment_id, r.recorded_at, r.temp_c
        FROM dbo.temp_readings AS r
        INNER JOIN sample_shipments AS s ON s.shipment_id = r.shipment_id
        ORDER BY r.reading_id
    """,
}


def stable_unit(value: Any, salt: str) -> float:
    digest = hashlib.sha256(f"{salt}:{value}".encode("utf-8")).digest()
    return int.from_bytes(digest[:8], "big") / (2**64 - 1)


def mapped_ids(rows: list[dict[str, Any]], key: str) -> dict[Any, int]:
    values = {row[key] for row in rows if row[key] is not None}
    values = sorted(values, key=lambda value: hashlib.sha256(f"{key}:{value}".encode("utf-8")).digest())
    return {value: index + 1 for index, value in enumerate(values)}


def replace_categories(rows: list[dict[str, Any]], column: str, prefix: str) -> dict[str, str]:
    values = {str(row[column]) for row in rows if row[column] is not None}
    values = sorted(values, key=lambda value: hashlib.sha256(f"{column}:{value}".encode("utf-8")).digest())
    mapping = {value: f"{prefix} {index + 1:02d}" for index, value in enumerate(values)}
    for row in rows:
        if row[column] is not None:
            row[column] = mapping[str(row[column])]
    return mapping


def remap_foreign_key(rows: list[dict[str, Any]], column: str, mapping: dict[Any, int]) -> None:
    for row in rows:
        if row[column] is not None:
            row[column] = mapping[row[column]]


def remap_primary_key(rows: list[dict[str, Any]], column: str) -> dict[Any, int]:
    mapping = mapped_ids(rows, column)
    remap_foreign_key(rows, column, mapping)
    return mapping


def shift(value: Any, days: int) -> Any:
    if value is None:
        return None
    return value + timedelta(days=days)


def money(value: Any, scale: Decimal) -> Any:
    if value is None:
        return None
    return (Decimal(str(value)) * scale).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def transformed(rows: dict[str, list[dict[str, Any]]]) -> dict[str, list[dict[str, Any]]]:
    # Use copies so raw query results are never modified in place by later steps.
    data = {table: [dict(row) for row in records] for table, records in rows.items()}

    customer_ids = remap_primary_key(data["customers"], "customer_id")
    warehouse_ids = remap_primary_key(data["warehouses"], "warehouse_id")
    driver_ids = remap_primary_key(data["drivers"], "driver_id")
    vehicle_ids = remap_primary_key(data["vehicles"], "vehicle_id")
    shipment_ids = remap_primary_key(data["shipments"], "shipment_id")
    invoice_ids = remap_primary_key(data["invoices"], "invoice_id")
    maintenance_ids = remap_primary_key(data["maintenance"], "maintenance_id")
    reading_ids = remap_primary_key(data["temp_readings"], "reading_id")

    remap_foreign_key(data["drivers"], "home_warehouse_id", warehouse_ids)
    for column, mapping in (
        ("customer_id", customer_ids),
        ("origin_warehouse_id", warehouse_ids),
        ("vehicle_id", vehicle_ids),
        ("driver_id", driver_ids),
    ):
        remap_foreign_key(data["shipments"], column, mapping)
    remap_foreign_key(data["invoices"], "shipment_id", shipment_ids)
    remap_foreign_key(data["invoices"], "customer_id", customer_ids)
    remap_foreign_key(data["maintenance"], "vehicle_id", vehicle_ids)
    remap_foreign_key(data["temp_readings"], "shipment_id", shipment_ids)

    # Replace direct identifiers and recognizable geographic names.
    for table, column, prefix in (
        ("customers", "name", "Customer"),
        ("customers", "industry", "Sector"),
        ("warehouses", "name", "Cold Hub"),
        ("drivers", "full_name", "Driver"),
        ("vehicles", "plate", "SAMPLE-PLATE"),
    ):
        replace_categories(data[table], column, prefix)

    # Names and locations are assigned a stable synthetic label per unique value.
    for index, row in enumerate(data["customers"], 1):
        row["name"] = f"Customer {index:03d}"
    for index, row in enumerate(data["drivers"], 1):
        row["full_name"] = f"Driver {index:03d}"
    for index, row in enumerate(data["warehouses"], 1):
        row["name"] = f"Cold Hub {index:02d}"
    for index, row in enumerate(data["vehicles"], 1):
        row["plate"] = f"SAMPLE-PLATE-{index:03d}"

    # Jitter category assignments separately within the region fields, so source
    # city names cannot be recovered from their labels.
    all_locations = {
        str(row[column])
        for table, column in (("customers", "city"), ("warehouses", "city"), ("shipments", "destination_city"))
        for row in data[table]
        if row[column] is not None
    }
    ordered_locations = sorted(
        all_locations,
        key=lambda value: hashlib.sha256(f"location:{value}".encode("utf-8")).digest(),
    )
    location_map = {value: f"Region {index + 1:02d}" for index, value in enumerate(ordered_locations)}
    for table, column in (("customers", "city"), ("warehouses", "city"), ("shipments", "destination_city")):
        for row in data[table]:
            if row[column] is not None:
                row[column] = location_map[str(row[column])]

    # Replace exact customer credit terms with plausible sample values.
    credit_bands = (15, 30, 45, 60)
    for row in data["customers"]:
        if row["credit_days"] is not None:
            row["credit_days"] = credit_bands[int(stable_unit(row["customer_id"], "credit-band") * len(credit_bands))]

    # Shift dates by entity to preserve intervals within each shipment while
    # removing the source calendar dates.
    shipment_shift: dict[int, int] = {}
    for row in data["shipments"]:
        original_id = next(source for source, target in shipment_ids.items() if target == row["shipment_id"])
        offset = DATE_SHIFT_DAYS + int(stable_unit(original_id, "shipment-date") * 61) - 30
        shipment_shift[row["shipment_id"]] = offset
        for column in ("scheduled_pickup", "actual_pickup", "scheduled_delivery", "actual_delivery"):
            row[column] = shift(row[column], offset)

    for row in data["invoices"]:
        offset = shipment_shift[row["shipment_id"]]
        for column in ("invoice_date", "due_date", "paid_date"):
            row[column] = shift(row[column], offset)
    for row in data["temp_readings"]:
        row["recorded_at"] = shift(row["recorded_at"], shipment_shift[row["shipment_id"]])
    for table, column, salt in (
        ("customers", "signup_date", "customer-date"),
        ("drivers", "hire_date", "driver-date"),
        ("vehicles", "purchase_date", "vehicle-date"),
        ("maintenance", "service_date", "maintenance-date"),
    ):
        for row in data[table]:
            entity = row.get("customer_id", row.get("driver_id", row.get("vehicle_id", row.get("maintenance_id"))))
            offset = DATE_SHIFT_DAYS + int(stable_unit(entity, salt) * 61) - 30
            row[column] = shift(row[column], offset)

    # Apply entity-specific, deterministic transformations to sensitive measures.
    customer_scale = {new_id: Decimal(str(0.82 + stable_unit(new_id, "customer-scale") * 0.36))
                      for new_id in range(1, len(data["customers"]) + 1)}
    for row in data["shipments"]:
        row["revenue_qar"] = money(row["revenue_qar"], customer_scale.get(row["customer_id"], Decimal("1")))
        fuel_scale = Decimal(str(0.82 + stable_unit(row["shipment_id"], "fuel-scale") * 0.36))
        row["fuel_cost_qar"] = money(row["fuel_cost_qar"], fuel_scale)
        if row["distance_km"] is not None:
            distance_scale = 0.85 + stable_unit(row["shipment_id"], "distance-scale") * 0.30
            row["distance_km"] = float(round(float(row["distance_km"]) * distance_scale / 5) * 5)
    for row in data["invoices"]:
        row["amount_qar"] = money(row["amount_qar"], customer_scale.get(row["customer_id"], Decimal("1")))
    for row in data["maintenance"]:
        scale = Decimal(str(0.82 + stable_unit(row["maintenance_id"], "maintenance-scale") * 0.36))
        row["cost_qar"] = money(row["cost_qar"], scale)
        if row["downtime_hours"] is not None:
            downtime_scale = 0.82 + stable_unit(row["maintenance_id"], "downtime-scale") * 0.36
            row["downtime_hours"] = round(float(row["downtime_hours"]) * downtime_scale, 1)
    for row in data["temp_readings"]:
        if row["temp_c"] is not None:
            adjustment = (stable_unit(row["reading_id"], "temperature-jitter") - 0.5) * 0.4
            row["temp_c"] = round(float(row["temp_c"]) + adjustment, 1)

    # Operational capacity values are binned to reduce disclosure of exact fleet
    # and hub specifications while preserving useful ranges.
    for row in data["warehouses"]:
        if row["capacity_pallets"] is not None:
            row["capacity_pallets"] = max(1, int(round(row["capacity_pallets"] / 10) * 10))
    for row in data["vehicles"]:
        if row["capacity_pallets"] is not None:
            row["capacity_pallets"] = max(1, int(round(row["capacity_pallets"] / 5) * 5))

    return data


def csv_value(value: Any) -> Any:
    if isinstance(value, (datetime, date)):
        return value.isoformat(sep=" ") if isinstance(value, datetime) else value.isoformat()
    if isinstance(value, Decimal):
        return format(value, "f")
    if isinstance(value, float) and not math.isfinite(value):
        return ""
    return value


def sql_value(value: Any) -> str:
    if value is None:
        return "NULL"
    if isinstance(value, bool):
        return "1" if value else "0"
    if isinstance(value, (datetime, date)):
        return "'" + csv_value(value).replace("'", "''") + "'"
    if isinstance(value, str):
        return "N'" + value.replace("'", "''") + "'"
    if isinstance(value, Decimal):
        return format(value, "f")
    return str(value)


def write_csvs(data: dict[str, list[dict[str, Any]]]) -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    for table, rows in data.items():
        path = OUTPUT_DIR / f"{table}.csv"
        columns = list(rows[0].keys()) if rows else []
        with path.open("w", newline="", encoding="utf-8-sig") as handle:
            writer = csv.DictWriter(handle, fieldnames=columns)
            writer.writeheader()
            writer.writerows({key: csv_value(value) for key, value in row.items()} for row in rows)


def write_seed_sql(data: dict[str, list[dict[str, Any]]]) -> None:
    lines = [
        "-- Transformed portfolio sample derived from local Gulfchill data.",
        "-- Run after sql/01_schema_ddl.sql in a fresh Gulfchill database.",
        "-- Names, identifiers, dates, locations, and selected measures were transformed.",
        "USE Gulfchill;\nGO",
        "SET NOCOUNT ON;\nSET XACT_ABORT ON;\nGO",
        "IF EXISTS (SELECT 1 FROM dbo.customers) OR EXISTS (SELECT 1 FROM dbo.shipments)",
        "    THROW 50001, 'Load the sample into an empty Gulfchill database.', 1;\nGO",
        "BEGIN TRY\n    BEGIN TRANSACTION;",
    ]
    for table, rows in data.items():
        if not rows:
            continue
        columns = list(rows[0].keys())
        lines.append(f"    INSERT INTO dbo.{table} ({', '.join(columns)}) VALUES")
        for start in range(0, len(rows), 500):
            batch = rows[start : start + 500]
            if start:
                lines.append(f"    INSERT INTO dbo.{table} ({', '.join(columns)}) VALUES")
            value_lines = []
            for row in batch:
                values = ", ".join(sql_value(row[column]) for column in columns)
                value_lines.append(f"        ({values})")
            lines.append(",\n".join(value_lines) + ";")
    lines.extend(["    COMMIT TRANSACTION;", "END TRY", "BEGIN CATCH", "    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;", "    THROW;", "END CATCH;\nGO"])
    (ROOT / "sql" / "00_load_portfolio_sample.sql").write_text("\n".join(lines), encoding="utf-8")


def read_table(cursor: pyodbc.Cursor, query: str) -> list[dict[str, Any]]:
    cursor.execute(query)
    columns = [column[0] for column in cursor.description]
    return [dict(zip(columns, row)) for row in cursor.fetchall()]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--server", default=r"localhost\SQLEXPRESS", help="SQL Server instance")
    parser.add_argument("--database", default="Gulfchill", help="Source database name")
    args = parser.parse_args()

    connection_string = (
        "DRIVER={ODBC Driver 18 for SQL Server};"
        f"SERVER={args.server};DATABASE={args.database};"
        "Trusted_Connection=yes;Encrypt=yes;TrustServerCertificate=yes;"
        "ApplicationIntent=ReadOnly;"
    )
    with pyodbc.connect(connection_string, autocommit=True) as connection:
        cursor = connection.cursor()
        raw = {table: read_table(cursor, query) for table, query in QUERIES.items()}

    sample = transformed(raw)
    write_csvs(sample)
    write_seed_sql(sample)
    print("Transformed sample exported. Raw source rows were not written to disk.")
    for table, records in sample.items():
        print(f"{table}: {len(records):,} rows")
    print(f"CSV files: {OUTPUT_DIR.relative_to(ROOT)}")
    print("SQL loader: sql/00_load_portfolio_sample.sql")


if __name__ == "__main__":
    main()
