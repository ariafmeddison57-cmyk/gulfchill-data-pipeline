-- Gold Customer Shipment Audit pipeline
-- Stage 3: enforce the output contract and report the current row count.

USE Gulfchill;
GO

IF EXISTS (
    SELECT 1
    FROM analytics.vw_gold_customer_shipment_audit AS a
    WHERE NOT EXISTS (
        SELECT 1
        FROM dbo.customers AS c
        WHERE c.customer_id = a.customer_id
          AND c.contract_tier = N'Gold'
    )
)
    THROW 51001, 'Audit output contains a shipment for a non-Gold customer.', 1;
GO

IF EXISTS (
    SELECT shipment_id
    FROM analytics.vw_gold_customer_shipment_audit
    GROUP BY shipment_id
    HAVING COUNT(*) > 1
)
    THROW 51002, 'Audit output contains duplicate shipment IDs.', 1;
GO

SELECT
    COUNT(*) AS audit_row_count,
    COUNT(DISTINCT shipment_id) AS distinct_shipment_count
FROM analytics.vw_gold_customer_shipment_audit;
GO
