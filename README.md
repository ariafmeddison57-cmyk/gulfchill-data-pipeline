# GulfChill Logistics: Cold-Chain Data Analytics

[![Database](https://img.shields.io/badge/Database-SQL_Server_2019%2B-CC292B?logo=microsoft-sql-server&logoColor=white)](#)

Business-focused SQL Server analytics and reporting for GulfChill's cold-chain logistics operation. The repository includes the core relational schema, business-oriented SQL modules, a transformed portfolio dataset, and utilities for data profiling and sample export.

---

## 📌 Analytics Overview

```mermaid
flowchart LR
    A["Gulfchill source tables"] --> B["Business-oriented SQL modules"]
    B --> C["Financial, shipment, and telemetry analysis"]
    C --> D["Audit and reporting results"]
```

The SQL files are grouped by analytical topic under `sql/`. The subquery module covers fuel-cost analysis, Gold-customer shipments, invoice gaps, and customer invoice exposure.

---

## 🏢 Business Context & Core Engineering Challenges

In cold-chain refrigerated logistics, operations face strict operational and compliance boundaries:
1. **Perishable Cargo Integrity:** Temperature excursions outside strict thresholds (`DEEP_FREEZE`: -18°C, `CHILLED`: 2°C to 8°C) ruin goods and breach SLAs.
2. **On-Time Delivery Compliance:** Dynamic lead-time tracking between scheduled and actual delivery stamps.
3. **Working Capital & Delayed Receivables:** Customer accounts with credit terms where delayed payments can affect operational liquidity.

The SQL modules address these business areas through financial, shipment, and telemetry analysis.

---

## 🗄️ Relational Schema Design

The warehouse is structured around operational facts and dimension entities:

| Entity Name | Entity Type | Role & Key Metrics |
| :--- | :--- | :--- |
| `dbo.customers` | Dimension | Commercial accounts, contract tiers (`Gold`, `Silver`, `Bronze`), credit terms |
| `dbo.warehouses` | Dimension | Cold storage distribution hubs and pallet capacity |
| `dbo.vehicles` | Dimension | Refrigerated fleet (Reefer vans & heavy trucks), maintenance lifecycle |
| `dbo.drivers` | Dimension | Certified operators, home distribution centers, hire tenure |
| `dbo.shipments` | Fact | Freight dispatches, pickup/drop-off timestamps, distance, pallet volume, revenue, fuel costs |
| `dbo.invoices` | Fact | Billing statements, credit due dates, and settlement timestamps |
| `dbo.temp_readings` | Fact (IoT) | Sensor readings linked to shipments by `shipment_id` |
| `dbo.maintenance` | Fact | Fleet service records, repair costs, and downtime |

The portable schema and sample focus on these eight core tables. The local source database may include additional tables outside the current analytics modules.

## 📦 Portfolio Dataset

The checked-in files under `data/portfolio_sample/` are a **de-identified, transformed sample derived from the local GulfChill database**. They preserve the relationships and business categories used by the SQL modules while replacing direct identifiers and altering sensitive values.

The current sample contains 63 customers, 4 warehouses, 35 drivers, 28 vehicles, 1,098 shipments, 885 invoices, 296 maintenance records, and 1,944 temperature readings. It includes delivered, scheduled, and cancelled shipments; unpaid invoices; and shipments without invoices. Some customers have no delivered shipments in the sample, so the customer-level `LEFT JOIN` analyses can demonstrate that case.

For the sample, names and vehicle plates are replaced, location labels are generalized, IDs are remapped, and dates are shifted. Financial amounts, distances, temperature readings, maintenance downtime, capacity values, and credit terms are adjusted. It is a representative working sample, not a full copy of the source database; query row counts and rankings may differ from local source results.

`sql/00_load_portfolio_sample.sql` loads the sample into an empty `Gulfchill` database after the schema has been created. The CSV files are included for inspection and use with the Python profiler.

---

## 📊 SQL Analytics

### 1. Invoice Payment Status and Days Past Due (`sql/02_ar_aging_pipeline.sql`)
Classifies invoice payment timing and calculates the number of days between each due date and its payment date, or today's date for an unpaid invoice:
* Uses `COALESCE(paid_date, CAST(GETDATE() AS DATE))` as the effective payment date.
* Uses `DATEDIFF(DAY, due_date, realpaid_date)` to calculate days past due (negative values indicate early payment).
* Labels each row `Still Unpaid`, `Paid Late`, `Paid Early`, or `Paid On Time`. The query does not aggregate balances into day-range aging buckets.

### 2. Analytical Window Functions (`sql/03_window_functions.sql`)
Ranks shipment revenue and calculates per-customer running totals and averages:
* **Partitioned Ranking:** Compares `ROW_NUMBER()`, `RANK()`, and `DENSE_RANK()` within each customer, and assigns fleet-wide revenue quartiles with `NTILE(4)`.
* **Top-N Partition Filtering:** Leverages Common Table Expressions (CTE) to extract the Top 3 shipments per customer.
* **Rolling Aggregations:** Computes cumulative customer revenue using a frame clause and compares shipment revenue with the customer's average revenue. It does not calculate profit margin.

### 3. CSV Data Profiling (`scripts/data_profiling.py`)
A Python utility for inspecting a local CSV file:
* Prints column names and data types, numeric summary statistics, and null counts.
* Reports duplicate `shipment_id` values when that column is present.
* Accepts the CSV path as a command-line argument; it does not connect to SQL Server.

### 4. Shipment-to-Invoice Reconciliation (`sql/04_system_reconciliation.sql`)
Two-way audit query comparing shipment dispatches with invoice records:
* Uses `FULL OUTER JOIN` to find shipments without invoices and invoices without matching shipments.
* Uses `COALESCE(s.shipment_id, i.shipment_id)` to retain the shipment ID on either side of an unmatched row.
* Labels matched, missing-invoice, and orphan-invoice rows; canceled shipments without invoices receive a separate billing state. The query matches by shipment ID and does not reconcile invoice amounts.

### 5. Latest Shipment Temperature Reading (`sql/05_telematics_deduplication.sql`)
Uses `ROW_NUMBER()` partitioned by shipment and ordered by reading time, then reading ID to return one deterministic latest reading per shipment.

### 6. Shipment Status and Lineage Analysis (`sql/06_incremental_staging_union.sql`)
Combines Scheduled, Delivered, and Cancelled rows from `dbo.shipments` using `UNION ALL`, then adds a query-time timestamp and a label based on shipment status. It does not ingest separate source streams.

### 7. Shipment Temperature Change Analysis (`sql/07_sla_thermal_breach_detection.sql`)
Uses `LAG()` and `LEAD()` to compare consecutive sensor readings per shipment. It flags changes of at least +2°C or at most -2°C and identifies each shipment's first reading; these are change thresholds, not checks against the shipment's allowed temperature range.

### 8. Subquery Analytics (`sql/08_subquery_analytics.sql`)
Groups four business analyses in the order they were built:
* **Fuel Cost Outliers:** A scalar `WHERE` subquery recalculates the fleet's average fuel cost and returns shipments above it.
* **Gold Customer Shipments:** A `WHERE ... IN` subquery selects shipments belonging to Gold-tier customers, sorted by revenue.
* **Active Shipments Without Invoices:** A correlated `NOT EXISTS` subquery finds shipments with no invoice while excluding cancelled shipments.
* **Customer Invoice Exposure:** A pre-aggregated invoice subquery is `LEFT JOIN`ed to customers, preserving one row per customer and showing invoice counts and totals.

These queries run against the core schema and transformed portfolio sample. Results differ from the full local source database because the published dataset is a transformed subset.

### 9. Latest Shipment Snapshot by Vehicle (`sql/09_fleet_latest_shipment_snapshot.sql`)
Builds a current fleet view with each vehicle's most recent shipment:
* Uses `ROW_NUMBER()` per vehicle to select one shipment.
* Uses `shipment_id` as a tie-breaker so equal scheduled delivery dates return a deterministic row.
* Starts from `dbo.vehicles` and `LEFT JOIN`s the latest shipment, keeping vehicles with no shipment history.

### 10. Customer Delivery and Finance Scorecard (`sql/10_customer_delivery_scorecard.sql`)
Creates `dbo.vw_customer_delivery_scorecard`, a reusable one-row-per-customer report for Commercial and Finance:
* Aggregates delivered shipment performance and invoice balances separately before joining them to customers, preventing row multiplication.
* Calculates on-time delivery rate, latest actual delivery date, total delivered revenue, invoice totals, and unpaid invoice amount.
* Counts delivered shipments above the average fuel cost across all shipments.
* Ranks only customers with delivered shipments; customers without deliveries keep a `NULL` rank and date while their counts and amounts show zero.
* Includes a consumer query that sorts customers by revenue rank and places customers without deliveries last.

---

## 📁 Repository Structure

```text
gulfchill-data-pipeline/
├── README.md                          # Business overview, analytics, and run instructions
├── .gitignore                         # Environment & data artifact exclusions
├── sql/
│   ├── 00_load_portfolio_sample.sql  # Loads the transformed portfolio sample
│   ├── 01_schema_ddl.sql             # Full DDL constraints, keys, and table definitions
│   ├── 02_ar_aging_pipeline.sql      # Invoice payment status and days-past-due query
│   ├── 03_window_functions.sql       # Advanced analytical ranking and aggregate window queries
│   ├── 04_system_reconciliation.sql  # Shipment-to-invoice reconciliation query
│   ├── 05_telematics_deduplication.sql # Latest shipment temperature reading query
│   ├── 06_incremental_staging_union.sql # Shipment status and lineage query
│   ├── 07_sla_thermal_breach_detection.sql # Shipment temperature change query
│   ├── 08_subquery_analytics.sql        # Fuel-cost and customer revenue analytics
│   ├── 09_fleet_latest_shipment_snapshot.sql # Latest shipment per vehicle
│   └── 10_customer_delivery_scorecard.sql # Customer delivery and finance view
├── scripts/
│   ├── data_profiling.py             # Local CSV profiling utility
│   └── export_portfolio_sample.py    # Rebuilds the transformed sample from local Gulfchill
└── data/
    └── portfolio_sample/             # De-identified CSVs for the eight core tables
```

---

## 🚀 Setup & Execution

### Prerequisites
* Microsoft SQL Server (2019+ or SQL Express)
* SQL Server Management Studio (SSMS) or Azure Data Studio
* The optional CSV profiler requires Python 3.10+ and `pandas`; provide the CSV path as a command-line argument.
* Rebuilding the transformed sample requires `pyodbc`, Microsoft ODBC Driver 18 for SQL Server, and read access to a local `Gulfchill` database.

### Local Deployment
1. **Clone the repository:**
   ```bash
   git clone https://github.com/ariafmeddison57-cmyk/gulfchill-data-pipeline.git
   cd gulfchill-data-pipeline
   ```

2. **Create and load the sample database:**
   Create an empty database named `Gulfchill`, then execute `sql/01_schema_ddl.sql` followed by `sql/00_load_portfolio_sample.sql` in SSMS or Azure Data Studio.

3. **Run an SQL module:**
   Open an analytical query under `sql/` in SSMS or Azure Data Studio and execute it against the sample database.

4. **Optionally profile the shipment sample:**
   ```bash
   python scripts/data_profiling.py data/portfolio_sample/shipments.csv
   ```

5. **Rebuild the transformed sample from a local source database (Windows):**
   ```bash
   python -m pip install pyodbc
   python scripts/export_portfolio_sample.py --server "localhost\SQLEXPRESS" --database Gulfchill
   ```
   The exporter reads the local source and writes only the transformed CSV files and SQL loader; raw source rows are not written to disk.

---

## 👤 Author
**Ariaf Meddison**
* GitHub: [@ariafmeddison57-cmyk](https://github.com/ariafmeddison57-cmyk)
* Domain Focus: Data Engineering, Relational Data Modeling, T-SQL Analytics, ETL Pipelines
