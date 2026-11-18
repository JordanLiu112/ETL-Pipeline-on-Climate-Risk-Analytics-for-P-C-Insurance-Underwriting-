# Implementation of function to load GHCN data into tables

import gzip
from pathlib import Path
from course_db import connect

TEAM = "comet"
DATA_DIR = Path("data/raw/GHCN")

# Put all severe weather elements into TARGET_ELEMENTS. Only those will be loaded.
# Put desired station types into TARGET_PREFIXES. Only those will be loaded.
# We included precipitation, max and min temps, snow, thunder, hail, and heavy wind at USW and USC stations.
# Can customize to include different elements or station types. 
TARGET_ELEMENTS = {b"PRCP", b"TMAX", b"TMIN", b"SNOW", b"WT03", b"WT05", b"WSF5"}
TARGET_PREFIXES = (b"USW", b"USC")  

csv_files = [
    f for f in sorted(DATA_DIR.glob("*.csv*"))
    if ":" not in f.name and (f.name.endswith(".csv") or f.name.endswith(".csv.gz"))
]

# All-or-nothing load: if one file fails, entire script rolls back
with connect(team=TEAM) as conn:
    with conn.cursor() as cur:
        cur.execute("SET search_path TO comet, public;")

        # Clear out old data before loading new data
        # Temporary staging table is not used here cuz data is too large (tens of millions of rows)
        print("Truncating target table ghcn_daily_5yrs...")
        cur.execute("TRUNCATE TABLE ghcn_daily_5yrs;")
        # Drop primary key temporarily for faster loading
        cur.execute(
            "ALTER TABLE ghcn_daily_5yrs DROP CONSTRAINT IF EXISTS ghcn_daily_5yrs_pkey;"
        )

        copy_sql = "COPY ghcn_daily_5yrs FROM STDIN (FORMAT csv, HEADER false)"
        total_rows = 0

        for csv_file in csv_files:
            print(f"Streaming {csv_file.name} into database...")
            opener = gzip.open if csv_file.suffix == ".gz" else open

            with cur.copy(copy_sql) as copy:
                with opener(csv_file, "rb") as f:
                    for line in f:
                        # Only target reliable USW and USC stations, severe weather elements
                        # parts[5] is the Q-flag which is normally empty unless a measurement fails automated quality control checks
                        # We drop all rows with non-empty Q-flags since they're bad data
                        if line.startswith(TARGET_PREFIXES):
                            parts = line.split(b",")
                            if len(parts) > 5 and parts[2] in TARGET_ELEMENTS and not parts[5]:
                                copy.write(line)

            print(f"  -> Loaded {cur.rowcount:,} rows from {csv_file.name}.")
            total_rows += cur.rowcount

        # Rebuilt primary key
        print("Rebuilding primary key on ghcn_daily_5yrs...")
        cur.execute(
            "ALTER TABLE ghcn_daily_5yrs ADD PRIMARY KEY (station_id, obs_date, element);"
        )

        print(f"\nSUCCESS: Loaded a total of {total_rows:,} rows across all files.")