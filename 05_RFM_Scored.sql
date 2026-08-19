-- =========================================================
-- 05_RFM_Scored.sql
-- Quintile-scores each customer (1-5) per R/F/M dimension
-- using NTILE(5), then materializes the result into a
-- physical table (RFM_Scored) for Power BI to consume.
--
-- NTILE(n) OVER (ORDER BY x ASC) assigns tile 1 to the
-- smallest values of x and tile n to the largest.
--   - Recency:   lower is better  -> ORDER BY Recency DESC
--   - Frequency: higher is better -> ORDER BY Frequency ASC
--   - Monetary:  higher is better -> ORDER BY Monetary ASC
-- =========================================================

USE online_retail;
DROP TABLE IF EXISTS RFM_Scored;

WITH RankedRFM AS (
    SELECT
        CustomerID, Recency, Frequency, Monetary,
        NTILE(5) OVER (ORDER BY Recency   DESC) AS R_Score, -- lower Recency  = higher score
        NTILE(5) OVER (ORDER BY Frequency ASC)  AS F_Score, -- higher Frequency = higher score
        NTILE(5) OVER (ORDER BY Monetary  ASC)  AS M_Score  -- higher Monetary  = higher score
    FROM vw_RFM
)
SELECT
    CustomerID, Recency, Frequency, Monetary,
    R_Score, F_Score, M_Score,
    CAST(R_Score AS VARCHAR) + CAST(F_Score AS VARCHAR) + CAST(M_Score AS VARCHAR) AS RFM_Score
INTO RFM_Scored
FROM RankedRFM;

SELECT * FROM RFM_Scored;
