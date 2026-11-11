# Implementation of function to load Zillow county single-family home value data (2021-2026)

import pandas as pd
from pathlib import Path
from course_db import connect

TEAM = "comet"
ZILLOW_CSV = Path("data/raw/Zillow/County_zhvi_uc_sfr_tier_0.33_0.67_sm_sa_month.csv")

# Read Zillow CSV into dataframe to convert to long format
# Need long format or table will crash every time a new month column is added to the CSV
print(f"Reading {ZILLOW_CSV.name}...")
df = pd.read_csv(ZILLOW_CSV)

id_vars = [
    'RegionID', 'SizeRank', 'RegionName', 'RegionType', 
    'StateName', 'State', 'Metro', 'StateCodeFIPS', 'MunicipalCodeFIPS'
]
date_cols = [c for c in df.columns if c not in id_vars]

# Construct 5-digit FIPS code (e.g., State 6 + Muni 37 -> '06037')
df['StateCodeFIPS'] = df['StateCodeFIPS'].fillna(0).astype(int).astype(str).str.zfill(2)
df['MunicipalCodeFIPS'] = df['MunicipalCodeFIPS'].fillna(0).astype(int).astype(str).str.zfill(3)
df['fips'] = df['StateCodeFIPS'] + df['MunicipalCodeFIPS']

# Convert wide date columns into long format
print("Unpivoting monthly price columns into long format...")
long_df = df.melt(
    id_vars=['RegionID', 'fips', 'RegionName', 'State', 'Metro', 'SizeRank'],
    value_vars=date_cols,
    var_name='obs_date',
    value_name='zhvi'
)

# filter data and drop missing prices
long_df = long_df.dropna(subset=['zhvi'])
long_df['obs_date'] = pd.to_datetime(long_df['obs_date']).dt.strftime('%Y-%m-%d')
long_df['zhvi'] = long_df['zhvi'].round(2)

# 5-year analysis window (2021-01-01 onwards)
long_df = long_df[long_df['obs_date'] >= '2021-01-01']

print(f"Prepared {len(long_df):,} rows for ingestion.")

# Truncate and load via COPY
with connect(team=TEAM) as conn:
    with conn.cursor() as cur:
        cur.execute("SET search_path TO comet, public;")
        cur.execute("TRUNCATE TABLE zillow_county_monthly;")

        copy_sql = """
            COPY zillow_county_monthly 
            (region_id, fips, region_name, state, metro, size_rank, obs_date, zhvi) 
            FROM STDIN
        """
        with cur.copy(copy_sql) as copy:
            for row in long_df.itertuples(index=False):
                copy.write_row((
                    row.RegionID,
                    row.fips,
                    row.RegionName,
                    row.State,
                    row.Metro if pd.notna(row.Metro) else None,
                    int(row.SizeRank),
                    row.obs_date,
                    row.zhvi
                ))

        print(f"Loaded {cur.rowcount:,} rows into zillow_county_monthly.")