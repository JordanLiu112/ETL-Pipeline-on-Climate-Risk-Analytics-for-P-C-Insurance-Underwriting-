"""Refresh Zillow County ZHVI data safely into zillow_county_monthly.
https://www.zillow.com/research/data/
Go to Home Values, select Smoothed, Seasonally Adjusted, All Homes by County

By default, this script first downloads the Zillow data from the URL. Use --skip-download
to skip the download step. The script only refreshes data from 2021-01-01 onwards by default. 
(load_zillow loads only data from 2021-01-01 onwards to save storage.)

Note: the Zillow URL is unstable and changes with each new release, so it must be updated each month
or the file must be downloaded manually.

Run this in your terminal. Can choose to filter by date:

    python src/refresh_zillow.py --team comet

    python src/refresh_zillow.py --team comet --start 2021-01-01 --end 2027-01-01

    python src/refresh_zillow.py --team comet --skip-download --dry-run
"""

from __future__ import annotations

import argparse
from datetime import date
from pathlib import Path
import shutil
import urllib.request

import pandas as pd
import psycopg

from course_db import connect

SOURCE = "Zillow County Home Value Estimates"
DEFAULT_URL = "https://files.zillowstatic.com/research/public_csvs/zhvi/County_zhvi_uc_sfrcondo_tier_0.33_0.67_sm_sa_month.csv"
DEFAULT_CSV = Path("data/raw/Zillow/County_zhvi_uc_sfrcondo_tier_0.33_0.67_sm_sa_month.csv")

ID_VARS = [
    "RegionID",
    "SizeRank",
    "RegionName",
    "RegionType",
    "StateName",
    "State",
    "Metro",
    "StateCodeFIPS",
    "MunicipalCodeFIPS",
]
NEEDED_ID_VARS = [
    "RegionID",
    "RegionName",
    "State",
    "Metro",
    "SizeRank",
    "StateCodeFIPS",
    "MunicipalCodeFIPS",
]


def download_source(url: str, dest: Path) -> Path:
    """Download a source CSV atomically into data/raw/Zillow/."""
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


def fetch(
    start: date | None = None,
    end: date | None = None,
    csv_path: Path = DEFAULT_CSV,
) -> list[tuple]:
    """Read the Zillow CSV, convert [start, end) date columns into long rows, and return rows as tuples"""
    if not csv_path.exists():
        raise FileNotFoundError(f"Zillow source file not found: {csv_path}")

    # Filter monthly columns to [start, end) before melting to avoid unpivoting unwanted history
    # Inspect headers first so we only read required metadata and target date columns
    all_cols = pd.read_csv(csv_path, nrows=0).columns
    date_cols = []
    for col in all_cols:
        if col not in ID_VARS:
            col_date = date.fromisoformat(col)
            if (start is None or col_date >= start) and (end is None or col_date < end):
                date_cols.append(col)
    if not date_cols:
        return []

    df = pd.read_csv(csv_path, usecols=NEEDED_ID_VARS + date_cols)

    # Construct 5-digit FIPS code
    state_fips = df["StateCodeFIPS"].fillna(0).astype(int).astype(str).str.zfill(2)
    muni_fips = df["MunicipalCodeFIPS"].fillna(0).astype(int).astype(str).str.zfill(3)
    df["fips"] = state_fips + muni_fips

    long_df = df.assign(fips=state_fips + muni_fips).melt(
        id_vars=["RegionID", "fips", "RegionName", "State", "Metro", "SizeRank"],
        value_vars=date_cols,
        var_name="obs_date",
        value_name="zhvi",
    )

    long_df = long_df.dropna(subset=["zhvi"]).copy()
    long_df["obs_date"] = pd.to_datetime(long_df["obs_date"]).dt.date
    long_df["zhvi"] = long_df["zhvi"].round(2)

    return [
        (
            int(row.RegionID),
            str(row.fips),
            str(row.RegionName),
            str(row.State),
            str(row.Metro) if pd.notna(row.Metro) else None,
            int(row.SizeRank),
            row.obs_date,
            float(row.zhvi),
        )
        for row in long_df.itertuples(index=False)
    ]


def load_stage(conn: psycopg.Connection, rows: list[tuple]) -> None:
    """Copy fetched rows into a staging table."""
    conn.execute(
        """
        CREATE TEMP TABLE stage_zillow_county_monthly (
          region_id   INTEGER,
          fips        TEXT,
          region_name TEXT,
          state       TEXT,
          metro       TEXT,
          size_rank   INTEGER,
          obs_date    DATE,
          zhvi        NUMERIC(14, 2)
        ) ON COMMIT DROP
        """
    )
    with conn.cursor() as cur:
        with cur.copy(
            """
            COPY stage_zillow_county_monthly (
              region_id, fips, region_name, state, metro, size_rank, obs_date, zhvi
            ) FROM STDIN
            """
        ) as copy:
            for row in rows:
                copy.write_row(row)


