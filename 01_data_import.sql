-- =========================================================
-- 01_data_import.sql
-- Data was imported via Python (pandas + SQLAlchemy) instead
-- of SSIS / Import Wizard, after repeated NULL / code-page /
-- Unicode conversion errors. See README.md, Section: Data
-- Import Challenges & Resolutions.
--
-- Python import script (kept here for reference):
-- =========================================================

/*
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
*/

-- pandas.DataFrame.to_sql() writes NaN -> NULL automatically,
-- and defaults every column to nullable when creating a new
-- table (if_exists="replace"), which avoids the NOT NULL
-- constraint issue SSIS kept hitting.
