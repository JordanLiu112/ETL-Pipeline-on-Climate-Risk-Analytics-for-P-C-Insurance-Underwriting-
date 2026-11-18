"""Refresh yearly US census county population estimates

Run it as your team (add --skip-download to use an existing local file):

    python src/refresh_census.py --team comet
    python src/refresh_census.py --team comet --skip-download
    python src/refresh_census.py --team comet --csv data/raw/Census/co-est2025-alldata.csv --skip-download
    python src/refresh_census.py --team comet --start-year 2021 --end-year 2025

    python src/refresh_census.py --team comet --dry-run
"""

from __future__ import annotations

import argparse
from pathlib import Path
import shutil
import urllib.request

import pandas as pd
import psycopg

from course_db import connect

# CSV contains 2021-2025 census county population estimates
# No 2026 data available yet
DEFAULT_URL = "https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/counties/totals/co-est2025-alldata.csv"
DEFAULT_CSV = Path("data/raw/Census/co-est2025-alldata.csv")
SOURCE = "US Census County Population Estimates"


def download_source(url: str, dest: Path) -> Path:
    """Download a source CSV atomically into data/raw/Census/."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = dest.with_suffix(".csv.tmp")
    print(f"Downloading {url} -> {dest} ...")
    try:
        with urllib.request.urlopen(url, timeout=60) as response, open(tmp_file, "wb") as out:
            shutil.copyfileobj(response, out)
        tmp_file.replace(dest)
    except Exception:
        tmp_file.unlink(missing_ok=True)
        raise
    return dest


# Fetch county population estimates per month from CSV
# Return tuples (fips, obs_year, state_name, county_name, population)
def fetch(
    csv_path: Path,
    start_year: int | None = 2021,
    end_year: int | None = None,
) -> list[tuple]:
    if not csv_path.exists():
        raise FileNotFoundError(f"Census CSV not found: {csv_path}")

    df = pd.read_csv(csv_path, encoding="latin-1")

    # Filter for county-level rows only
    counties_df = df[df["SUMLEV"] == 50].copy()

    # Build 5-digit FIPS code
    counties_df["fips"] = (
        counties_df["STATE"].astype(str).str.zfill(2)
        + counties_df["COUNTY"].astype(str).str.zfill(3)
    )

    # Identify the POPESTIMATE<YYYY> columns that correspond to [start year, end year]
    pop_cols = []
    for col in counties_df.columns:
        if col.startswith("POPESTIMATE") and col.removeprefix("POPESTIMATE").isdigit():
            yr = int(col.removeprefix("POPESTIMATE"))
            if (start_year is None or yr >= start_year) and (end_year is None or yr <= end_year):
                pop_cols.append(col)

    if not pop_cols:
        return []

    # Convert wide year columns into long format
    long_pop = counties_df.melt(
        id_vars=["fips", "STNAME", "CTYNAME"],
        value_vars=pop_cols,
        var_name="year_col",
        value_name="population",
    )

    long_pop["obs_year"] = long_pop["year_col"].str.removeprefix("POPESTIMATE").astype(int)

    clean_df = long_pop[["fips", "obs_year", "STNAME", "CTYNAME", "population"]].rename(
        columns={"STNAME": "state_name", "CTYNAME": "county_name"}
    )

    return [
        (
            row.fips,
            int(row.obs_year),
            None if pd.isna(row.state_name) else str(row.state_name),
            None if pd.isna(row.county_name) else str(row.county_name),
            None if pd.isna(row.population) else int(row.population),
        )
        for row in clean_df.itertuples(index=False)
    ]


# Create temporary staging table
def load_stage(conn: psycopg.Connection, rows: list[tuple]) -> None:
    conn.execute(
        """
        CREATE TEMP TABLE stage_county_population (
            fips TEXT,
            obs_year INTEGER,
            state_name TEXT,
            county_name TEXT,
            population BIGINT
        ) ON COMMIT DROP
        """
    )
    with conn.cursor() as cur:
        with cur.copy(
            """
            COPY stage_county_population (fips, obs_year, state_name, county_name, population)
            FROM STDIN
            """
        ) as copy:
            for row in rows:
                copy.write_row(row)


# Checks for duplicate keys, invalid FIPS, missing or invalid values
CHECKS = {
    "duplicate (fips, obs_year) keys in batch": """
        SELECT count(*) FROM (
            SELECT fips, obs_year FROM stage_county_population
            GROUP BY fips, obs_year HAVING count(*) > 1
        ) AS repeats
    """,
    "invalid 5-digit FIPS code": """
        SELECT count(*) FROM stage_county_population
        WHERE fips IS NULL OR fips !~ '^[0-9]{5}$'
    """,
    "missing or out-of-range observation year": """
        SELECT count(*) FROM stage_county_population
        WHERE obs_year IS NULL OR obs_year < 1790 OR obs_year > 2100
    """,
    "missing state_name or county_name": """
        SELECT count(*) FROM stage_county_population
        WHERE state_name IS NULL OR trim(state_name) = ''
           OR county_name IS NULL OR trim(county_name) = ''
    """,
    "missing or negative population": """
        SELECT count(*) FROM stage_county_population
        WHERE population IS NULL OR population < 0
    """,
}


# Validate staging table against checks
def validate(conn: psycopg.Connection) -> list[str]:
    problems = []
    for name, query in CHECKS.items():
        (count,) = conn.execute(query).fetchone()
        if count:
            problems.append(f"{name}: {count}")
    return problems


# Upsert staged rows into county_population and count rows inserted and updated
def merge(conn: psycopg.Connection) -> tuple[int, int]:
    (before,) = conn.execute("SELECT count(*) FROM county_population").fetchone()
    changed = conn.execute(
        """
        INSERT INTO county_population (fips, obs_year, state_name, county_name, population)
        SELECT fips, obs_year, state_name, county_name, population
        FROM stage_county_population
        ON CONFLICT (fips, obs_year) DO UPDATE
          SET state_name = EXCLUDED.state_name,
              county_name = EXCLUDED.county_name,
              population = EXCLUDED.population
          WHERE (county_population.state_name, county_population.county_name, county_population.population)
                IS DISTINCT FROM (EXCLUDED.state_name, EXCLUDED.county_name, EXCLUDED.population)
        RETURNING 1
        """
    ).rowcount
    (after,) = conn.execute("SELECT count(*) FROM county_population").fetchone()
    inserted = after - before
    return inserted, changed - inserted


# Log refresh in ingestion_runs
def log_run(conn: psycopg.Connection, staged: int, inserted: int, updated: int) -> None:
    conn.execute(
        """
        INSERT INTO ingestion_runs (source, rows_staged, rows_inserted, rows_updated)
        VALUES (%s, %s, %s, %s)
        """,
        (SOURCE, staged, inserted, updated),
    )


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Load US Census county population estimates and upsert them safely."
    )
    parser.add_argument("--team", default="comet", help="your team schema, e.g. comet")
    parser.add_argument(
        "--url",
        default=DEFAULT_URL,
        help=f"URL to download Census CSV from (default: {DEFAULT_URL})",
    )
    parser.add_argument(
        "--csv",
        type=Path,
        default=DEFAULT_CSV,
        help=f"path to Census CSV file (default: {DEFAULT_CSV})",
    )
    parser.add_argument(
        "--skip-download",
        action="store_true",
        help="use existing file at --csv instead of downloading",
    )
    parser.add_argument(
        "--start-year",
        type=int,
        default=2021,
        help="earliest POPESTIMATE year to include (default: 2021)",
    )
    parser.add_argument(
        "--end-year",
        type=int,
        default=None,
        help="latest POPESTIMATE year to include (default: all available)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="stage, validate, and test the merge, then roll back all changes",
    )
    args = parser.parse_args()

    csv_path = args.csv if args.skip_download else download_source(args.url, args.csv)
    rows = fetch(csv_path, start_year=args.start_year, end_year=args.end_year)

    # All-or-nothing transaction: if something fails halfway, all changes are rolled back.
    with connect(team=args.team) as conn:
        with conn.transaction():
            load_stage(conn, rows)
            problems = validate(conn)
            if problems:
                raise SystemExit(
                    "Validation failed; nothing was loaded:\n  " + "\n  ".join(problems)
                )
            inserted, updated = merge(conn)
            log_run(conn, len(rows), inserted, updated)
            print(f"{len(rows):,} rows staged, {inserted:,} inserted, {updated:,} updated.")
            if args.dry_run:
                print("Dry run: undoing all changes.")
                raise psycopg.Rollback()


if __name__ == "__main__":
    main()