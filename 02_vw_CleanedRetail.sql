-- =========================================================
-- 02_vw_CleanedRetail.sql
-- Cleaning layer: casts types safely (TRY_CAST) and filters
-- out cancelled invoices, non-numeric rows, and rows with no
-- CustomerID (can't be attributed to a customer for RFM).
-- =========================================================

USE online_retail;
GO

CREATE OR ALTER VIEW vw_CleanedRetail AS
SELECT
    InvoiceNo,
    StockCode,
    Description,
    TRY_CAST(Quantity AS FLOAT) AS Quantity,
    TRY_CAST(InvoiceDate AS DATETIME) AS InvoiceDate,
    TRY_CAST(UnitPrice AS FLOAT) AS UnitPrice,
    CustomerID,
    Country,
    TRY_CAST(Quantity AS FLOAT) * TRY_CAST(UnitPrice AS FLOAT) AS TotalPrice
FROM [dbo].[online_retail]
WHERE
    CustomerID IS NOT NULL
    AND InvoiceNo NOT LIKE 'C%'        -- exclude cancelled invoices
    AND ISNUMERIC(Quantity) = 1
    AND ISNUMERIC(UnitPrice) = 1;
GO

SELECT * FROM vw_CleanedRetail;
