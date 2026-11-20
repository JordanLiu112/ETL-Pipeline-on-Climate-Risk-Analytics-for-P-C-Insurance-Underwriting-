"""Refresh NWS zone-county correlation files into nws_zone_county.

Source: NWS GIS Zone-County Correlation Files
Link: https://www.weather.gov/gis/ZoneCounty

Each file name contains its date. E.g. bp16ap26.dbx is April 16, 2026. 
When NWS posts a new one, add its name to FILES and rerun this script.

Run it as your team. Add --skip-download to skip the download:

    python src/refresh_nws.py --team comet
    python src/refresh_nws.py --team comet --skip-download
    python src/refresh_nws.py --team comet --dry-run
"""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import csv
from datetime import date
from pathlib import Path
import shutil
import urllib.request

import psycopg

from course_db import connect

TEAM = "comet"
FILES = ["bp22mr22", "bp13se22", "bp08mr23", "bp19se23", "bp05mr24", "bp18mr25", "bp16ap26"]
URL = "https://www.weather.gov/source/gis/Shapefiles/County/{name}.dbx"
RAW_DIR = Path("data/raw/NWS")
SOURCE = "NWS Zone-County Correlation Files"
MONTHS = {
    "ja": 1, "fe": 2, "mr": 3, "ap": 4, "my": 5, "jn": 6,
    "jl": 7, "au": 8, "se": 9, "oc": 10, "no": 11, "de": 12,
}


def vintage(name: str) -> date:
    """bp16ap26 -> 2026-04-16"""
    return date(2000 + int(name[6:8]), MONTHS[name[4:6]], int(name[2:4]))


def download_source(url: str, dest: Path) -> Path:
    """Download a source file atomically into data/raw/NWS/."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = dest.with_suffix(".dbx.tmp")
    print(f"Downloading {url} -> {dest} ...")
    try:
        with urllib.request.urlopen(url, timeout=120) as response, open(tmp_file, "wb") as out:
            shutil.copyfileobj(response, out)
        tmp_file.replace(dest)
    except Exception:
        tmp_file.unlink(missing_ok=True)
        raise
    return dest


def fetch_vintage(name: str, skip_download: bool = False) -> list[tuple]:
    path = RAW_DIR / f"{name}.dbx"
    if not skip_download or not path.exists():
        download_source(URL.format(name=name), path)

    # Columns: STATE|ZONE|CWA|NAME|STATE_ZONE|COUNTY|FIPS|TIME_ZONE|FE_AREA|LAT|LON
    with open(path, encoding="latin-1", newline="") as f:
        recs = [
            r for r in csv.reader(f, delimiter="|")
            if len(r) >= 7 and r[1].strip().isdigit() and r[6].strip().isdigit()
        ]

    votes: dict[str, Counter] = defaultdict(Counter)
    for r in recs:
        votes[r[0].strip()][r[6].strip().zfill(5)[:2]] += 1
    state_fips = {abbr: c.most_common(1)[0][0] for abbr, c in votes.items()}

    v = vintage(name)
    rows = {}
    for r in recs:
        abbr, fips, zone = r[0].strip(), r[6].strip().zfill(5), int(r[1])
        rows.setdefault(
            (state_fips[abbr], zone, fips),
            (
                v,
                abbr,
                state_fips[abbr],
                zone,
                r[3].strip(),
                r[2].strip() or None,
                fips,
                r[5].strip(),
            ),
        )
    print(f"{name}: {len(rows):,} zone-county pairs, effective {v}")
    return [row for _, row in sorted(rows.items())]


def load_stage(conn: psycopg.Connection, rows: list[tuple]) -> None:
    conn.execute(
        """
        CREATE TEMP TABLE stage_nws_zone_county (
            vintage     DATE,
            state_abbr  TEXT,
            state_fips  TEXT,
            zone        INTEGER,
            zone_name   TEXT,
            cwa         TEXT,
            fips        TEXT,
            county_name TEXT
        ) ON COMMIT DROP
        """
    )
    with conn.cursor() as cur:
        with cur.copy(
            """
            COPY stage_nws_zone_county (
                vintage, state_abbr, state_fips, zone, zone_name, cwa, fips, county_name
            ) FROM STDIN
            """
        ) as copy:
            for row in rows:
                copy.write_row(row)


CHECKS = {
    "duplicate (vintage, state_fips, zone, fips) in stage": """
        SELECT count(*) FROM (
            SELECT vintage, state_fips, zone, fips FROM stage_nws_zone_county
            GROUP BY vintage, state_fips, zone, fips HAVING count(*) > 1
        ) AS repeats
    """,
    "invalid 2-digit state_fips": """
        SELECT count(*) FROM stage_nws_zone_county
        WHERE state_fips IS NULL OR state_fips !~ '^[0-9]{2}$'
    """,
    "invalid 5-digit county fips": """
        SELECT count(*) FROM stage_nws_zone_county
        WHERE fips IS NULL OR fips !~ '^[0-9]{5}$'
    """,
    "zone out of range (0-999)": """
        SELECT count(*) FROM stage_nws_zone_county
        WHERE zone IS NULL OR zone < 0 OR zone > 999
    """,
    "missing zone_name or county_name": """
        SELECT count(*) FROM stage_nws_zone_county
        WHERE zone_name IS NULL OR trim(zone_name) = ''
           OR county_name IS NULL OR trim(county_name) = ''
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
    (before,) = conn.execute("SELECT count(*) FROM nws_zone_county").fetchone()
    changed = conn.execute(
        """
        INSERT INTO nws_zone_county (
            vintage, state_abbr, state_fips, zone, zone_name, cwa, fips, county_name
        )
        SELECT
            vintage, state_abbr, state_fips, zone, zone_name, cwa, fips, county_name
        FROM stage_nws_zone_county
        ON CONFLICT (vintage, state_fips, zone, fips) DO UPDATE
          SET state_abbr  = EXCLUDED.state_abbr,
              zone_name   = EXCLUDED.zone_name,
              cwa         = EXCLUDED.cwa,
              county_name = EXCLUDED.county_name
          WHERE (
              nws_zone_county.state_abbr,
              nws_zone_county.zone_name,
              nws_zone_county.cwa,
              nws_zone_county.county_name
          ) IS DISTINCT FROM (
              EXCLUDED.state_abbr,
              EXCLUDED.zone_name,
              EXCLUDED.cwa,
              EXCLUDED.county_name
          )
        RETURNING 1
        """
    ).rowcount
    (after,) = conn.execute("SELECT count(*) FROM nws_zone_county").fetchone()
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
    parser = argparse.ArgumentParser(description="Refresh NWS zone-county correlation files safely.")
    parser.add_argument("--team", default=TEAM, help="your team, e.g. comet")
    parser.add_argument(
        "--skip-download",
        action="store_true",
        help="use existing files in data/raw/NWS/ instead of downloading",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="do everything, report the counts, then undo it",
    )
    args = parser.parse_args()

    rows = [row for name in FILES for row in fetch_vintage(name, skip_download=args.skip_download)]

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