"""Load ACS 5-year county population and median home value into acs_county.

Source: U.S. Census Bureau, American Community Survey 5-year table-based summary files.
No API key is needed for these bulk files (the Census Data API now requires one).
    https://www2.census.gov/programs-surveys/acs/summary_file/<year>/table-based-SF/data/5YRData/

Tables:
    B01003  Total population                      -> population, population_moe
    B25077  Median value, owner-occupied housing  -> median_home_value, median_home_value_moe

Run from the repository's top folder:

    python src/load_acs.py                    # 2021-2024, the years with table-based files
    python src/load_acs.py --years 2023 2024  # only some years
    python src/load_acs.py --dry-run          # load, report counts, then roll back

It downloads any missing files into data/raw/ACS/, stages the county rows, checks them,
and merges them on (fips, acs_year), so running it again changes nothing. ACS 5-year
2025 (2021-2025) comes out in December 2026; add 2025 to --years then.
"""

from __future__ import annotations

import argparse
import csv
from pathlib import Path

import psycopg
import requests

from course_db import connect

TEAM = "comet"
RAW_DIR = Path("data/raw/ACS")
URL = ("https://www2.census.gov/programs-surveys/acs/summary_file/{year}/table-based-SF/"
       "data/5YRData/acsdt5y{year}-{table}.dat")
TABLES = {"b01003": "B01003", "b25077": "B25077"}
SOURCE = "Census ACS 5-year county (B01003, B25077)"


def download(year: int, table: str) -> Path:
    """Download one ACS table file into data/raw/ACS/ unless it is already there."""
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    path = RAW_DIR / f"acsdt5y{year}-{table}.dat"
    if not path.exists():
        print(f"Downloading {path.name}...")
        res = requests.get(URL.format(year=year, table=table), timeout=120)
        res.raise_for_status()
        if not res.text.startswith("GEO_ID|"):
            raise RuntimeError(f"{path.name} is not an ACS summary file; Census may have moved it")
        path.write_text(res.text, encoding="utf-8")
    return path


def to_int(value: str | None) -> int | None:
    """ACS values are integers. Negative values are Census codes for missing or
    suppressed estimates (e.g. -666666666), and become NULL."""
    if value is None or value.strip() in ("", "null", "N"):
        return None
    number = int(float(value))
    return number if number >= 0 else None


def read_counties(path: Path, table: str) -> dict[str, tuple[int | None, int | None]]:
    """Return {fips: (estimate, margin of error)} for the county rows of one file."""
    out = {}
    with open(path, encoding="utf-8") as f:
        for row in csv.DictReader(f, delimiter="|"):
            geo = row["GEO_ID"]
            if geo.startswith("0500000US"):          # summary level 050 = county
                out[geo[-5:]] = (to_int(row[f"{table}_E001"]), to_int(row[f"{table}_M001"]))
    return out


def fetch(years: list[int]) -> list[tuple]:
    rows = []
    for year in years:
        pop = read_counties(download(year, "b01003"), "B01003")
        value = read_counties(download(year, "b25077"), "B25077")
        for fips, (population, population_moe) in pop.items():
            home, home_moe = value.get(fips, (None, None))
            rows.append((fips, year, population, population_moe, home, home_moe))
        print(f"ACS {year}: {len(pop):,} counties")
    return rows


CHECKS = {
    "missing population": "SELECT count(*) FROM stage_acs WHERE population IS NULL",
    "bad fips": "SELECT count(*) FROM stage_acs WHERE fips !~ '^[0-9]{5}$'",
    "fewer than 3,000 counties in a year": """
        SELECT count(*) FROM (SELECT acs_year FROM stage_acs GROUP BY acs_year
                              HAVING count(*) < 3000) AS y
    """,
}


def main() -> None:
    parser = argparse.ArgumentParser(description="Load ACS 5-year county data.")
    parser.add_argument("--team", default=TEAM)
    parser.add_argument("--years", type=int, nargs="+", default=[2021, 2022, 2023, 2024])
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    rows = fetch(args.years)

    with connect(team=args.team) as conn:
        with conn.transaction():
            conn.execute("""
                CREATE TEMP TABLE stage_acs (LIKE acs_county INCLUDING DEFAULTS) ON COMMIT DROP
            """)
            # LIKE copies NOT NULL; drop it so the check below reports missing values clearly
            conn.execute("ALTER TABLE stage_acs ALTER COLUMN population DROP NOT NULL")
            with conn.cursor() as cur:
                with cur.copy("COPY stage_acs (fips, acs_year, population, population_moe, "
                              "median_home_value, median_home_value_moe) FROM STDIN") as copy:
                    for row in rows:
                        copy.write_row(row)

            problems = [f"{name}: {n}" for name, q in CHECKS.items()
                        if (n := conn.execute(q).fetchone()[0])]
            if problems:
                raise SystemExit("Validation failed; nothing was loaded:\n  " + "\n  ".join(problems))

            (before,) = conn.execute("SELECT count(*) FROM acs_county").fetchone()
            changed = conn.execute("""
                INSERT INTO acs_county AS a
                SELECT * FROM stage_acs
                ON CONFLICT (fips, acs_year) DO UPDATE
                  SET population = EXCLUDED.population,
                      population_moe = EXCLUDED.population_moe,
                      median_home_value = EXCLUDED.median_home_value,
                      median_home_value_moe = EXCLUDED.median_home_value_moe
                  WHERE (a.population, a.population_moe, a.median_home_value, a.median_home_value_moe)
                        IS DISTINCT FROM
                        (EXCLUDED.population, EXCLUDED.population_moe,
                         EXCLUDED.median_home_value, EXCLUDED.median_home_value_moe)
            """).rowcount
            (after,) = conn.execute("SELECT count(*) FROM acs_county").fetchone()
            inserted = after - before
            conn.execute(
                "INSERT INTO ingestion_runs (source, rows_staged, rows_inserted, rows_updated) "
                "VALUES (%s, %s, %s, %s)", (SOURCE, len(rows), inserted, changed - inserted))
            print(f"{len(rows):,} rows staged, {inserted:,} inserted, {changed - inserted:,} updated.")
            if args.dry_run:
                print("Dry run: undoing all changes.")
                raise psycopg.Rollback()


if __name__ == "__main__":
    main()
