# Gold Customer Shipment Audit

## Business request

Give the Commercial team a current list of shipments belonging to Gold-tier customers, with the highest-revenue shipments first.

## Pipeline flow

```mermaid
flowchart LR
    A["dbo.customers"] --> C["Select Gold customer IDs"]
    B["dbo.shipments"] --> D["Filter using IN subquery"]
    C --> D
    D --> G["Publish curated analytics view"]
    G --> E["Validate Gold-only rows and unique shipments"]
    E --> F["Revenue-sorted audit output"]
```

1. **Source:** Read customer tier and shipment details from `dbo.customers` and `dbo.shipments`.
2. **Transform:** Keep shipments whose `customer_id` is in the set of Gold customer IDs.
3. **Publish:** Create or update `analytics.vw_gold_customer_shipment_audit`. The view reflects current source data whenever it is queried; it does not store a historical snapshot.
4. **Validate and serve:** Check the Gold-only and unique-shipment output contract, report row counts, and return results ordered by revenue.

## Output contract

| Column | Source |
| --- | --- |
| `shipment_id` | `dbo.shipments` |
| `customer_id` | `dbo.shipments` |
| `destination_city` | `dbo.shipments` |
| `status` | `dbo.shipments` |
| `revenue_qar` | `dbo.shipments` |

## Run in SQL Server Management Studio

Connect to the SQL Server instance containing the `Gulfchill` database, then run these scripts in order:

1. `sql/01_create_audit_view.sql`
2. `sql/02_validate_audit.sql`
3. `sql/03_run_audit.sql`

The validation script raises an error if a non-Gold customer or duplicate shipment appears in the view. Otherwise, it returns the audit row count and distinct shipment count.

## Local data check

The source query was run against the local `Gulfchill` database and returned **2,960 rows**. This is a baseline for the current local dataset; the view and validation count will change if source data changes.
