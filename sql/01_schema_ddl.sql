-- ============================================================================
-- GulfChill Logistics - Core Analytics Schema
-- Database Engine: Microsoft SQL Server
--
-- This portable schema covers the eight core tables used by the SQL modules.
-- Column names and types are aligned with the local Gulfchill source database.
-- IDs are supplied by the source/load process; they are not IDENTITY columns.
-- ============================================================================

USE Gulfchill;
GO

CREATE TABLE dbo.customers (
    customer_id INT NOT NULL PRIMARY KEY,
    name NVARCHAR(100) NULL,
    industry NVARCHAR(100) NULL,
    city NVARCHAR(100) NULL,
    contract_tier NVARCHAR(100) NULL,
    credit_days INT NULL,
    signup_date DATE NULL
);
GO

CREATE TABLE dbo.warehouses (
    warehouse_id INT NOT NULL PRIMARY KEY,
    name NVARCHAR(100) NULL,
    city NVARCHAR(100) NULL,
    capacity_pallets INT NULL
);
GO

CREATE TABLE dbo.drivers (
    driver_id INT NOT NULL PRIMARY KEY,
    full_name NVARCHAR(100) NULL,
    hire_date DATE NULL,
    home_warehouse_id INT NULL,
    CONSTRAINT FK_drivers_warehouses
        FOREIGN KEY (home_warehouse_id) REFERENCES dbo.warehouses(warehouse_id)
);
GO

CREATE TABLE dbo.vehicles (
    vehicle_id INT NOT NULL PRIMARY KEY,
    plate NVARCHAR(100) NULL,
    vehicle_type NVARCHAR(100) NULL,
    capacity_pallets INT NULL,
    temp_capability NVARCHAR(100) NULL,
    purchase_date DATE NULL,
    status NVARCHAR(100) NULL
);
GO

CREATE TABLE dbo.shipments (
    shipment_id INT NOT NULL PRIMARY KEY,
    customer_id INT NULL,
    origin_warehouse_id INT NULL,
    destination_city NVARCHAR(100) NULL,
    vehicle_id INT NULL,
    driver_id INT NULL,
    temp_zone NVARCHAR(100) NULL,
    temp_min_c FLOAT NULL,
    temp_max_c FLOAT NULL,
    scheduled_pickup DATETIME2 NULL,
    actual_pickup DATETIME2 NULL,
    scheduled_delivery DATETIME2 NULL,
    actual_delivery DATETIME2 NULL,
    status NVARCHAR(100) NULL,
    distance_km FLOAT NULL,
    pallets INT NULL,
    revenue_qar DECIMAL(12,2) NULL,
    fuel_cost_qar DECIMAL(12,2) NULL,
    CONSTRAINT FK_shipments_customers
        FOREIGN KEY (customer_id) REFERENCES dbo.customers(customer_id),
    CONSTRAINT FK_shipments_warehouses
        FOREIGN KEY (origin_warehouse_id) REFERENCES dbo.warehouses(warehouse_id),
    CONSTRAINT FK_shipments_vehicles
        FOREIGN KEY (vehicle_id) REFERENCES dbo.vehicles(vehicle_id),
    CONSTRAINT FK_shipments_drivers
        FOREIGN KEY (driver_id) REFERENCES dbo.drivers(driver_id)
);
GO

CREATE TABLE dbo.invoices (
    invoice_id INT NOT NULL PRIMARY KEY,
    shipment_id INT NULL,
    customer_id INT NULL,
    invoice_date DATE NULL,
    due_date DATE NULL,
    amount_qar DECIMAL(12,2) NULL,
    paid_date DATE NULL,
    CONSTRAINT FK_invoices_shipments
        FOREIGN KEY (shipment_id) REFERENCES dbo.shipments(shipment_id),
    CONSTRAINT FK_invoices_customers
        FOREIGN KEY (customer_id) REFERENCES dbo.customers(customer_id)
);
GO

CREATE TABLE dbo.maintenance (
    maintenance_id INT NOT NULL PRIMARY KEY,
    vehicle_id INT NULL,
    service_date DATE NULL,
    service_type NVARCHAR(100) NULL,
    cost_qar DECIMAL(12,2) NULL,
    downtime_hours FLOAT NULL,
    CONSTRAINT FK_maintenance_vehicles
        FOREIGN KEY (vehicle_id) REFERENCES dbo.vehicles(vehicle_id)
);
GO

CREATE TABLE dbo.temp_readings (
    reading_id INT NOT NULL PRIMARY KEY,
    shipment_id INT NULL,
    recorded_at DATETIME2 NULL,
    temp_c FLOAT NULL,
    CONSTRAINT FK_temp_readings_shipments
        FOREIGN KEY (shipment_id) REFERENCES dbo.shipments(shipment_id)
);
GO
