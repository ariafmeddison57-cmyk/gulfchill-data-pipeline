-- Gold Customer Shipment Audit pipeline
-- Stage 2: serve the curated output in business-friendly order.

USE Gulfchill;
GO

SELECT
    shipment_id,
    customer_id,
    destination_city,
    status,
    revenue_qar
FROM analytics.vw_gold_customer_shipment_audit
ORDER BY revenue_qar DESC, shipment_id ASC;
GO
