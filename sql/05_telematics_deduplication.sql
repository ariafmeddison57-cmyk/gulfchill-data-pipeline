-- ==============================================================================
-- GulfChill Logistics - Latest Shipment Temperature Reading Query
-- Author: Ariaf Meddison (@ariafmeddison57-cmyk)
-- Domain: Reefer Fleet Telemetry & IoT Sensor Ingestion
-- 
-- Objectives:
--   1. Isolate the single most recent temperature telemetry reading per shipment.
--   2. Use ROW_NUMBER() per shipment, ordered by timestamp and reading ID.
--   3. Return the latest available reading for each shipment.
-- ==============================================================================

USE Gulfchill;
GO

SELECT
    reading_id,
    shipment_id,
    recorded_at,
    temp_c
FROM (
    SELECT
        reading_id,
        shipment_id,
        recorded_at,
        temp_c,
        -- Sort DESC so rank 1 represents the latest available reading:
        ROW_NUMBER() OVER(
            PARTITION BY shipment_id 
            ORDER BY recorded_at DESC, reading_id DESC
        ) AS reading_version
    FROM dbo.temp_readings
) AS t
WHERE reading_version = 1
ORDER BY shipment_id;
GO
