-- ==============================================================================
-- GulfChill Logistics - Shipment Temperature Change Classification Query
-- Author: Ariaf Meddison (@ariafmeddison57-cmyk)
-- Domain: Reefer Fleet Temperature Telemetry
-- 
-- Objectives:
--   1. Compare consecutive readings using LAG() and LEAD().
--   2. Partition by shipment_id to isolate each delivery journey.
--   3. Classify temperature changes >= +2.0C or <= -2.0C.
-- ==============================================================================

USE Gulfchill;
GO

SELECT 
    reading_id,
    shipment_id,
    recorded_at,
    temp_c,
    prev_temp,
    ROUND(temp_c - prev_temp, 2) AS temp_change,
    next_temp,
    CASE 
        WHEN temp_c - prev_temp >= 2.0 THEN 'THERMAL_SPIKE_BREACH'
        WHEN temp_c - prev_temp <= -2.0 THEN 'RAPID_COOLING'
        WHEN prev_temp IS NULL THEN 'TRIP_START'
        ELSE 'NORMAL'
    END AS compliance_status
FROM (
    SELECT
        reading_id,
        shipment_id,
        recorded_at,
        temp_c,
        -- Partition by shipment_id isolates each cargo journey:
        LAG(temp_c, 1) OVER(PARTITION BY shipment_id ORDER BY recorded_at, reading_id) AS prev_temp,
        LEAD(temp_c, 1) OVER(PARTITION BY shipment_id ORDER BY recorded_at, reading_id) AS next_temp
    FROM dbo.temp_readings
) AS t
ORDER BY shipment_id, recorded_at;
GO
