-- ============================================================================
-- GulfChill Logistics - Latest Shipment Snapshot by Vehicle
-- Business owner: Fleet Operations
-- Purpose: Return each vehicle with its most recently scheduled shipment.
-- ============================================================================

USE Gulfchill;
GO

WITH CTE_ShipmentRank AS (
    SELECT
        shipment_id,
        vehicle_id,
        destination_city,
        status,
        CAST(scheduled_delivery AS DATE) AS scheduled_delivery_date,
        ROW_NUMBER() OVER (
            PARTITION BY vehicle_id
            ORDER BY scheduled_delivery DESC, shipment_id DESC
        ) AS shipment_rank
    FROM dbo.shipments
)
SELECT
    V.vehicle_id,
    V.plate,
    S.shipment_id,
    S.destination_city,
    S.status,
    S.scheduled_delivery_date
FROM dbo.vehicles AS V
LEFT JOIN CTE_ShipmentRank AS S
    ON V.vehicle_id = S.vehicle_id
   AND S.shipment_rank = 1
ORDER BY V.plate;
GO
