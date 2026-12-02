-- Active Unbilled Shipment Audit pipeline
-- Stage 2: enforce the active and unbilled output contract.

USE Gulfchill;
GO

IF EXISTS (
    SELECT 1
    FROM analytics.vw_active_unbilled_shipments
    WHERE status = N'Cancelled'
)
    THROW 51011, 'Audit output contains a cancelled shipment.', 1;
GO

IF EXISTS (
    SELECT 1
    FROM analytics.vw_active_unbilled_shipments AS a
    WHERE EXISTS (
        SELECT 1
        FROM dbo.invoices AS i
        WHERE i.shipment_id = a.shipment_id
    )
)
    THROW 51012, 'Audit output contains a shipment with an invoice.', 1;
GO

IF EXISTS (
    SELECT shipment_id
    FROM analytics.vw_active_unbilled_shipments
    GROUP BY shipment_id
    HAVING COUNT(*) > 1
)
    THROW 51013, 'Audit output contains duplicate shipment IDs.', 1;
GO

SELECT
    COUNT(*) AS audit_row_count,
    COUNT(DISTINCT shipment_id) AS distinct_shipment_count
FROM analytics.vw_active_unbilled_shipments;
GO
