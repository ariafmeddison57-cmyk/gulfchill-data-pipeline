-- Gold Customer Shipment Audit pipeline
-- Stage 1: publish a current, curated reporting dataset.

USE Gulfchill;
GO

IF SCHEMA_ID(N'analytics') IS NULL
    EXEC(N'CREATE SCHEMA analytics AUTHORIZATION dbo;');
GO

CREATE OR ALTER VIEW analytics.vw_gold_customer_shipment_audit
AS
    SELECT
        s.shipment_id,
        s.customer_id,
        s.destination_city,
        s.status,
        s.revenue_qar
    FROM dbo.shipments AS s
    WHERE s.customer_id IN (
        SELECT c.customer_id
        FROM dbo.customers AS c
        WHERE c.contract_tier = N'Gold'
    );
GO
