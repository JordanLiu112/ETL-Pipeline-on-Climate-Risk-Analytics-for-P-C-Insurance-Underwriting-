"""Refresh daily GHCN station and inventory data into stations and ghcn_inventory tables
https://www.ncei.noaa.gov/products/land-based-station/global-historical-climatology-network-daily

Time to run: ~1-2 minutes

Run it as your team (add --skip-download to use existing local files):

    python src/refresh_stations_and_inventory.py --team comet
    python src/load_geocoder_api.py
    
    python src/refresh_stations_and_inventory.py --team comet --skip-download
    python src/load_geocoder_api.py

    python src/refresh_stations_and_inventory.py --team comet --dry-run
    python src/refresh_stations_and_inventory.py --team comet --dry-run --skip-download
"""

from __future__ import annotations

import argparse
from pathlib import Path
import shutil
import urllib.request

import psycopg

from course_db import connect

# URLs and file paths
BASE_URL = "https://www.ncei.noaa.gov/pub/data/ghcn/daily"
STATIONS_URL = f"{BASE_URL}/ghcnd-stations.txt"
INVENTORY_URL = f"{BASE_URL}/ghcnd-inventory.txt"

DATA_DIR = Path("data/raw/GHCN")
STATIONS_FILE = DATA_DIR / "ghcnd-stations.txt"
INVENTORY_FILE = DATA_DIR / "ghcnd-inventory.txt"
SOURCE = "GHCN Stations and Inventory Data"

# Put desired station types into TARGET_PREFIXES. Only these will be loaded into the database
# Airport weather stations and long-germ cooperative stations are most reliable
# We dropped volunteer rain gauges and remote wilderness stations.
# Also ghcn_daily only loads meteorological data from USW and USC stations to save storage
TARGET_PREFIXES = ("USW", "USC")


