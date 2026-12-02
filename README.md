# GulfChill Logistics: Data Engineering Learning Portfolio

[![Database](https://img.shields.io/badge/Database-SQL_Server_2019%2B-CC292B?logo=microsoft-sql-server&logoColor=white)](#)

A hands-on SQL Server and Python learning portfolio built around GulfChill's cold-chain logistics data. It contains SQL learning modules and a runnable reporting pipeline project. The repository is a learning project; pipeline automation and production deployment are not yet implemented.

---

## 📌 Current Pipeline Project

```mermaid
flowchart LR
    A["dbo.customers"] --> C["Gold customer IN subquery"]
    B["dbo.shipments"] --> C
    C --> D["analytics.vw_gold_customer_shipment_audit"]
    D --> E["Output validation"]
    E --> F["Revenue-sorted audit report"]
```

The [Gold Customer Shipment Audit](pipelines/gold_customer_shipment_audit/README.md) is the first packaged pipeline project. It publishes a current reporting view, validates its output, and provides an ordered report query. It runs manually in SQL Server Management Studio.

---

## 🏢 Business Context & Core Engineering Challenges

In cold-chain refrigerated logistics, operations face strict operational and compliance boundaries:
1. **Perishable Cargo Integrity:** Temperature excursions outside strict thresholds (`DEEP_FREEZE`: -18°C, `CHILLED`: 2°C to 8°C) ruin goods and breach SLAs.
2. **On-Time Delivery Compliance:** Dynamic lead-time tracking between scheduled and actual delivery stamps.
3. **Working Capital & Delayed Receivables:** Hundreds of active commercial accounts where delayed customer payments risk operational liquidity.

The SQL learning modules explore queries for these business areas. The packaged Gold customer audit is the first end-to-end reporting pipeline in the repository.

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

## 📚 SQL Learning Modules

### 1. Accounts Receivable Aging Engine (`sql/02_ar_aging_pipeline.sql`)
Solves missing payment tracking via defensive NULL handling and multi-tier aging bucket classification:
* **Dynamic Effective Dates:** Utilizes `COALESCE(paid_date, CAST(GETDATE() AS DATE))` inside a high-efficiency derived table to evaluate active open debt without repeating calculations.
* **Lead-Time / Overdue Math:** Implements `DATEDIFF(DAY, due_date, realpaid_date)` to determine exact default durations.
* **Conditional Aging Logic:** Eliminates edge-case false positives by evaluating NULL states prior to overdue duration boundaries (`Still Unpaid`, `Paid Late`, `Paid Early`, `Paid On Time`).

### 2. Analytical Window Functions (`sql/03_window_functions.sql`)
Performs multi-partition fleet benchmarking and running metrics without table-locking `GROUP BY` operations:
* **Partitioned Ranking:** Compares `ROW_NUMBER()`, `RANK()`, `DENSE_RANK()`, and `NTILE(4)` to isolate high-value freight lanes and customer quartiles.
* **Top-N Partition Filtering:** Leverages Common Table Expressions (CTE) to extract the Top 3 shipments per customer.
* **Rolling Aggregations:** Computes cumulative customer revenue using frame clauses (`ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`) alongside partition means (`AVG() OVER()`) to evaluate freight margin variance.

### 3. CSV Data Profiler (`scripts/data_profiling.py`)
A small Python utility for inspecting a local CSV file:
* Prints column names and data types, numeric summary statistics, and null counts.
* Reports duplicate `shipment_id` values when that column is present.
* Reads a local file path configured in the script; it does not connect to SQL Server.

### 4. Cross-System Reconciliation Engine (`sql/04_system_reconciliation.sql`)
Two-way automated audit reconciling Transport Management System (TMS) dispatches against ERP financial billing:
* **Two-Way Skew Detection:** Leverages `FULL OUTER JOIN` to isolate unbilled deliveries (`MISSING_INVOICE`) and phantom billing records (`ORPHAN_INVOICE`).
* **Defensive Key Resolution:** Utilizes `COALESCE(s.shipment_id, i.shipment_id)` to preserve tracking references across orphaned records.
* **Audit State Attribution:** Segregates valid operational cancellations from unbilled pipeline backlog without false positive payment assumptions.

### 5. IoT Telematics Deduplication Engine (`sql/05_telematics_deduplication.sql`)
High-frequency sensor stream filter isolating the single latest telemetry ping per shipment:
* **Network Burst Deduplication:** Utilizes `ROW_NUMBER() OVER(PARTITION BY shipment_id ORDER BY recorded_at DESC)` to prioritize the latest valid telemetry record over stale historical pings.
* **Staging Filter Pattern:** Employs derived table filtering (`WHERE reading_version = 1`) to feed clean, deduplicated datasets into downstream dispatch dashboards.

### 6. Shipment Status Union Exercise (`sql/06_incremental_staging_union.sql`)
Combines Scheduled, Delivered, and Cancelled shipment rows using `UNION ALL`, then adds a query-time timestamp and a status-based lineage label. This is a SQL exercise over one source table, not a separate incremental ingestion process.

### 7. Cold-Chain SLA Thermal Breach Detection (`sql/07_sla_thermal_breach_detection.sql`)
Time-series event classification engine tracking consecutive sensor fluctuations for pharma/dairy regulatory compliance:
* **Time-Series Value Windows:** Implements `LAG()` and `LEAD()` partitioned strictly by `shipment_id` to evaluate temperature delta across consecutive pings without table self-joins.
* **SLA Shock Classification:** Identifies thermal spikes ($\ge +2.0^\circ\text{C}$), rapid chilling events ($\le -2.0^\circ\text{C}$), and trip origins (`TRIP_START`).

### 8. Subquery Practice (`sql/08_subquery_analytics.sql`)
Contains practice queries for a dynamic fleet fuel-cost audit and the Gold customer shipment audit. The Gold customer business request is packaged separately as a runnable project under `pipelines/gold_customer_shipment_audit/`.

---

## 📁 Repository Structure

```text
gulfchill-data-pipeline/
├── README.md                          # Project overview, learning modules, and run instructions
├── .gitignore                         # Environment & data artifact exclusions
├── pipelines/
│   └── gold_customer_shipment_audit/  # Runnable SQL reporting pipeline project
│       ├── README.md
│       └── sql/
│           ├── 01_create_audit_view.sql
│           ├── 02_validate_audit.sql
│           └── 03_run_audit.sql
├── sql/
│   ├── 01_schema_ddl.sql             # Full DDL constraints, keys, and table definitions
│   ├── 02_ar_aging_pipeline.sql      # Accounts receivable reconciliation & aging engine
│   ├── 03_window_functions.sql       # Advanced analytical ranking and aggregate window queries
│   ├── 04_system_reconciliation.sql  # TMS vs ERP reconciliation audit engine
│   ├── 05_telematics_deduplication.sql # IoT telematics deduplication pipeline
│   ├── 06_incremental_staging_union.sql # Incremental staging & lineage stacking engine
│   ├── 07_sla_thermal_breach_detection.sql # Automated SLA thermal breach detection
│   └── 08_subquery_analytics.sql        # Subquery-based business analytics tickets
└── scripts/
    └── data_profiling.py             # Python data quality audit and profiling suite
```

---

## 🚀 Setup & Execution

### Prerequisites
* Microsoft SQL Server (2019+ or SQL Express)
* SQL Server Management Studio (SSMS) or Azure Data Studio
* An existing `Gulfchill` database with the `dbo.customers` and `dbo.shipments` source tables

The source dataset is local and is not included in this repository. The Gold audit pipeline expects those tables to already exist. The optional CSV profiler requires Python 3.10+ and `pandas`; set its input path in the script before running it.

### Local Deployment
1. **Clone the repository:**
   ```bash
   git clone https://github.com/ariafmeddison57-cmyk/gulfchill-data-pipeline.git
   cd gulfchill-data-pipeline
   ```

2. **Run the Gold customer audit pipeline:**
   Follow `pipelines/gold_customer_shipment_audit/README.md` to publish, validate, and run the audit.

3. **Optionally inspect a CSV:**
   ```bash
   python scripts/data_profiling.py
   ```

---

## 👤 Author
**Ariaf Meddison**
* GitHub: [@ariafmeddison57-cmyk](https://github.com/ariafmeddison57-cmyk)
* Domain Focus: Data Engineering, Relational Data Modeling, T-SQL Analytics, ETL Pipelines
