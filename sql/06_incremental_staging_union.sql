-- ==============================================================================
-- GulfChill Logistics - Shipment Status and Lineage Query
-- Author: Ariaf Meddison (@ariafmeddison57-cmyk)
-- Domain: Fleet Dispatch Staging & Source Lineage Tracking
-- 
-- Objectives:
--   1. Combine shipment status subsets from dbo.shipments using UNION ALL.
--   2. Add a query execution timestamp using GETDATE().
--   3. Apply a status-based label ('historical_record', 'livestream', 'Void').
-- ==============================================================================

USE Gulfchill;
GO

SELECT
    shipment_id,
    customer_id,
    scheduled_pickup,
    actual_pickup,
    status,
    Time_stamp,
    CASE
        WHEN status = 'Delivered' THEN 'historical_record'
        WHEN status = 'Scheduled' THEN 'livestream'
        WHEN status = 'Cancelled' THEN 'Void'
    END AS records_lineage
FROM (
    -- Scheduled Dispatches
    SELECT
        shipment_id,
        customer_id,
        scheduled_pickup,
        actual_pickup,
        status,
        GETDATE() AS Time_stamp
    FROM dbo.shipments
    WHERE status = 'Scheduled'

    UNION ALL

    -- Completed Deliveries
    SELECT
        shipment_id,
        customer_id,
        scheduled_pickup,
        actual_pickup,
        status,
        GETDATE() AS Time_stamp
    FROM dbo.shipments
    WHERE status = 'Delivered'

    UNION ALL

    -- Cancelled Orders
    SELECT
        shipment_id,
        customer_id,
        scheduled_pickup,
        actual_pickup,
        status,
        GETDATE() AS Time_stamp
    FROM dbo.shipments
    WHERE status = 'Cancelled'
) AS t
ORDER BY actual_pickup;
GO
