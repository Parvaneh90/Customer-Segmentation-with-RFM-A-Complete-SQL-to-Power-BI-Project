-- =========================================================
-- 03_kpi_queries.sql
-- Core business KPI queries, run against vw_CleanedRetail.
-- =========================================================

-- 3.1 Monthly revenue trend — seasonal patterns / growth over time
SELECT
    FORMAT(InvoiceDate, 'yyyy-MM') AS YearMonth,
    SUM(TotalPrice) AS Revenue
FROM vw_CleanedRetail
GROUP BY FORMAT(InvoiceDate, 'yyyy-MM')
ORDER BY YearMonth;

-- 3.2 Best-selling products — which products generate the most revenue
SELECT TOP 10
    Description,
    ROUND(SUM(TotalPrice), 2) AS Revenue
FROM vw_CleanedRetail
GROUP BY Description
ORDER BY Revenue DESC;

-- 3.3 Time-of-day pattern — when do customers shop most
SELECT
    DATEPART(HOUR, InvoiceDate) AS HourOfDay,
    SUM(TotalPrice) AS Revenue
FROM vw_CleanedRetail
GROUP BY DATEPART(HOUR, InvoiceDate)
ORDER BY HourOfDay;

-- 3.4 Revenue by country
SELECT TOP 10
    Country,
    SUM(TotalPrice) AS Revenue
FROM vw_CleanedRetail
GROUP BY Country
ORDER BY Revenue DESC;
