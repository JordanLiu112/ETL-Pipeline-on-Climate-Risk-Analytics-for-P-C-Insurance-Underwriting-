# Implementation of loader functions to load GHCN stations and inventory data into tables

from pathlib import Path
from course_db import connect

TEAM = "comet"
DATA_DIR = Path("data/raw/GHCN")
STATIONS_FILE = DATA_DIR / "ghcnd-stations.txt"
INVENTORY_FILE = DATA_DIR / "ghcnd-inventory.txt"

# Put desired station types into TARGET_PREFIXES. Only these will be loaded into the database
# Airport weather stations and long-germ cooperative stations are most reliable
# We dropped volunteer rain gauges and remote wilderness stations.
# Also ghcn_daily only loads meteorological data from USW and USC stations to save storage
TARGET_PREFIXES = ("USW", "USC")  
# Replace with ("US") if you want all US station types

with connect(team=TEAM) as conn:
    with conn.cursor() as cur:
        cur.execute("SET search_path TO comet, public;")

        # clear out old metadata before loading
        print("Truncating existing metadata tables...")
        cur.execute("TRUNCATE TABLE stations CASCADE;")
        cur.execute("TRUNCATE TABLE ghcn_inventory CASCADE;")

        # Load stations table first for foreign key check in inventory table
        print("Loading stations...")
        copy_stations_sql = "COPY stations (station_id, name, state, lat, lon, elevation) FROM STDIN"
        
        with cur.copy(copy_stations_sql) as copy:
            with open(STATIONS_FILE, "r", encoding="utf-8") as f:
                for line in f:
                    if line.startswith(TARGET_PREFIXES):
                        row = (
                            line[0:11].strip(),           # station_id
                            line[41:71].strip(),          # name
                            line[38:40].strip() or None,  # state
                            line[12:20].strip(),          # lat
                            line[21:30].strip(),          # lon
                            line[31:37].strip() or None   # elevation
                        )
                        copy.write_row(row)

        print(f"Loaded {cur.rowcount:,} rows into stations.")

        # Load inventory table next, which has foreign key reference to stations
        print("\nLoading inventory...")
        copy_inv_sql = "COPY ghcn_inventory (station_id, lat, lon, element, first_year, last_year) FROM STDIN"
        
        with cur.copy(copy_inv_sql) as copy:
            with open(INVENTORY_FILE, "r", encoding="utf-8") as f:
                for line in f:
                    if line.startswith(TARGET_PREFIXES):
                    
                        row = (
                            line[0:11].strip(),           # station_id
                            line[12:20].strip(),          # lat
                            line[21:30].strip(),          # lon
                            line[31:35].strip(),          # element
                            line[36:40].strip() or None,  # first_year
                            line[41:45].strip() or None   # last_year
                        )
                        copy.write_row(row)

        print(f"Loaded {cur.rowcount:,} rows into ghcn_inventory.")