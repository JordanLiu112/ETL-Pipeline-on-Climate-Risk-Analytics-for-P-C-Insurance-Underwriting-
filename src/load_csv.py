"""Load a CSV file into a table in your team's schema.

The example loads Pittsburgh's daily weather for October 2025 from a file
in data/raw/. Replace it with your own file.

HOW TO USE THIS FILE
  1. Make the table first, in your team's sql/schema.sql, acting as your team.
     List its columns in the same order as the file's columns:

         CREATE TABLE pittsburgh_oct (
           station_id TEXT,
           date       DATE,
           tmax       NUMERIC,
           tmin       NUMERIC,
           precip     NUMERIC
         );

  2. Put the file in data/raw/. Git ignores that folder, so the file stays out
     of your repository; write down in the runbook where it came from.
  3. Change three things below: TEAM, CSV_FILE, and the table's name in the
     COPY line.
  4. From your repository's top folder, run it once:
         python src/load_csv.py
     It prints the number of rows it loaded. Check that number against the
     file: its line count, minus the header line.

Run it once per file. A second run loads every row again: the table gets
copies, or the run fails with a duplicate key if the table has one. For the
nightly refresh, load into a staging table and merge, as src/refresh.py does.

When the file and the table don't match:
  - The file has no header line: change HEADER true to HEADER false.
  - The table has columns the file doesn't, such as an ID or a load time:
    list the file's columns after the table's name,
        COPY pittsburgh_oct (station_id, date, tmax, tmin, precip) FROM STDIN ...
  - The file has columns you don't want: load every column into a raw table
    first, then copy the ones you want with INSERT ... SELECT.
  - The file ends in .gz: add "import gzip" at the top, and change
    open(CSV_FILE, "rb") to gzip.open(CSV_FILE, "rb").
  - A value doesn't fit its column, such as a date that doesn't exist: no rows
    load, and the error names the line and the column.
"""

import csv
import gzip
from pathlib import Path

from psycopg import sql
from course_db import connect

TEAM = "comet"

TABLES = {
    "storm_details_10yr": ("Details", range(2016, 2026)),
    "storm_fatalities_10yr": ("Fatalities", range(2016, 2026)),
    "storm_locations_10yr": ("Locations", range(2016, 2026)),
    "storm_details_60yr": ("Details", range(1966, 2026)),
}

with connect(team=TEAM) as conn:
    for table, (folder, years) in TABLES.items():
        for year in years:
            files = list(Path(f"data/raw/{folder}").glob(
                f"StormEvents_{folder.lower()}-ftp_*_d{year}_c*.csv*"
            ))

            if len(files) != 1:
                raise FileNotFoundError(f"Expected one {folder} file for {year}")

            file = files[0]
            opener = gzip.open if file.suffix == ".gz" else open

            # Read column names from the CSV
            with opener(file, "rt", encoding="utf-8-sig") as f:
                columns = [c.strip().lower() for c in next(csv.reader(f))]

            with conn.cursor() as cur:
                cur.execute(
                    f"CREATE TEMP TABLE stage (LIKE comet.{table}) ON COMMIT DROP"
                )

                query = sql.SQL(
                    "COPY stage ({}) FROM STDIN (FORMAT csv, HEADER true)"
                ).format(sql.SQL(", ").join(map(sql.Identifier, columns)))

                with cur.copy(query) as copy:
                    with opener(file, "rb") as f:
                        for line in f:
                            copy.write(line)

                cur.execute(
                    f"INSERT INTO comet.{table} SELECT * FROM stage "
                    "WHERE TRUE ON CONFLICT DO NOTHING"
                )
                loaded = cur.rowcount

            conn.commit()
            print(f"{table}, {year}: {loaded} new rows")
