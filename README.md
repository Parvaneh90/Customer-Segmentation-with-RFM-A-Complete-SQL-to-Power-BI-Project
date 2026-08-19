# Customer Segmentation with RFM | Complete SQL to Power BI Project

An end-to-end analytics pipeline for an online retail business: raw transactional
data → SQL Server cleaning & analysis → RFM (Recency, Frequency, Monetary)
customer segmentation → an interactive Power BI dashboard.

## Table of Contents

- [Project Overview](#project-overview)
- [Dataset](#dataset)
- [Tools & Technologies](#tools--technologies)
- [Data Pipeline](#data-pipeline)
- [Data Import: Challenges & Resolutions](#data-import-challenges--resolutions)
- [Data Cleaning: vw_CleanedRetail](#data-cleaning-vw_cleanedretail)
- [Exploratory / KPI Queries](#exploratory--kpi-queries)
- [RFM Analysis](#rfm-analysis)
- [Power BI Dashboard](#power-bi-dashboard)
- [Key Insights](#key-insights)
- [Lessons Learned](#lessons-learned)
- [Repository Structure](#repository-structure)
- [Conclusion](#conclusion)

## Project Overview

This project builds a complete, end-to-end analytics pipeline for an online
retail business: from raw transactional data, through data cleaning and
exploratory analysis in SQL Server, to customer segmentation using the RFM
(Recency, Frequency, Monetary) framework, and finally an interactive Power BI
dashboard for business reporting.

The objective was twofold: (1) answer core business questions about sales
performance — revenue by country, seasonal trends, best-selling products, and
peak shopping hours — and (2) segment the customer base into actionable groups
(e.g. Champions, At Risk, Lost Customers) so that marketing and retention
efforts can be targeted rather than generic.

## Dataset

- **Source:** [UCI Machine Learning Repository — "Online Retail" Data Set](https://archive.ics.uci.edu/dataset/352/online+retail) (University of California, Irvine)
- **Period covered:** 01/12/2010 to 09/12/2011

A transactional data set containing all transactions for a UK-based and
registered non-store online retailer. The company mainly sells unique
all-occasion gifts, and many of its customers are wholesalers.

### Key columns

| Column | Description |
|---|---|
| `InvoiceNo` | Invoice number. Invoices starting with `C` indicate a cancellation. |
| `StockCode` | Product (item) code. |
| `Description` | Product name. |
| `Quantity` | Quantity of each product per transaction. |
| `InvoiceDate` | Date and time of the transaction. |
| `UnitPrice` | Product price per unit. |
| `CustomerID` | Unique customer identifier. |
| `Country` | Country of the customer. |

## Tools & Technologies

- **SQL Server / SSMS** — data storage, cleaning, and analytical queries
- **Python** (pandas, SQLAlchemy, pyodbc) — data import and cleaning
- **Jupyter Notebook** (Anaconda) — interactive data exploration
- **SQL Server Integration Services (SSIS)** — initially attempted for import (see below)
- **Power BI Desktop + DAX** — dashboarding, RFM scoring, customer segmentation logic

## Data Pipeline

```
Raw CSV (Online Retail.csv)
        │  Python (pandas + SQLAlchemy)
        ▼
SQL Server table: dbo.online_retail
        │  SQL View (cleaning + casting)
        ▼
vw_CleanedRetail
        │  SQL View (RFM aggregation) + NTILE scoring
        ▼
vw_RFM  →  RFM_Scored (physical table)
        │
        ▼
Power BI Dashboard (Sales KPIs + RFM Segmentation)
```

## Data Import: Challenges & Resolutions

The import stage surfaced most of the project's real engineering challenges.
Documented here in the order they were encountered.

| Issue | Root Cause | Resolution |
|---|---|---|
| SQL Server Import Wizard failed with *"Column 'Description' does not allow DBNull.Value"* | The wizard auto-created destination columns as `NOT NULL` by default, but the source CSV contains blank cells (e.g. missing product descriptions, missing `CustomerID` for guest orders). | Enabled "Allow Nulls" for the affected columns in the Modify Columns step; same fix was needed again for `CustomerID` once `Description` was resolved. |
| SSIS OLE DB Destination silently created an extra table named "OLE DB Destination" | The destination component was left on "Create new table" without selecting the actual target table, so SSIS used its own default component name as the table name. | Dropped the stray table and re-pointed the destination component at the correct, pre-existing table. |
| SSIS validation error: *"cannot be processed because more than one code page (1252 and 1256) are specified for it"* | The Windows regional/locale settings (non-English) caused the Flat File Source to default to code page 1256, while the destination table used 1252 (Latin/English). | Explicitly set the Flat File Connection Manager's code page to 1252, and rebuilt the OLE DB Destination component to clear cached column metadata. |
| SSIS validation error: *"cannot convert between unicode and non-unicode string data types"* | Flat file source columns were read as non-Unicode strings (`DT_STR`) while the SQL Server destination columns were Unicode (`NVARCHAR`). | Inserted a Data Conversion transformation to explicitly cast text columns to Unicode string (`DT_WSTR`) and numeric columns to their correct types before the destination component. |
| Repeated SSIS friction across multiple fixes | Each fix (nulls, code page, data types) uncovered the next mismatch — a symptom of building the destination table before finalizing source data types. | Switched the import method entirely to Python for reliability and transparency. |

### Final import method: Python + pandas + SQLAlchemy

Given the recurring SSIS friction, the CSV was instead loaded with pandas and
written to SQL Server through a SQLAlchemy engine. This handled null values
and text encoding automatically, with far less manual configuration
(script: [`sql/01_data_import.sql`](sql/01_data_import.sql)):

```python
import pandas as pd
from sqlalchemy import create_engine

df = pd.read_csv(
    r"Online Retail.csv",
    encoding="ISO-8859-1"   # source file is not UTF-8
)

engine = create_engine(
    "mssql+pyodbc://SERVER/online_retail?"
    "driver=ODBC+Driver+17+for+SQL+Server&trusted_connection=yes"
)

df.to_sql("online_retail", engine, if_exists="replace", index=False)
```

Two properties of `pandas.DataFrame.to_sql()` made this reliable: (1) missing
CSV cells become `NaN`, which SQLAlchemy writes as SQL `NULL` automatically,
and (2) when creating a new table (`if_exists="replace"`), pandas defaults
every column to nullable — avoiding the `NOT NULL` constraint issue entirely,
without any manual configuration.

## Data Cleaning: vw_CleanedRetail

A SQL **View** — rather than a physical table — holds the cleaned,
analysis-ready data. A View was chosen over a table for three reasons: it
does not duplicate storage, it always reflects the latest state of the
underlying raw table, and it leaves the raw data completely untouched for
auditing or reprocessing.

Full script: [`sql/02_vw_CleanedRetail.sql`](sql/02_vw_CleanedRetail.sql)

```sql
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
```

`TRY_CAST` is used instead of `CAST` throughout: if a value cannot be
converted, it returns `NULL` instead of failing the entire query — a
safeguard against the inconsistent formatting typical of this raw export.

The view applies four cleaning rules: discards rows with no `CustomerID`
(anonymous/guest orders can't be attributed to a customer for segmentation),
excludes cancelled orders (`InvoiceNo` beginning with `C`), keeps only rows
with numeric `Quantity` and `UnitPrice`, and derives a `TotalPrice` column
(`Quantity × UnitPrice`) used throughout the rest of the analysis.

## Exploratory / KPI Queries

Three business questions were answered directly against `vw_CleanedRetail`
to establish baseline sales KPIs before moving to customer-level analysis.
Full scripts: [`sql/03_kpi_queries.sql`](sql/03_kpi_queries.sql)

**Monthly revenue trend** — are there seasonal patterns or growth over time?
```sql
SELECT
    FORMAT(InvoiceDate, 'yyyy-MM') AS YearMonth,
    SUM(TotalPrice) AS Revenue
FROM vw_CleanedRetail
GROUP BY FORMAT(InvoiceDate, 'yyyy-MM')
ORDER BY YearMonth;
```

**Best-selling products** — which products generate the most revenue?
```sql
SELECT TOP 10
    Description,
    ROUND(SUM(TotalPrice), 2) AS Revenue
FROM vw_CleanedRetail
GROUP BY Description
ORDER BY Revenue DESC;
```

**Time-of-day pattern** — when do customers shop most?
```sql
SELECT
    DATEPART(HOUR, InvoiceDate) AS HourOfDay,
    SUM(TotalPrice) AS Revenue
FROM vw_CleanedRetail
GROUP BY DATEPART(HOUR, InvoiceDate)
ORDER BY HourOfDay;
```

## RFM Analysis

### Concept

RFM is a customer-value segmentation technique built on three dimensions
computed per customer:

- **Recency (R)** — days since the customer's last purchase. Lower is better.
- **Frequency (F)** — number of distinct invoices (purchases). Higher is better.
- **Monetary (M)** — total amount spent. Higher is better.

### vw_RFM — computing the raw metrics

Full script: [`sql/04_vw_RFM.sql`](sql/04_vw_RFM.sql)

```sql
CREATE OR ALTER VIEW vw_RFM AS
SELECT
    CustomerID,
    DATEDIFF(DAY, MAX(InvoiceDate), '2011-12-09') AS Recency,
    COUNT(DISTINCT InvoiceNo) AS Frequency,
    SUM(TotalPrice) AS Monetary
FROM vw_CleanedRetail
GROUP BY CustomerID;
```

The snapshot date `2011-12-09` corresponds to the last transaction date in
the data set, so Recency is always measured relative to "today" as far as
this data goes.

### RFM_Scored — quintile scoring with NTILE

Each customer is ranked into 5 equal-sized groups (quintiles) per dimension
using the `NTILE(5)` window function, then given a composite RFM score string
(e.g. `"555"` = best possible customer). Full script:
[`sql/05_RFM_Scored.sql`](sql/05_RFM_Scored.sql)

```sql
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
```

A key subtlety: `NTILE(n) OVER (ORDER BY x ASC)` assigns the lowest tile (1)
to the smallest values of `x`, and the highest tile (n) to the largest.
Since a **low** Recency is desirable, Recency is ordered `DESC` (so the
worst — largest — values get tile 1). Since **high** Frequency and Monetary
are desirable, they are ordered `ASC` (so the smallest values get tile 1,
and the largest get tile 5).

### Customer segments (Power BI, DAX)

The raw R/F/M scores are translated into named, business-readable segments
with a DAX **calculated column** on the `RFM_Scored` table. Full formula:
[`dax/CustomerSegment.dax`](dax/CustomerSegment.dax)

```dax
CustomerSegment =
VAR R = RFM_Scored[R_Score]
VAR F = RFM_Scored[F_Score]
VAR M = RFM_Scored[M_Score]
RETURN
SWITCH(
    TRUE(),
    R >= 4 && F >= 4 && M >= 4, "Champions",
    R >= 4 && F >= 3,           "Loyal Customers",
    R >= 4 && F <= 2,           "New Customers",
    R <= 2 && F >= 4 && M >= 4, "At Risk",
    R <= 2 && F <= 2 && M <= 2, "Lost Customers",
    R >= 3 && F >= 3 && M >= 3, "Potential Loyalists",
    R <= 2 && F >= 3,           "Need Attention",
    M >= 4 && F <= 2,           "Big Spenders (Rare)",
    "Others"
)
```

> **Note:** this must be a **Calculated Column**, not a Measure — a Measure
> has no row context, so referencing `RFM_Scored[R_Score]` directly throws
> *"A single value for column 'R_Score' cannot be determined."*

This rule set was iterated: an early version covered only five broad
segments and left roughly 38% of customers unclassified as "Others." Adding
three intermediate rules (Potential Loyalists, Need Attention, Big Spenders)
reduced the unclassified group substantially and gave a much more actionable
segmentation.

## Power BI Dashboard

### Structure

The dashboard is built on a single unified fact source, `vw_CleanedRetail`,
with all visuals (revenue by country, revenue by month, revenue by hour of
day, top products) computed directly in Power BI rather than pre-aggregated
in separate SQL queries. This is necessary for cross-filtering: visuals
built from independent, pre-aggregated tables cannot share a slicer, since
there is no common key linking them.

### Data model

A relationship was established between `vw_CleanedRetail` (many side, one
row per transaction line) and `RFM_Scored` (one side, one row per customer)
on `CustomerID`, cardinality Many-to-One. The **cross-filter direction was
set to Both**, so that filtering the transactional table (by Country or
InvoiceDate) also filters the customer-segment visual — Power BI's default
single-direction filtering only propagates from the "one" side to the "many"
side, the opposite of what a transaction-level slicer needs.

### Visuals

- KPI card — Total Revenue
- Bar chart — Revenue by Country
- Bar chart — Revenue by Hour of Day
- Line chart — Revenue by Month
- Bar chart — Top-selling products by revenue
- Pie chart — Customer count by RFM segment (Champions, Loyal, At Risk, Lost, etc.)
- Slicers — Country and InvoiceDate (date range), scoped to the whole page via the shared data model

### Design notes

Colors were standardized across the single-series bar and line charts (a
consistent navy/orange scheme) rather than assigning an arbitrary color per
visual, so the report reads as one system instead of several disconnected
charts. The RFM segment pie chart, which genuinely encodes eight distinct
categories, keeps a fixed, distinguishable color per segment.

## Key Insights

- The United Kingdom accounts for the large majority of total revenue
  (~£7.3M of ~£8.91M, roughly 82%), consistent with the business being a
  UK-registered retailer; the next largest markets (Netherlands, EIRE,
  Germany, France) are far smaller by comparison.
- Purchase volume is concentrated in the late morning to early afternoon,
  peaking around midday — useful for scheduling promotions, customer support
  staffing, or flash sales.
- Revenue shows a clear seasonal build-up toward Q4 (October–November),
  consistent with pre-holiday purchasing, before a partial-month drop at the
  end of the observed period.
- Best-selling products by revenue include "PAPER CRAFT, LITTLE BIRDIE,"
  "REGENCY CAKESTAND 3 TIER," and "WHITE HANGING HEART T-LIGHT HOLDER" —
  decorative and gift-oriented items, matching the company's stated focus on
  all-occasion gifts.
- RFM segmentation shows roughly 23% of customers are Champions (the most
  valuable, most recent, most frequent buyers) while a comparable share
  (~18%) are Lost Customers — indicating both a strong core customer base
  and a meaningful retention opportunity.
- A visible "Need Attention" and "At Risk" segment suggests a concrete,
  prioritized action: targeted win-back campaigns (discount codes,
  personalized outreach) for customers who were previously frequent or
  high-spending but have not purchased recently.

## Lessons Learned

- Import tooling matters less than understanding the underlying constraint:
  every SSIS failure traced back to a mismatch between source data
  assumptions and destination schema (nullability, code page, or Unicode
  type) — the same root-cause reasoning applied regardless of which tool was
  used to fix it.
- A code-first approach (Python/pandas) can be faster and more transparent
  than a GUI-driven ETL tool for a one-off or learning-stage import, since
  every transformation is explicit and inspectable.
- SQL Views are the right default for reusable, always-current analytical
  layers; a physical table (`RFM_Scored`) is worth the trade-off only when a
  downstream tool (Power BI) benefits from a materialized, pre-scored
  result.
- A Power BI data model with disconnected tables looks fine visually but
  silently breaks cross-filtering; a single fact table plus explicit
  relationships (with the correct cross-filter direction) is required for
  slicers to work across every visual.
- `NTILE`'s ordering direction (`ASC` vs `DESC`) must be reasoned about per
  metric based on whether a higher or lower raw value is "better" — copying
  the same `ORDER BY` direction across all three RFM dimensions is a common
  and easy mistake.

## Repository Structure

```
.
├── README.md
├── sql/
│   ├── 01_data_import.sql        # Python/pandas/SQLAlchemy import (reference)
│   ├── 02_vw_CleanedRetail.sql   # data cleaning view
│   ├── 03_kpi_queries.sql        # revenue/trend/product/hour KPI queries
│   ├── 04_vw_RFM.sql             # raw R/F/M metrics per customer
│   └── 05_RFM_Scored.sql         # NTILE quintile scoring -> physical table
├── dax/
│   └── CustomerSegment.dax       # Power BI calculated column
└── docs/
    └── RFM_Project_Documentation.docx   # full technical write-up
```

## Conclusion

This project delivers a complete, reproducible pipeline from a raw public
dataset to a decision-ready dashboard: reliable data import, an auditable
SQL cleaning layer, business KPI queries, a full RFM customer segmentation
model, and an interactive, cross-filterable Power BI report. Beyond the
final artifact, the process surfaced and resolved a representative set of
real-world data engineering issues — null handling, encoding/locale
mismatches, Unicode type conversion, and Power BI relationship modeling —
that generalize well beyond this one dataset.

---

**Dataset credit:** Chen, D., Sain, S.L., and Guo, K. (2012). *Online
Retail.* UCI Machine Learning Repository.
