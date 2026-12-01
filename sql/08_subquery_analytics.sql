-- ============================================================================
-- GulfChill Logistics - Subquery Analytics
-- Ticket 1: Dynamic Fuel Cost Anomaly Filter
-- Business request: find shipments whose fuel cost is above the current
-- fleet-wide average, ordered from highest cost to lowest.
-- ============================================================================

USE Gulfchill;
GO

SELECT
    shipment_id,
    customer_id,
    destination_city,
    distance_km,
    fuel_cost_qar
FROM dbo.shipments
WHERE fuel_cost_qar > (
    SELECT AVG(fuel_cost_qar)
    FROM dbo.shipments
)
ORDER BY fuel_cost_qar DESC;
GO
