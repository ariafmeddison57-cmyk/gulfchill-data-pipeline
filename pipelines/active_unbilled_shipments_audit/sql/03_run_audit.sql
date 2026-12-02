-- Active Unbilled Shipment Audit pipeline
-- Stage 3: return the validated audit rows.

USE Gulfchill;
GO

SELECT
    shipment_id,
    customer_id,
    status
FROM analytics.vw_active_unbilled_shipments
ORDER BY shipment_id;
GO
