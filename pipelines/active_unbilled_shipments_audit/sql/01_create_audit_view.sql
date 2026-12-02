-- Active Unbilled Shipment Audit pipeline
-- Stage 1: publish shipments that have no invoice and are not cancelled.

USE Gulfchill;
GO

IF SCHEMA_ID(N'analytics') IS NULL
    EXEC(N'CREATE SCHEMA analytics AUTHORIZATION dbo;');
GO

CREATE OR ALTER VIEW analytics.vw_active_unbilled_shipments
AS
    SELECT
        s.shipment_id,
        s.customer_id,
        s.status
    FROM dbo.shipments AS s
    WHERE s.status <> N'Cancelled'
      AND NOT EXISTS (
          SELECT 1
          FROM dbo.invoices AS i
          WHERE i.shipment_id = s.shipment_id
      );
GO