# Download file atomically from NOAA NCEI
def download_source(url: str, dest: Path) -> Path:
    """Download a source file atomically into data/raw/GHCN/."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = dest.with_suffix(".txt.tmp")
    print(f"Downloading {url} -> {dest} ...")
    try:
        with urllib.request.urlopen(url, timeout=60) as response, open(tmp_file, "wb") as out:
            shutil.copyfileobj(response, out)
        tmp_file.replace(dest)
    except Exception:
        tmp_file.unlink(missing_ok=True)
        raise
    return dest


# Fetch target station records
def fetch_stations(path: Path = STATIONS_FILE) -> list[tuple]:
    rows = []
    with open(path, "r", encoding="utf-8") as f:
        for line in f:
            if line.startswith(TARGET_PREFIXES):
                lat_str = line[12:20].strip()
                lon_str = line[21:30].strip()
                elev_str = line[31:37].strip()
                rows.append(
                    (
                        line[0:11].strip(),                      # station_id
                        line[41:71].strip(),                     # name
                        line[38:40].strip() or None,             # state
                        float(lat_str) if lat_str else None,     # lat
                        float(lon_str) if lon_str else None,     # lon
                        float(elev_str) if elev_str else None,   # elevation
                    )
                )
    return rows


# Fetch inventory records from target stations
def fetch_inventory(path: Path = INVENTORY_FILE) -> list[tuple]:
    rows = []
    with open(path, "r", encoding="utf-8") as f:
        for line in f:
            if line.startswith(TARGET_PREFIXES):
                lat_str = line[12:20].strip()
                lon_str = line[21:30].strip()
                first_str = line[36:40].strip()
                last_str = line[41:45].strip()
                rows.append(
                    (
                        line[0:11].strip(),                      # station_id
                        float(lat_str) if lat_str else None,     # lat
                        float(lon_str) if lon_str else None,     # lon
                        line[31:35].strip(),                     # element
                        int(first_str) if first_str else None,   # first_year
                        int(last_str) if last_str else None,     # last_year
                    )
                )
    return rows


# Bulk copy station and inventory rows into temporary staging tables
def load_stage(
    conn: psycopg.Connection,
    station_rows: list[tuple],
    inventory_rows: list[tuple],
) -> None:
    conn.execute(
        """
        CREATE TEMP TABLE stage_stations (
          station_id TEXT,
          name TEXT,
          state TEXT,
          lat NUMERIC,
          lon NUMERIC,
          elevation NUMERIC
        ) ON COMMIT DROP
        """
    )
    conn.execute(
        """
        CREATE TEMP TABLE stage_inventory (
          station_id TEXT,
          lat NUMERIC,
          lon NUMERIC,
          element TEXT,
          first_year INTEGER,
          last_year INTEGER
        ) ON COMMIT DROP
        """
    )
    with conn.cursor() as cur:
        with cur.copy(
            "COPY stage_stations (station_id, name, state, lat, lon, elevation) FROM STDIN"
        ) as copy:
            for row in station_rows:
                copy.write_row(row)

        with cur.copy(
            "COPY stage_inventory (station_id, lat, lon, element, first_year, last_year) FROM STDIN"
        ) as copy:
            for row in inventory_rows:
                copy.write_row(row)


CHECKS = {
    "duplicate station_id in stage_stations": """
        SELECT count(*) FROM (
          SELECT station_id FROM stage_stations
          GROUP BY station_id HAVING count(*) > 1
        ) AS repeats""",
    "missing or out-of-range coordinates in stage_stations": """
        SELECT count(*) FROM stage_stations
        WHERE lat IS NULL OR lon IS NULL
           OR lat < -90 OR lat > 90
           OR lon < -180 OR lon > 180""",
    "duplicate (station_id, element) in stage_inventory": """
        SELECT count(*) FROM (
          SELECT station_id, element FROM stage_inventory
          GROUP BY station_id, element HAVING count(*) > 1
        ) AS repeats""",
    "invalid year range in stage_inventory": """
        SELECT count(*) FROM stage_inventory
        WHERE first_year IS NULL OR last_year IS NULL OR first_year > last_year""",
    "inventory station_id missing from stations": """
        SELECT count(*) FROM stage_inventory AS i
        WHERE NOT EXISTS (
          SELECT 1 FROM stage_stations AS s WHERE s.station_id = i.station_id
        )
        AND NOT EXISTS (
          SELECT 1 FROM stations AS t WHERE t.station_id = i.station_id
        )""",
}


# Validate staging tables against checks
def validate(conn: psycopg.Connection) -> list[str]:
    problems = []
    for name, query in CHECKS.items():
        (count,) = conn.execute(query).fetchone()
        if count:
            problems.append(f"{name}: {count}")
    return problems


# First upsert stations, then ghcn_inventory which has station_id foreign key
# If longitude and latitude change, fips is set to NULL
# load_geocoder_api then matches FIPS codes to stations where fips is NULL 
def merge(conn: psycopg.Connection) -> dict[str, tuple[int, int]]:
    (stations_before,) = conn.execute("SELECT count(*) FROM stations").fetchone()
    stations_changed = conn.execute(
        """
        INSERT INTO stations (station_id, name, state, lat, lon, elevation)
        SELECT station_id, name, state, lat, lon, elevation
        FROM stage_stations
        ON CONFLICT (station_id) DO UPDATE
          SET name = EXCLUDED.name,
              state = EXCLUDED.state,
              lat = EXCLUDED.lat,
              lon = EXCLUDED.lon,
              elevation = EXCLUDED.elevation,
              fips = CASE WHEN (stations.lat, stations.lon) IS DISTINCT FROM (EXCLUDED.lat, EXCLUDED.lon) THEN NULL ELSE stations.fips END
          WHERE (stations.name, stations.state, stations.lat, stations.lon, stations.elevation)
                IS DISTINCT FROM (EXCLUDED.name, EXCLUDED.state, EXCLUDED.lat, EXCLUDED.lon, EXCLUDED.elevation)
        RETURNING 1
        """
    ).rowcount
    (stations_after,) = conn.execute("SELECT count(*) FROM stations").fetchone()
    stations_inserted = stations_after - stations_before
    stations_updated = stations_changed - stations_inserted

    # GHCN inventory upsert
    (inv_before,) = conn.execute("SELECT count(*) FROM ghcn_inventory").fetchone()
    inv_changed = conn.execute(
        """
        INSERT INTO ghcn_inventory (station_id, lat, lon, element, first_year, last_year)
        SELECT station_id, lat, lon, element, first_year, last_year
        FROM stage_inventory
        ON CONFLICT (station_id, element) DO UPDATE
          SET lat = EXCLUDED.lat,
              lon = EXCLUDED.lon,
              first_year = EXCLUDED.first_year,
              last_year = EXCLUDED.last_year
          WHERE (ghcn_inventory.lat, ghcn_inventory.lon, ghcn_inventory.first_year, ghcn_inventory.last_year)
                IS DISTINCT FROM (EXCLUDED.lat, EXCLUDED.lon, EXCLUDED.first_year, EXCLUDED.last_year)
        RETURNING 1
        """
    ).rowcount
    (inv_after,) = conn.execute("SELECT count(*) FROM ghcn_inventory").fetchone()
    inv_inserted = inv_after - inv_before
    inv_updated = inv_changed - inv_inserted

    return {
        "stations": (stations_inserted, stations_updated),
        "ghcn_inventory": (inv_inserted, inv_updated),
    }


def log_run(
    conn: psycopg.Connection,
    source: str,
    staged: int,
    inserted: int,
    updated: int,
) -> None:
    conn.execute(
        """
        INSERT INTO ingestion_runs (source, rows_staged, rows_inserted, rows_updated)
        VALUES (%s, %s, %s, %s)
        """,
        (SOURCE, staged, inserted, updated),
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Refresh GHCN stations and inventory safely.")
    parser.add_argument("--team", required=True, help="your team, e.g. comet")
    parser.add_argument(
        "--skip-download",
        action="store_true",
        help="use existing files in data/raw/GHCN/ instead of downloading",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="do everything, report the counts, then undo it",
    )
    args = parser.parse_args()

    # Get text files from either downloading from the website or from existing local files
    stations_file = STATIONS_FILE if args.skip_download else download_source(STATIONS_URL, STATIONS_FILE)
    inventory_file = INVENTORY_FILE if args.skip_download else download_source(INVENTORY_URL, INVENTORY_FILE)

    station_rows = fetch_stations(stations_file)
    inventory_rows = fetch_inventory(inventory_file)

    with connect(team=args.team) as conn:
        with conn.transaction():
            load_stage(conn, station_rows, inventory_rows)
            problems = validate(conn)
            if problems:
                raise SystemExit(
                    "Validation failed; nothing was loaded:\n  " + "\n  ".join(problems)
                )

            results = merge(conn)
            st_ins, st_upd = results["stations"]
            inv_ins, inv_upd = results["ghcn_inventory"]

            log_run(conn, str(stations_file), len(station_rows), st_ins, st_upd)
            log_run(conn, str(inventory_file), len(inventory_rows), inv_ins, inv_upd)

            print(
                f"stations: {len(station_rows)} staged, {st_ins} inserted, {st_upd} updated."
            )
            print(
                f"ghcn_inventory: {len(inventory_rows)} staged, {inv_ins} inserted, {inv_upd} updated."
            )

            if args.dry_run:
                print("Dry run: undoing all changes.")
                raise psycopg.Rollback()


if __name__ == "__main__":
    main()