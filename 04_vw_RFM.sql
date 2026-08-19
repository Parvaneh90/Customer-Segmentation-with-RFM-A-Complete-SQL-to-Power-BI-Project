-- =========================================================
-- 04_vw_RFM.sql
-- Computes the raw Recency / Frequency / Monetary metrics
-- per customer.
-- Snapshot date 2011-12-09 = last transaction date in the
-- data set, so Recency is measured relative to that date.
-- =========================================================

CREATE OR ALTER VIEW vw_RFM AS
SELECT
    CustomerID,
    DATEDIFF(DAY, MAX(InvoiceDate), '2011-12-09') AS Recency,
    COUNT(DISTINCT InvoiceNo) AS Frequency,
    SUM(TotalPrice) AS Monetary
FROM vw_CleanedRetail
GROUP BY CustomerID;
GO

SELECT * FROM vw_RFM;
