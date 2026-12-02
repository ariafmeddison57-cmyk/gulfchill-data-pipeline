# Active Unbilled Shipment Audit

## Business request

The Logistics team wants the list of shipments that are not cancelled and do not yet have a matching invoice, so the dispatches can be reviewed by Finance.

## Pipeline flow

```mermaid
flowchart LR
    A["dbo.shipments"] --> C["Exclude Cancelled status"]
    B["dbo.invoices"] --> D["Correlated NOT EXISTS check"]
    C --> D
    D --> E["Publish analytics view"]
    E --> F["Validate active, unbilled, unique rows"]
    F --> G["Shipment audit output"]
```

1. **Source:** Read shipment status and identifiers from `dbo.shipments`, and invoice shipment IDs from `dbo.invoices`.
2. **Transform:** Keep non-cancelled shipments for which a correlated `NOT EXISTS` check finds no invoice.
3. **Publish:** Create or update `analytics.vw_active_unbilled_shipments`. The view reads current source data and does not store historical snapshots.
4. **Validate and serve:** Confirm that output rows are not cancelled, have no matching invoice, and have unique shipment IDs; then return the audit rows.

## Output contract

| Column | Source |
| --- | --- |
| `shipment_id` | `dbo.shipments` |
| `customer_id` | `dbo.shipments` |
| `status` | `dbo.shipments` |

## Run in SQL Server Management Studio

Connect to the SQL Server instance containing the `Gulfchill` database, then run these scripts in order:

1. `sql/01_create_audit_view.sql`
2. `sql/02_validate_audit.sql`
3. `sql/03_run_audit.sql`

The validation script raises an error if cancelled or invoiced shipments appear, or if shipment IDs repeat. Otherwise, it returns total and distinct shipment counts.

## Local data check

The query was run against the local `Gulfchill` database and returned **22 rows**, all with status `Scheduled`. This is a baseline for the current dataset; results change as shipments and invoices change.
