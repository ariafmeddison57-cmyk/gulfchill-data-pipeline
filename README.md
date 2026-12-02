# GulfChill Logistics: Cold-Chain Data Analytics

[![Database](https://img.shields.io/badge/Database-SQL_Server_2019%2B-CC292B?logo=microsoft-sql-server&logoColor=white)](#)

Business-focused SQL Server analytics and reporting for GulfChill's cold-chain logistics operation. This repository contains a relational schema, operational analytics, a CSV profiling utility, and packaged reporting pipelines. The pipelines run manually in SQL Server; scheduled orchestration is not configured.

---

## 📌 Reporting Pipeline Projects

```mermaid
flowchart LR
    A["dbo.customers"] --> B["Gold customer IN filter"]
    S["dbo.shipments"] --> B
    B --> C["Gold audit view"]
    C --> D["Validate and report"]
    S2["dbo.shipments"] --> E["Exclude Cancelled"]
    E --> F["NOT EXISTS invoice check"]
    I["dbo.invoices"] --> F
    F --> G["Active unbilled audit view"]
    G --> H["Validate and report"]
```

The [Gold Customer Shipment Audit](pipelines/gold_customer_shipment_audit/README.md) and [Active Unbilled Shipment Audit](pipelines/active_unbilled_shipments_audit/README.md) each publish a current reporting view, validate its output, and provide a report query. They run manually in SQL Server Management Studio.

---

## 🏢 Business Context & Core Engineering Challenges

In cold-chain refrigerated logistics, operations face strict operational and compliance boundaries:
1. **Perishable Cargo Integrity:** Temperature excursions outside strict thresholds (`DEEP_FREEZE`: -18°C, `CHILLED`: 2°C to 8°C) ruin goods and breach SLAs.
2. **On-Time Delivery Compliance:** Dynamic lead-time tracking between scheduled and actual delivery stamps.
3. **Working Capital & Delayed Receivables:** Hundreds of active commercial accounts where delayed customer payments risk operational liquidity.

The analytics address these business areas through SQL reports and packaged customer revenue and unbilled shipment audit pipelines.

---

## 🗄️ Relational Schema Design

The warehouse is structured around operational facts and dimension entities:

| Entity Name | Entity Type | Role & Key Metrics |
| :--- | :--- | :--- |
| `dbo.customers` | Dimension | Commercial accounts, contract tiers (`Gold`, `Silver`, `Bronze`), credit terms |
| `dbo.warehouses` | Dimension | Cold storage distribution hubs, temperature zones, sqm capacity |
| `dbo.vehicles` | Dimension | Refrigerated fleet (Reefer vans & heavy trucks), maintenance lifecycle |
| `dbo.drivers` | Dimension | Certified operators, home distribution centers, hire tenure |
| `dbo.shipments` | Fact | 6,500+ freight dispatches, pickup/drop-off timestamps, distance, pallet volume, revenue, fuel costs |
| `dbo.invoices` | Fact | 6,300+ billing statements, credit due dates, and settlement timestamps |
| `dbo.temp_readings` | Fact (IoT) | 14,035 IoT sensor readings (`reading_id`, `shipment_id`, `recorded_at`, `temp_c`) across 6,370 shipments |
| `dbo.maintenance` | Fact | Fleet overhaul logs, repair costs, and odometer intervals |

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
Provides dynamic fuel-cost outlier analysis, Gold-customer shipment revenue analysis, and a correlated `NOT EXISTS` query for active shipments without invoices. The Gold-customer and active unbilled shipment audits are packaged under `pipelines/`.

---

## 📁 Repository Structure

```text
gulfchill-data-pipeline/
├── README.md                          # Business overview, analytics, and run instructions
├── .gitignore                         # Environment & data artifact exclusions
├── pipelines/
│   ├── gold_customer_shipment_audit/  # Gold customer revenue reporting pipeline
│   │   ├── README.md
│   │   └── sql/
│   │       ├── 01_create_audit_view.sql
│   │       ├── 02_validate_audit.sql
│   │       └── 03_run_audit.sql
│   └── active_unbilled_shipments_audit/ # Active unbilled shipment reporting pipeline
│       ├── README.md
│       └── sql/
│           ├── 01_create_audit_view.sql
│           ├── 02_validate_audit.sql
│           └── 03_run_audit.sql
├── sql/
│   ├── 01_schema_ddl.sql             # Full DDL constraints, keys, and table definitions
│   ├── 02_ar_aging_pipeline.sql      # Invoice payment status and days-past-due query
│   ├── 03_window_functions.sql       # Advanced analytical ranking and aggregate window queries
│   ├── 04_system_reconciliation.sql  # Shipment-to-invoice reconciliation query
│   ├── 05_telematics_deduplication.sql # Latest shipment temperature reading query
│   ├── 06_incremental_staging_union.sql # Shipment status and lineage query
│   ├── 07_sla_thermal_breach_detection.sql # Shipment temperature change query
│   └── 08_subquery_analytics.sql        # Fuel-cost and customer revenue analytics
└── scripts/
    └── data_profiling.py             # Local CSV profiling utility
```

---

## 🚀 Setup & Execution

### Prerequisites
* Microsoft SQL Server (2019+ or SQL Express)
* SQL Server Management Studio (SSMS) or Azure Data Studio
* An existing `Gulfchill` database with the `dbo.customers`, `dbo.shipments`, and `dbo.invoices` source tables

The source dataset is local and is not included in this repository. The Gold audit pipeline expects those tables to already exist. The optional CSV profiler requires Python 3.10+ and `pandas`; provide the CSV path as a command-line argument.

### Local Deployment
1. **Clone the repository:**
   ```bash
   git clone https://github.com/ariafmeddison57-cmyk/gulfchill-data-pipeline.git
   cd gulfchill-data-pipeline
   ```

2. **Run a reporting pipeline:**
   Follow the README in either `pipelines/gold_customer_shipment_audit/` or `pipelines/active_unbilled_shipments_audit/` to publish, validate, and run the audit.

3. **Optionally inspect a CSV:**
   ```bash
   python scripts/data_profiling.py path/to/shipments.csv
   ```

---

## 👤 Author
**Ariaf Meddison**
* GitHub: [@ariafmeddison57-cmyk](https://github.com/ariafmeddison57-cmyk)
* Domain Focus: Data Engineering, Relational Data Modeling, T-SQL Analytics, ETL Pipelines
