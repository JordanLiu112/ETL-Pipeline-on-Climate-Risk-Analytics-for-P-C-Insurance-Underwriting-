# Implementation of function to load 2021-2025 US census data

import pandas as pd
from pathlib import Path
from course_db import connect

TEAM = "comet"
CENSUS_CSV = Path("data/raw/Census/co-est2025-alldata.csv")

print(f"Reading {CENSUS_CSV.name}...")
df = pd.read_csv(CENSUS_CSV, encoding="latin-1")

# filter for county rows only
counties_df = df[df["SUMLEV"] == 50].copy()

# build 5-digit FIPS code
counties_df["fips"] = (
    counties_df["STATE"].astype(str).str.zfill(2) + 
    counties_df["COUNTY"].astype(str).str.zfill(3)
)

# identify population estimate columns for 2021-2025
pop_cols = [f"POPESTIMATE{year}" for year in range(2021, 2026) if f"POPESTIMATE{year}" in counties_df.columns]

# unpivot wide annual columns into long format
long_pop = counties_df.melt(
    id_vars=["fips", "STNAME", "CTYNAME"],
    value_vars=pop_cols,
    var_name="year_col",
    value_name="population"
)

# extract integer year from column name (e.g., 'POPESTIMATE2021' -> 2021)
long_pop["obs_year"] = long_pop["year_col"].str.replace("POPESTIMATE", "").astype(int)

# rename metadata columns
clean_df = long_pop[["fips", "obs_year", "STNAME", "CTYNAME", "population"]].rename(
    columns={"STNAME": "state_name", "CTYNAME": "county_name"}
)

print(f"Prepared {len(clean_df):,} annual county population rows for ingestion.")

# bulk load
with connect(team=TEAM) as conn:
    with conn.cursor() as cur:
        cur.execute("SET search_path TO comet, public;")
        cur.execute("TRUNCATE TABLE comet.county_population;")

        copy_sql = """
            COPY comet.county_population (fips, obs_year, state_name, county_name, population) 
            FROM STDIN
        """
        with cur.copy(copy_sql) as copy:
            for row in clean_df.itertuples(index=False):
                copy.write_row((
                    row.fips,
                    int(row.obs_year),
                    row.state_name,
                    row.county_name,
                    int(row.population)
                ))

        print(f"Successfully loaded {cur.rowcount:,} rows into comet.county_population.")