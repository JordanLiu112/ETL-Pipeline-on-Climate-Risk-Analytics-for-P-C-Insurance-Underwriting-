"""Refresh 2026 GHCN meteorological data and upsert into ghcn_daily_wide
This refresh function downloads and loads the raw 2026 CSV.GZ file into a staging table, 
converts the data into wide format, validates the data against checks, and upserts the 
new 2026 data. You can also customize the date range. 

Time to run: ~5 minutes

Link to 2026.csv.gz source: 
https://www.ncei.noaa.gov/pub/data/ghcn/daily/by_year/

Run the first command if you just want a refresh for 2026 data. Run the second to skip the download
The dry runs will also download a new csv.gz unless --skip-download is added to the command:
    python src/refresh_ghcn_daily.py --team comet
    python src/refresh_ghcn_daily.py --team comet --skip-download
    python src/refresh_ghcn_daily.py --team comet --start 2026-11-01 --end 2026-12-01 --skip-download

    python src/refresh_ghcn_daily.py --team comet --dry-run
    python src/refresh_ghcn_daily.py --team comet --dry-run --skip-download
    python src/refresh_ghcn_daily.py --team comet --start 2026-11-01 --end 2026-12-01 --dry-run
    python src/refresh_ghcn_daily.py --team comet --start 2026-11-01 --end 2026-12-01 --dry-run --skip-download
"""

from __future__ import annotations

import argparse
from collections.abc import Iterator
from datetime import date
import gzip
from pathlib import Path
import shutil
import urllib.request

import psycopg

from course_db import connect

TEAM = "comet"
SOURCE_URL = "https://www.ncei.noaa.gov/pub/data/ghcn/daily/by_year/2026.csv.gz"
SOURCE = "GHCN Daily Meteorological Data"
DATA_DIR = Path("data/raw/GHCN")
LOCAL_FILE = DATA_DIR / "2026.csv.gz"

TARGET_ELEMENTS = {b"PRCP", b"TMAX", b"TMIN", b"SNOW", b"WT03", b"WT05", b"WSF5"}
TARGET_PREFIXES = (b"USW", b"USC")

PARTITION_START = date(2026, 1, 1)
PARTITION_END = date(2027, 1, 1)


