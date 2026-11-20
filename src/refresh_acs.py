"""Refresh ACS 5-year county population and median home value data into acs_county.

Source: U.S. Census Bureau American Community Survey 5-year summary file.
    https://www2.census.gov/programs-surveys/acs/summary_file/<year>/table-based-SF/data/5YRData/

Tables:
    B01003  Total population                      -> population, population_moe
    B25077  Median value, owner-occupied housing  -> median_home_value, median_home_value_moe

Run it as your team. Use --skip-download to skip the download:

    python src/refresh_acs.py --team comet
    python src/refresh_acs.py --team comet --years 2023 2024
    python src/refresh_acs.py --team comet --skip-download
    python src/refresh_acs.py --team comet --dry-run
"""

from __future__ import annotations

import argparse
import csv
from pathlib import Path
import shutil
import urllib.request

import psycopg

from course_db import connect

TEAM = "comet"
RAW_DIR = Path("data/raw/ACS")
URL = (
    "https://www2.census.gov/programs-surveys/acs/summary_file/{year}/table-based-SF/"
    "data/5YRData/acsdt5y{year}-{table}.dat"
)
SOURCE = "US Census ACS 5-year Summary"


# Download one ACS table file atomically into data/raw/ACS/
def download_source(url: str, dest: Path) -> Path:
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = dest.with_suffix(".dat.tmp")
    print(f"Downloading {url} -> {dest} ...")
    try:
        with urllib.request.urlopen(url, timeout=120) as response, open(tmp_file, "wb") as out:
            shutil.copyfileobj(response, out)
        with open(tmp_file, encoding="utf-8") as f:
            if not f.readline().startswith("GEO_ID|"):
                raise RuntimeError(f"{dest.name} is not an ACS summary file; Census may have moved it")
        tmp_file.replace(dest)
    except Exception:
        tmp_file.unlink(missing_ok=True)
        raise
    return dest


# Negative values are Census codes for missing estimates and become NULL
def to_int(value: str | None) -> int | None:
    if value is None or value.strip() in ("", "null", "N"):
        return None
    number = int(float(value))
    return number if number >= 0 else None


# Return FIPS code of counties
def read_counties(path: Path, table: str) -> dict[str, tuple[int | None, int | None]]:
    out = {}
    with open(path, encoding="utf-8") as f:
        for row in csv.DictReader(f, delimiter="|"):
            geo = row["GEO_ID"]
            if geo.startswith("0500000US"):
                out[geo[-5:]] = (to_int(row[f"{table}_E001"]), to_int(row[f"{table}_M001"]))
    return out


def fetch(years: list[int], skip_download: bool = False) -> list[tuple]:
    rows = []
    for year in years:
        pop_path = RAW_DIR / f"acsdt5y{year}-b01003.dat"
        val_path = RAW_DIR / f"acsdt5y{year}-b25077.dat"
        if not skip_download or not pop_path.exists():
            download_source(URL.format(year=year, table="b01003"), pop_path)
        if not skip_download or not val_path.exists():
            download_source(URL.format(year=year, table="b25077"), val_path)

        pop = read_counties(pop_path, "B01003")
        value = read_counties(val_path, "B25077")
        for fips, (population, population_moe) in pop.items():
            home, home_moe = value.get(fips, (None, None))
            rows.append((fips, year, population, population_moe, home, home_moe))
        print(f"ACS {year}: {len(pop):,} counties")
    return rows


def load_stage(conn: psycopg.Connection, rows: list[tuple]) -> None:
    conn.execute(
        """
        CREATE TEMP TABLE stage_acs (
            fips                  TEXT,
            acs_year              INTEGER,
            population            INTEGER,
            population_moe        INTEGER,
            median_home_value     INTEGER,
            median_home_value_moe INTEGER
        ) ON COMMIT DROP
        """
    )
    with conn.cursor() as cur:
        with cur.copy(
            """
            COPY stage_acs (
                fips, acs_year, population, population_moe, median_home_value, median_home_value_moe
            ) FROM STDIN
            """
        ) as copy:
            for row in rows:
                copy.write_row(row)


CHECKS = {
    "duplicate (fips, acs_year) in stage_acs": """
        SELECT count(*) FROM (
            SELECT fips, acs_year FROM stage_acs
            GROUP BY fips, acs_year HAVING count(*) > 1
        ) AS repeats
    """,
    "missing or negative population": """
        SELECT count(*) FROM stage_acs WHERE population IS NULL OR population < 0
    """,
    "invalid 5-digit fips": """
        SELECT count(*) FROM stage_acs WHERE fips IS NULL OR fips !~ '^[0-9]{5}$'
    """,
    "fewer than 3,000 counties in a year": """
        SELECT count(*) FROM (
            SELECT acs_year FROM stage_acs GROUP BY acs_year HAVING count(*) < 3000
        ) AS y
    """,
}


def validate(conn: psycopg.Connection) -> list[str]:
    problems = []
    for name, query in CHECKS.items():
        (count,) = conn.execute(query).fetchone()
        if count:
            problems.append(f"{name}: {count}")
    return problems


def merge(conn: psycopg.Connection) -> tuple[int, int]:
    (before,) = conn.execute("SELECT count(*) FROM acs_county").fetchone()
    changed = conn.execute(
        """
        INSERT INTO acs_county AS a (
            fips, acs_year, population, population_moe, median_home_value, median_home_value_moe
        )
        SELECT
            fips, acs_year, population, population_moe, median_home_value, median_home_value_moe
        FROM stage_acs
        ON CONFLICT (fips, acs_year) DO UPDATE
          SET population            = EXCLUDED.population,
              population_moe        = EXCLUDED.population_moe,
              median_home_value     = EXCLUDED.median_home_value,
              median_home_value_moe = EXCLUDED.median_home_value_moe
          WHERE (a.population, a.population_moe, a.median_home_value, a.median_home_value_moe)
                IS DISTINCT FROM
                (EXCLUDED.population, EXCLUDED.population_moe,
                 EXCLUDED.median_home_value, EXCLUDED.median_home_value_moe)
        RETURNING 1
        """
    ).rowcount
    (after,) = conn.execute("SELECT count(*) FROM acs_county").fetchone()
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
    parser = argparse.ArgumentParser(description="Refresh ACS 5-year county data safely.")
    parser.add_argument("--team", default=TEAM, help="your team, e.g. comet")
    parser.add_argument("--years", type=int, nargs="+", default=[2021, 2022, 2023, 2024])
    parser.add_argument(
        "--skip-download",
        action="store_true",
        help="use existing files in data/raw/ACS/ instead of downloading",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="do everything, report the counts, then undo it",
    )
    args = parser.parse_args()

    rows = fetch(args.years, skip_download=args.skip_download)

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