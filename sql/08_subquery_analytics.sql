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

-- ============================================================================
-- Ticket 2: Gold Customer Shipment Audit
-- Business request: list shipments belonging to Gold-tier customers, ordered
-- from highest shipment revenue to lowest.
-- ============================================================================

SELECT
    shipment_id,
    customer_id,
    destination_city,
    status,
    revenue_qar
FROM dbo.shipments
WHERE customer_id IN (
    SELECT customer_id
    FROM dbo.customers
    WHERE contract_tier = 'Gold'
)
ORDER BY revenue_qar DESC;
GO

-- ============================================================================
-- Ticket 3: Active Unbilled Shipment Audit
-- Business request: list non-cancelled shipments with no matching invoice.
-- ============================================================================

SELECT
    shipment_id,
    customer_id,
    status
FROM dbo.shipments AS s
WHERE status <> N'Cancelled'
  AND NOT EXISTS (
      SELECT 1
      FROM dbo.invoices AS i
      WHERE i.shipment_id = s.shipment_id
  )
ORDER BY shipment_id;
GO

-- ============================================================================
-- Ticket 4: Customer Invoice Exposure
-- Business request: summarize invoice counts and amounts for every customer.
-- ============================================================================

SELECT
    c.customer_id,
    c.name,
    COALESCE(invoice_summary.invoice_count, 0) AS invoice_count,
    COALESCE(invoice_summary.total_invoice_amount, 0) AS total_invoice_amount
FROM dbo.customers AS c
LEFT JOIN (
    SELECT
        customer_id,
        COUNT(invoice_id) AS invoice_count,
        SUM(amount_qar) AS total_invoice_amount
    FROM dbo.invoices
    GROUP BY customer_id
) AS invoice_summary
    ON invoice_summary.customer_id = c.customer_id
ORDER BY total_invoice_amount DESC, c.customer_id ASC;
GO
