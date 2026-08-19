# Customer Segmentation with RFM | Complete SQL to Power BI Project

Hi! 👋 This is one of my first end-to-end data analytics projects. I built it
to practice going all the way from raw, messy data to a finished dashboard —
using SQL Server, Python, and Power BI. I'm still learning, so I tried to
write this README the way I wish someone had explained it to me: step by
step, in plain language, including the mistakes I made along the way.

## What is this project about?

I took a real (public) e-commerce dataset and tried to answer two simple
questions a business would actually care about:

1. **How is the store doing?** (revenue by country, busiest times, best
   products, etc.)
2. **Which customers matter most, and which ones are we losing?** (this is
   where RFM segmentation comes in)

## The Dataset

- **Source:** [UCI Machine Learning Repository — "Online Retail" Data Set](https://archive.ics.uci.edu/dataset/352/online+retail)
- **Time period:** December 2010 – December 2011
- It's transaction data from a real UK-based online gift shop.

| Column | What it means |
|---|---|
| `InvoiceNo` | Order number (if it starts with "C", the order was cancelled) |
| `StockCode` | Product code |
| `Description` | Product name |
| `Quantity` | How many units were bought |
| `InvoiceDate` | When the order happened |
| `UnitPrice` | Price per unit |
| `CustomerID` | Which customer made the order |
| `Country` | Customer's country |

## Tools I Used

- **SQL Server / SSMS** — storing and cleaning the data, writing queries
- **Python** (pandas, SQLAlchemy) — importing the data (more on why below)
- **Power BI** — building the dashboard and doing the segmentation logic (DAX)

## The Big Picture (Pipeline)

```
Raw CSV file
     │  (imported with Python)
     ▼
SQL Server table (dbo.online_retail)
     │  (cleaned with a SQL View)
     ▼
vw_CleanedRetail
     │  (grouped + scored per customer)
     ▼
vw_RFM  →  RFM_Scored (a saved table)
     │
     ▼
Power BI Dashboard
```

## Step 1: Getting the Data In (and my first big struggle 😅)

Honestly, this was the hardest part of the whole project — not because the
concept is hard, but because I ran into a wall of confusing error messages.

I first tried the built-in **SQL Server Import Wizard**, then tried **SSIS**
(a more advanced import tool). Here's what went wrong, one error at a time:

| What happened | Why it happened | How I fixed it |
|---|---|---|
| Error: *"Column 'Description' does not allow DBNull.Value"* | My CSV file had empty cells (like a missing product name), but the tool had set up the table to reject empty values. | I turned on "Allow Nulls" for those columns. |
| SSIS quietly created a random extra table I didn't want | I hadn't correctly pointed it to my actual target table. | Deleted the extra table, connected it properly. |
| Error about "code pages" (1252 vs 1256) | My computer's language settings didn't match the encoding the table expected — basically a "which alphabet/format" mismatch. | Manually set the correct code page. |
| Error: *"cannot convert between unicode and non-unicode"* | The text type in my file didn't match the text type in the destination table. | Added a step to convert the data types properly. |

After fixing one error, another one would show up right after — kind of
frustrating as a beginner! Eventually I realized: **the tool wasn't the
problem, the mismatch between my file and the table's rules was.**

### What actually worked: switching to Python

Instead of fighting with SSIS anymore, I imported the data using a short
Python script with `pandas` and `SQLAlchemy`. This turned out to be way
simpler:

```python
import pandas as pd
from sqlalchemy import create_engine

df = pd.read_csv(
    r"Online Retail.csv",
    encoding="ISO-8859-1"   # this file isn't UTF-8, so I had to specify this
)

engine = create_engine(
    "mssql+pyodbc://SERVER/online_retail?"
    "driver=ODBC+Driver+17+for+SQL+Server&trusted_connection=yes"
)

df.to_sql("online_retail", engine, if_exists="replace", index=False)
```

Why this worked better: pandas automatically turns empty cells into `NULL`,
and it automatically makes every column "allow empty values" when it
creates a new table. So the exact problem that broke SSIS just... didn't
happen with Python.

📄 Full script: [`sql/01_data_import.sql`](sql/01_data_import.sql)

## Step 2: Cleaning the Data with a SQL View

Once the raw data was in SQL Server, I didn't want to edit it directly —
so I created a **View** instead of a new table. A View is basically a saved
query that always shows fresh, cleaned-up data without duplicating storage.

📄 Full script: [`sql/02_vw_CleanedRetail.sql`](sql/02_vw_CleanedRetail.sql)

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
    AND InvoiceNo NOT LIKE 'C%'        -- skip cancelled orders
    AND ISNUMERIC(Quantity) = 1
    AND ISNUMERIC(UnitPrice) = 1;
```

A couple of things I learned here:
- `TRY_CAST` is safer than `CAST` — if it can't convert a value, it just
  returns `NULL` instead of crashing the whole query.
- I'm dropping rows with no `CustomerID` because I can't do
  customer-level analysis (like RFM) on a purchase with no customer
  attached to it.
- I'm dropping cancelled orders (`InvoiceNo` starting with "C") because
  they don't represent real revenue.

## Step 3: A Few Basic Business Questions

Before jumping into anything fancy, I asked some simple questions using
this cleaned view. Full queries: [`sql/03_kpi_queries.sql`](sql/03_kpi_queries.sql)

- **Which months make the most money?** (revenue trend over time)
- **What are the best-selling products?**
- **What time of day do people shop the most?**

These became the basic charts on my dashboard.

## Step 4: RFM Analysis (the main part of the project)

### What is RFM?

RFM is a simple way to score *every customer* based on three things:

- **Recency (R)** — how many days since they last bought something (lower = better)
- **Frequency (F)** — how many separate orders they've made (higher = better)
- **Monetary (M)** — how much money they've spent in total (higher = better)

### Step 4a — Calculating the raw numbers

📄 [`sql/04_vw_RFM.sql`](sql/04_vw_RFM.sql)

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

I used `2011-12-09` as "today" because that's the last date in the dataset.

### Step 4b — Turning numbers into scores (1 to 5)

Instead of comparing raw numbers, I split customers into 5 equal groups
(quintiles) per metric using `NTILE(5)`, then combined them into a 3-digit
score like `"555"` (best customer possible).

📄 [`sql/05_RFM_Scored.sql`](sql/05_RFM_Scored.sql)

```sql
WITH RankedRFM AS (
    SELECT
        CustomerID, Recency, Frequency, Monetary,
        NTILE(5) OVER (ORDER BY Recency   DESC) AS R_Score,
        NTILE(5) OVER (ORDER BY Frequency ASC)  AS F_Score,
        NTILE(5) OVER (ORDER BY Monetary  ASC)  AS M_Score
    FROM vw_RFM
)
SELECT
    CustomerID, Recency, Frequency, Monetary,
    R_Score, F_Score, M_Score,
    CAST(R_Score AS VARCHAR) + CAST(F_Score AS VARCHAR) + CAST(M_Score AS VARCHAR) AS RFM_Score
INTO RFM_Scored
FROM RankedRFM;
```

**The tricky part I got wrong at first:** `NTILE` gives the *smallest*
values a score of 1 and the *largest* values a score of 5. That's fine for
Frequency and Monetary (bigger = better, so `ASC` works). But for Recency,
a *smaller* number is actually better (fewer days = more recent!), so I had
to flip it and sort by `DESC` instead. Small detail, easy to mess up.

### Step 4c — Naming the segments in Power BI (DAX)

Raw scores like "435" aren't very readable, so I turned them into named
groups using a DAX **calculated column** in Power BI:

📄 [`dax/CustomerSegment.dax`](dax/CustomerSegment.dax)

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

> ⚠️ Beginner mistake I made: I first built this as a **Measure**, which gave
> me an error ("a single value cannot be determined"). It needs to be a
> **Calculated Column** instead, because it has to run separately for every
> row (every customer), not as one summarized value.

## Step 5: Building the Power BI Dashboard

### The data model (this took me a while to get right!)

At first, every chart was pulling from its own separate little table, and
my filters only affected one chart at a time — really confusing. I learned
that for slicers to control *every* chart at once, everything needs to be
connected through relationships back to one main table.

<p align="center">
  <img src="images/data_model.png" alt="Power BI data model showing relationships between vw_CleanedRetail and RFM_Scored" width="650">
</p>

The important detail: the relationship between `vw_CleanedRetail` and
`RFM_Scored` needed its **cross-filter direction set to "Both"** — otherwise
filtering by Country or Date wouldn't affect the customer segment chart.

### The final dashboard

<p align="center">
  <img src="images/dashboard.png" alt="Power BI dashboard: Online Retail Performance and RFM Customer segmentation" width="800">
</p>

What's on it:
- Total revenue (big number at top)
- Revenue by country / hour of day / month
- Top-selling products
- A pie chart showing what % of customers fall into each RFM segment
- Slicers for Country and Date range that filter *everything* on the page

## What I Found (Key Insights)

- The UK makes up about 82% of total revenue (~£7.3M of ~£8.91M) — makes
  sense since it's a UK-based store.
- Most shopping happens around midday (late morning to early afternoon).
- Sales pick up a lot in October–November, probably holiday shopping.
- Best sellers are mostly decorative/gift items, matching what the store sells.
- About 23% of customers are "Champions" (my best customers), but almost as
  many (18%) are "Lost Customers" — so there's a real opportunity to try to
  win some of them back.

## What I Learned Doing This

- The tool doesn't matter as much as understanding *why* something is
  failing. Every SSIS error I hit came down to the same idea: my data and
  the destination table disagreed about something (empty values, encoding,
  or data type).
- Writing the import in Python (instead of clicking through a GUI tool) let
  me actually see and understand every step, which helped me learn faster.
- A "looks connected" Power BI model isn't the same as an *actually*
  connected one — I had to fix the relationships before my filters worked
  properly everywhere.
- Small details matter — like which direction to sort `NTILE` in for each
  metric. Getting this backwards gave me technically-working but
  wrong results.

## Repository Structure

```
.
├── README.md
├── images/
│   ├── dashboard.png          # final Power BI dashboard
│   └── data_model.png         # Power BI relationships view
├── sql/
│   ├── 01_data_import.sql
│   ├── 02_vw_CleanedRetail.sql
│   ├── 03_kpi_queries.sql
│   ├── 04_vw_RFM.sql
│   └── 05_RFM_Scored.sql
├── dax/
│   └── CustomerSegment.dax
└── docs/
    └── RFM_Project_Documentation.docx   # full write-up
```

## Thanks for reading!

This was a great learning project for me — from fighting with SSIS errors,
to understanding RFM segmentation, to finally getting a dashboard where
every filter actually works. If you have suggestions or spot something I
could do better, I'd genuinely love the feedback since I'm still learning. 🙂

---

**Dataset credit:** Chen, D., Sain, S.L., and Guo, K. (2012). *Online
Retail.* UCI Machine Learning Repository.

**Dataset credit:** Chen, D., Sain, S.L., and Guo, K. (2012). *Online
Retail.* UCI Machine Learning Repository.