# Download 2026.csv.gz from the link
def download_source(url: str = SOURCE_URL, dest: Path = LOCAL_FILE) -> Path:
    """Download 2026.csv.gz atomically into data/raw/GHCN/."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = dest.with_suffix(".gz.tmp")
    print(f"Downloading {url} -> {dest} ...")
    try:
        with urllib.request.urlopen(url, timeout=60) as response, open(tmp_file, "wb") as out:
            shutil.copyfileobj(response, out)
        tmp_file.replace(dest)
    except Exception:
        tmp_file.unlink(missing_ok=True)
        raise
    return dest

# Fetch the 2026 data or the [start, end) data, drop non-empty quality flag rows (bad data)
def fetch(csv_file: Path, start: date, end: date) -> Iterator[tuple[str, str, str, int]]:
    start_b = start.strftime("%Y%m%d").encode("ascii")
    end_b = end.strftime("%Y%m%d").encode("ascii")

    with gzip.open(csv_file, "rb") as f:
        for line in f:
            if not line.startswith(TARGET_PREFIXES):
                continue
            parts = line.split(b",")
            if len(parts) < 6:
                continue
            obs_date_b, element_b, q_flag = parts[1], parts[2], parts[5]
            if (
                element_b in TARGET_ELEMENTS
                and not q_flag
                and start_b <= obs_date_b < end_b
            ):
                yield (
                    parts[0].decode("ascii"),
                    obs_date_b.decode("ascii"),
                    element_b.decode("ascii"),
                    int(parts[3]),
                )

# Load the fetched data into temporary staging table
def load_stage(
    conn: psycopg.Connection, long_rows: Iterator[tuple[str, str, str, int]]
) -> int:
    """Copy long rows into a temp table and pivot them into wide format."""
    conn.execute("SET LOCAL work_mem = '512MB'")

    conn.execute(
        """
        CREATE TEMP TABLE stage_ghcn_long (
            station_id VARCHAR(11) NOT NULL,
            obs_date   DATE NOT NULL,
            element    VARCHAR(4) NOT NULL,
            value      INTEGER
        ) ON COMMIT DROP
        """
    )

    with conn.cursor() as cur:
        with cur.copy(
            "COPY stage_ghcn_long (station_id, obs_date, element, value) FROM STDIN"
        ) as copy:
            for row in long_rows:
                copy.write_row(row)

    conn.execute(
        """
        CREATE TEMP TABLE stage_ghcn_wide (
            station_id VARCHAR(11) NOT NULL,
            obs_date   DATE NOT NULL,
            tmax       INTEGER,
            tmin       INTEGER,
            prcp       INTEGER,
            snow       INTEGER,
            wt03       INTEGER,
            wt05       INTEGER,
            wsf5       INTEGER
        ) ON COMMIT DROP
        """
    )

    staged_wide = conn.execute(
        """
        INSERT INTO stage_ghcn_wide (
            station_id, obs_date, tmax, tmin, prcp, snow, wt03, wt05, wsf5
        )
        SELECT
            station_id,
            obs_date,
            MAX(CASE WHEN element = 'TMAX' THEN value END),
            MAX(CASE WHEN element = 'TMIN' THEN value END),
            MAX(CASE WHEN element = 'PRCP' THEN value END),
            MAX(CASE WHEN element = 'SNOW' THEN value END),
            MAX(CASE WHEN element = 'WT03' THEN value END),
            MAX(CASE WHEN element = 'WT05' THEN value END),
            MAX(CASE WHEN element = 'WSF5' THEN value END)
        FROM stage_ghcn_long
        GROUP BY station_id, obs_date
        """
    ).rowcount

    return staged_wide


CHECKS = {
    "duplicate (station_id, obs_date) in wide stage": """
        SELECT count(*) FROM (
            SELECT station_id, obs_date FROM stage_ghcn_wide
            GROUP BY station_id, obs_date HAVING count(*) > 1
        ) AS repeats
    """,
    "obs_date outside 2026 partition": """
        SELECT count(*) FROM stage_ghcn_wide
        WHERE obs_date < DATE '2026-01-01' OR obs_date >= DATE '2027-01-01'
    """,
    "negative precipitation": """
        SELECT count(*) FROM stage_ghcn_wide WHERE prcp < 0
    """,
    "negative snowfall": """
        SELECT count(*) FROM stage_ghcn_wide WHERE snow < 0
    """,
    "tmax below tmin": """
        SELECT count(*) FROM stage_ghcn_wide
        WHERE tmax IS NOT NULL AND tmin IS NOT NULL AND tmax < tmin
    """,
    "station not in stations table": """
        SELECT count(*) FROM stage_ghcn_wide AS w
        WHERE NOT EXISTS (
            SELECT 1 FROM stations AS s WHERE s.station_id = w.station_id
        )
    """,
}

# Validate staging table data against all checks, like negative precipitation or duplicate keys
def validate(conn: psycopg.Connection) -> list[str]:
    """Return a description of every failed check; an empty list means all passed."""
    problems = []
    for name, query in CHECKS.items():
        (count,) = conn.execute(query).fetchone()
        if count:
            problems.append(f"{name}: {count}")
    return problems

# Upsert staging table data into target table and count number of rows inserted and updated
def merge(conn: psycopg.Connection) -> tuple[int, int]:
    (before,) = conn.execute("SELECT count(*) FROM ghcn_daily_wide_2026").fetchone()

    changed = conn.execute(
        """
        INSERT INTO ghcn_daily_wide (
            station_id, obs_date, tmax, tmin, prcp, snow, wt03, wt05, wsf5
        )
        SELECT
            station_id, obs_date, tmax, tmin, prcp, snow, wt03, wt05, wsf5
        FROM stage_ghcn_wide
        ON CONFLICT (station_id, obs_date) DO UPDATE
          SET tmax = EXCLUDED.tmax,
              tmin = EXCLUDED.tmin,
              prcp = EXCLUDED.prcp,
              snow = EXCLUDED.snow,
              wt03 = EXCLUDED.wt03,
              wt05 = EXCLUDED.wt05,
              wsf5 = EXCLUDED.wsf5
          WHERE (
              ghcn_daily_wide.tmax, ghcn_daily_wide.tmin, ghcn_daily_wide.prcp,
              ghcn_daily_wide.snow, ghcn_daily_wide.wt03, ghcn_daily_wide.wt05,
              ghcn_daily_wide.wsf5
          ) IS DISTINCT FROM (
              EXCLUDED.tmax, EXCLUDED.tmin, EXCLUDED.prcp,
              EXCLUDED.snow, EXCLUDED.wt03, EXCLUDED.wt05,
              EXCLUDED.wsf5
          )
        RETURNING 1
        """
    ).rowcount

    (after,) = conn.execute("SELECT count(*) FROM ghcn_daily_wide_2026").fetchone()
    inserted = after - before
    updated = changed - inserted
    return inserted, updated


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
        description="Download 2026 GHCN data, pivot to wide format, and upsert safely."
    )
    parser.add_argument("--team", default=TEAM, help="your team, e.g. comet")
    parser.add_argument(
        "--start",
        type=date.fromisoformat,
        default=PARTITION_START,
        help="first date to load within 2026, YYYY-MM-DD",
    )
    parser.add_argument(
        "--end",
        type=date.fromisoformat,
        default=PARTITION_END,
        help="day after the last date to load within 2026, YYYY-MM-DD",
    )
    parser.add_argument(
        "--skip-download",
        action="store_true",
        help="use the existing data/raw/GHCN/2026.csv.gz instead of downloading",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="do everything, report the counts, then undo it",
    )
    args = parser.parse_args()

    if args.start < PARTITION_START or args.end > PARTITION_END or args.start >= args.end:
        raise SystemExit(
            f"Date range [{args.start}, {args.end}) must stay within 2026 "
            f"[{PARTITION_START}, {PARTITION_END})."
        )

    # Get csv.gz file from either downloading from the website or from an existing file
    csv_file = LOCAL_FILE if args.skip_download else download_source()

    with connect(team=args.team) as conn:
        with conn.transaction():
            conn.execute(f"SET LOCAL search_path TO {args.team}, course, public")

            rows = fetch(csv_file, args.start, args.end)
            staged = load_stage(conn, rows)

            problems = validate(conn)
            if problems:
                raise SystemExit(
                    "Validation failed; nothing was loaded:\n  " + "\n  ".join(problems)
                )

            inserted, updated = merge(conn)
            log_run(conn, staged, inserted, updated)
            print(f"{staged:,} rows staged, {inserted:,} inserted, {updated:,} updated.")

            if args.dry_run:
                print("Dry run: undoing all changes.")
                raise psycopg.Rollback()


if __name__ == "__main__":
    main()