CHECKS = {
    "duplicate (region_id, obs_date) in batch": """
        SELECT count(*) FROM (
          SELECT region_id, obs_date
          FROM stage_zillow_county_monthly
          GROUP BY region_id, obs_date
          HAVING count(*) > 1
        ) AS repeats
    """,
    "non-positive or null zhvi": """
        SELECT count(*) FROM stage_zillow_county_monthly
        WHERE zhvi IS NULL OR zhvi <= 0
    """,
    "invalid 5-digit fips code": """
        SELECT count(*) FROM stage_zillow_county_monthly
        WHERE fips IS NULL OR fips !~ '^\\d{5}$'
    """,
    "invalid 2-letter state code": """
        SELECT count(*) FROM stage_zillow_county_monthly
        WHERE state IS NULL OR length(trim(state)) <> 2
    """,
    "missing region_id or obs_date": """
        SELECT count(*) FROM stage_zillow_county_monthly
        WHERE region_id IS NULL OR obs_date IS NULL
    """,
}


def validate(conn: psycopg.Connection) -> list[str]:
    """Return descriptions of any failed staging checks; empty list means all passed."""
    problems = []
    for name, query in CHECKS.items():
        (count,) = conn.execute(query).fetchone()
        if count:
            problems.append(f"{name}: {count}")
    return problems


def merge(conn: psycopg.Connection) -> tuple[int, int]:
    """Upsert staged rows into zillow_county_monthly. Return numbers of rows inserted and updated."""
    (before,) = conn.execute("SELECT count(*) FROM zillow_county_monthly").fetchone()
    changed = conn.execute(
        """
        INSERT INTO zillow_county_monthly (
          region_id, fips, region_name, state, metro, size_rank, obs_date, zhvi
        )
        SELECT
          region_id, fips, region_name, state, metro, size_rank, obs_date, zhvi
        FROM stage_zillow_county_monthly
        ON CONFLICT (region_id, obs_date) DO UPDATE
          SET fips        = EXCLUDED.fips,
              region_name = EXCLUDED.region_name,
              state       = EXCLUDED.state,
              metro       = EXCLUDED.metro,
              size_rank   = EXCLUDED.size_rank,
              zhvi        = EXCLUDED.zhvi
          WHERE (
              zillow_county_monthly.fips,
              zillow_county_monthly.region_name,
              zillow_county_monthly.state,
              zillow_county_monthly.metro,
              zillow_county_monthly.size_rank,
              zillow_county_monthly.zhvi
          ) IS DISTINCT FROM (
              EXCLUDED.fips,
              EXCLUDED.region_name,
              EXCLUDED.state,
              EXCLUDED.metro,
              EXCLUDED.size_rank,
              EXCLUDED.zhvi
          )
        RETURNING 1
        """
    ).rowcount
    (after,) = conn.execute("SELECT count(*) FROM zillow_county_monthly").fetchone()
    inserted = after - before
    return inserted, changed - inserted


def log_run(conn: psycopg.Connection, staged: int, inserted: int, updated: int) -> None:
    conn.execute(
        """
        INSERT INTO ingestion_runs (source, rows_staged, rows_inserted, rows_updated)
        VALUES (%s, %s, %s, %s)
        """,
        (SOURCE, staged, inserted, updated),
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Refresh Zillow county ZHVI data safely.")
    parser.add_argument("--team", required=True, help="your team, e.g. comet")
    parser.add_argument(
        "--start",
        type=date.fromisoformat,
        default=date(2021, 1, 1), # load data from 2021-01-01 by default
        help="first date to load, YYYY-MM-DD (default: all available)",
    )
    parser.add_argument(
        "--end",
        type=date.fromisoformat,
        default=None,
        help="day after last date to load, YYYY-MM-DD (default: all available)",
    )
    parser.add_argument(
        "--url", default=DEFAULT_URL, help="URL to download Zillow county CSV from"
    )
    parser.add_argument(
        "--csv", type=Path, default=DEFAULT_CSV, help="path to Zillow county CSV"
    )
    parser.add_argument(
        "--skip-download",
        action="store_true",
        help="use existing file at --csv instead of downloading",
    )
    parser.add_argument(
        "--dry-run", action="store_true", help="run checks and merge, report counts, then roll back"
    )
    args = parser.parse_args()

    csv_path = args.csv if args.skip_download else download_source(args.url, args.csv)

    with connect(team=args.team) as conn:
        with conn.transaction():
            rows = fetch(args.start, args.end, csv_path=csv_path)
            load_stage(conn, rows)
            problems = validate(conn)
            if problems:
                raise SystemExit(
                    "Validation failed; nothing was loaded:\n  " + "\n  ".join(problems)
                )
            inserted, updated = merge(conn)
            log_run(conn, len(rows), inserted, updated)
            print(f"{len(rows)} rows staged, {inserted} inserted, {updated} updated.")
            if args.dry_run:
                print("Dry run: undoing all changes.")
                raise psycopg.Rollback()


if __name__ == "__main__":
    main()