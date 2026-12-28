-- ============================================================================
-- GulfChill Logistics - Customer Delivery and Finance Scorecard
-- Business owner: Finance and Commercial Operations
-- Grain: one row per customer
-- ============================================================================

USE Gulfchill;
GO

CREATE OR ALTER VIEW dbo.vw_customer_delivery_scorecard
AS
WITH DeliveredShipmentMetrics AS (
    SELECT
        customer_id,
        COUNT(*) AS delivered_shipment_count,
        SUM(CASE
                WHEN actual_delivery <= scheduled_delivery THEN 1
                ELSE 0
            END) AS on_time_delivery_count,
        SUM(revenue_qar) AS total_delivered_revenue_qar,
        MAX(CAST(actual_delivery AS DATE)) AS most_recent_delivery_date
    FROM dbo.shipments
    WHERE status = 'Delivered'
    GROUP BY customer_id
),
HighFuelDeliveredMetrics AS (
    SELECT
        customer_id,
        COUNT(*) AS delivered_shipments_above_avg_fuel
    FROM dbo.shipments
    WHERE status = 'Delivered'
      AND fuel_cost_qar > (
          SELECT AVG(fuel_cost_qar)
          FROM dbo.shipments
      )
    GROUP BY customer_id
),
InvoiceMetrics AS (
    SELECT
        customer_id,
        COUNT(*) AS invoice_count,
        SUM(amount_qar) AS total_invoiced_amount_qar,
        SUM(CASE
                WHEN paid_date IS NULL THEN amount_qar
                ELSE 0
            END) AS unpaid_invoice_amount_qar
    FROM dbo.invoices
    GROUP BY customer_id
),
CustomerBase AS (
    SELECT
        C.customer_id,
        C.name,
        C.contract_tier,
        COALESCE(D.delivered_shipment_count, 0) AS delivered_shipment_count,
        COALESCE(D.on_time_delivery_count, 0) AS on_time_delivery_count,
        CASE
            WHEN COALESCE(D.delivered_shipment_count, 0) = 0
                THEN CAST(0.00 AS DECIMAL(5,2))
            ELSE CAST(
                100.0 * D.on_time_delivery_count
                / NULLIF(D.delivered_shipment_count, 0)
                AS DECIMAL(5,2)
            )
        END AS on_time_delivery_pct,
        COALESCE(D.total_delivered_revenue_qar, 0) AS total_delivered_revenue_qar,
        D.most_recent_delivery_date,
        COALESCE(H.delivered_shipments_above_avg_fuel, 0)
            AS delivered_shipments_above_avg_fuel,
        COALESCE(I.invoice_count, 0) AS invoice_count,
        COALESCE(I.total_invoiced_amount_qar, 0) AS total_invoiced_amount_qar,
        COALESCE(I.unpaid_invoice_amount_qar, 0) AS unpaid_invoice_amount_qar
    FROM dbo.customers AS C
    LEFT JOIN DeliveredShipmentMetrics AS D
        ON C.customer_id = D.customer_id
    LEFT JOIN HighFuelDeliveredMetrics AS H
        ON C.customer_id = H.customer_id
    LEFT JOIN InvoiceMetrics AS I
        ON C.customer_id = I.customer_id
),
CustomerRevenueRanks AS (
    SELECT
        customer_id,
        RANK() OVER (ORDER BY total_delivered_revenue_qar DESC) AS revenue_rank
    FROM CustomerBase
    WHERE delivered_shipment_count > 0
)
SELECT
    B.customer_id,
    B.name,
    B.contract_tier,
    B.delivered_shipment_count,
    B.on_time_delivery_count,
    B.on_time_delivery_pct,
    B.total_delivered_revenue_qar,
    B.most_recent_delivery_date,
    B.invoice_count,
    B.total_invoiced_amount_qar,
    B.unpaid_invoice_amount_qar,
    B.delivered_shipments_above_avg_fuel,
    R.revenue_rank
FROM CustomerBase AS B
LEFT JOIN CustomerRevenueRanks AS R
    ON B.customer_id = R.customer_id;
GO

-- Consumer query: highest delivered revenue first, customers with no deliveries last.
SELECT
    customer_id,
    name,
    contract_tier,
    delivered_shipment_count,
    on_time_delivery_count,
    on_time_delivery_pct,
    total_delivered_revenue_qar,
    most_recent_delivery_date,
    invoice_count,
    total_invoiced_amount_qar,
    unpaid_invoice_amount_qar,
    delivered_shipments_above_avg_fuel,
    revenue_rank
FROM dbo.vw_customer_delivery_scorecard
ORDER BY
    CASE WHEN delivered_shipment_count = 0 THEN 1 ELSE 0 END,
    revenue_rank;
GO
