---
editor_options:
  markdown:
    wrap: 72
---

# Runbook

> **What goes here:** step-by-step instructions that someone who wasn't
> on your team can follow without asking you: exact commands and what
> each one should print. Test it by having a teammate follow it from a
> fresh terminal. Delete these notes before you tag `handoff`.

## Connect

*How to connect from VS Code and from Python, and how to check that it
worked.*

1.  If you have not already, install PostgreSQL, connect to the MADS
    course database, install Python 3.13 and the requisite course
    packages, and set up a virtual environment.
    1.  `python3.13 -m venv .venv` and
        `.venv/bin/python -m pip install -r requirements.txt`, then
        select the `.venv` interpreter in VS Code. The install should
        end with "Successfully installed …".
    2.  `export PGUSER="andrewid@andrew.cmu.edu"` and
        `python -m course_db`. It should print "Connected to mads_f26 as
        …".
2.  Open Visual Studio Code, select Open Folder, and choose the
    repository `comet-data-engineering`. Click on the PostgreSQL
    elephant icon on the left side and make sure you are connected to
    the MADS course database. Check that the Python 3.13 virtual
    environment with all the course packages is activated with
    Cmd+Shift+P and `Python: Select Interpreter`.
3.  In your terminal, run the command
    `python src/refresh_stations_and_inventory.py --team comet --dry-run`.
    It should print the number of rows it would stage, insert, and
    update for the stations and inventory tables. E.g. "stations: 24730
    staged, 0 inserted, 0 updated. ghcn_inventory: 327629 staged, 0
    inserted, 0 updated. Dry run: undoing all changes." If the output
    looks like this, then that confirms a successful connection.

## Refresh the data

*For each source: the exact command, how often to run it, how long it
usually takes, and what it prints when it succeeds.*

| Source | Command | How often to run it | How long it usually takes | What it prints when it succeeds |
|----|----|----|----|----|
| [Zillow smoothed, seasonally adjusted values for All Homes by County](https://www.zillow.com/research/data/) | `python src/refresh_zillow.py --team comet --start 2025-11-01 --end 2027-01-01` | Monthly. To be precise, on the first day of each month | 20 seconds | E.g. "33781 rows staged, 0 inserted, 0 updated." |
| [GHCN stations and inventory data](https://www.ncei.noaa.gov/products/land-based-station/global-historical-climatology-network-daily) | `python src/refresh_stations_and_inventory.py --team comet`<br>`python src/load_geocoder_api.py` | Daily | 20 seconds | E.g. "Downloading https://www.ncei.noaa.gov/pub/data/ghcn/daily/ghcnd-stations.txt -> data\raw\GHCN\ghcnd-stations.txt ...
Downloading https://www.ncei.noaa.gov/pub/data/ghcn/daily/ghcnd-inventory.txt -> data\raw\GHCN\ghcnd-inventory.txt...
stations: 24730 staged, 0 inserted, 0 updated.
ghcn_inventory: 327625 staged, 1 inserted, 57 updated.
Resolving FIPS for 20 stations via Census Geocoder (20 threads)...
  Progress: 20 / 20 stations queried...
No stations were updated." |
| [GHCN daily meteorological data (2026)](https://www.ncei.noaa.gov/pub/data/ghcn/daily/by_year/) | `python src/refresh_ghcn_daily.py --team comet` | Daily | 1-2 minutes | E.g. "Downloading <https://www.ncei.noaa.gov/pub/data/ghcn/daily/by_year/2026.csv.gz> -\> data\raw\GHCN\\2026.csv.gz ... |
| 1,908,863 rows staged, 1,815 inserted, 1,231 updated." |  |  |  |  |
| [Yearly US census data by county](https://www2.census.gov/programs-surveys/popest/datasets/) | `python src/refresh_census.py --team comet` | Yearly | 5 seconds | E.g. "15,720 rows staged, 0 inserted, 0 updated." |

## Check the output

*How to tell the refresh worked: row counts, the newest date loaded, the
tests in `sql/tests/`, your schema's size against the 2 GB budget, and
what normal looks like for each.*

For the tables on GHCN stations and inventory data and US census county
population estimates data, you can check that the refreshes worked in
`sql/tests/t02-stations-inventory-census.sql`. There are tests to count
the number of rows in each table to make sure they match or are similar
to previous counts. There should normally be about 10-30K rows. Other
tests check the latest rows added to the tables. There is also a test to
check the size of each table.

Most tables should not be more than a few hundred megabytes, but there
are two tables in our schema that exceed 1000 MB. The total schema size
is 3.9 GB. If it is strictly necessary for the schema size to be below 2
GB, one can drop or truncate the large tables of raw data once the
clean, finished tables have been generated and the raw tables are no
longer needed. This approach would keep the schema below 2 GB, but one
would have to reload those raw tables from scratch instead of running a
simple refresh.

## When something fails

| What you see | What it means | What to do |
|----|----|----|
| *(example)* `refresh.py` stops with "Validation failed; nothing was loaded: negative precipitation: 12" | The source sent bad values; nothing was loaded | Look at the bad rows, decide whether to drop or fix them, record the decision under Known issues in `docs/technical-spec.md`, and rerun |
| `refresh_stations_and_inventory.py` stops with "ModuleNotFoundError: No module named 'psycopg'". This could happen to any other file too. | The project's virtual environment is not activated; nothing was loaded | Make sure you are connected to the MADS SQL course database. Open the command palette with Cmd+Shift+P, select `Python: Select Interpreter`, and set the path to your `.venv` (3.13) environment. You may need to find and enter the path manually if VS Code does not initially detect it. If the virtual environment is active, you should be able to see `(.venv)` in your terminal. |
| For `refresh_ghcn_daily.py`, the refresh fails with the message "Validation failed; nothing was loaded: tmax below tmin: 1" | While verifying the staging table against checks, one of them failed: maximum temperature must not be below minimum temperature at a station on an observed day | This may be due to some of the daily meteorological data being bad data. When a measurement fails automated quality checks and is unreliable, perhaps due to broken equipment, GHCN does not delete the row but adds a character to the fifth column. This is the quality flag, which is usually left blank. If it is not empty, then something is wrong with the data. We have already coded filters in the load and refresh scripts to reject rows that have an issue in the quality flag `parts[5]`, so double-check that those filters are still there. |
| SQL test fails to run with "pgsql: Execution failed: No file corresponding to the given URI" | The VS Code PostgreSQL extension tried to execute an editor tab whose URI doesn't map to a tracked file on disk. | Try saving the file. If the file was renamed, moved, or deleted, try closing and reopening it. Alternatively, you can open the command palette with Cmd+Shift+P and run `Developer: Reload Window`. |
| SQL test fails to run with "relation [table name] does not exist" | The SQL session is in `public` and not in the `comet` schema, so it cannot see the tables. | Run `SET search_path = comet, course, public;` with Ctrl+Enter.<br><br>Alternatively, type `comet.` before the table name in the SQL script, e.g. `SELECT * FROM comet.stations`. |
| A table contains no rows, or a row count test with `COUNT(*)` returns -1. | All the rows in the table have disappeared, perhaps due to a `DELETE CASCADE` triggered by foreign keys or an accidental `TRUNCATE`/`DROP` command. | Do not panic. These kinds of things happen sometimes.<br><br>Go to schema and run the `CREATE TABLE IF NOT EXISTS` command for the relevant table. If the table has been dropped, then this command recreates it, and if it has not been dropped, then it is redundant. If the table has been corrupted or altered, drop the table with `DROP TABLE` and recreate it. Then run the loader for the table, e.g. `python load_census.py`. |

## Recover

*How to get back to a good state after a failed or bad load: what to
rerun, in what order, and how to confirm it worked.*

A failed load should not have changed any table, because each loader is
designed to be an atomic transaction. Read the error output to identify
the check that failed. Perhaps the CSV file path cannot be found. If so,
either make sure the CSV file is saved to the proper subfolder in
`data/raw/` (e.g. GHCN stations and inventory txt files go into
`data/raw/GHCN`) or edit the path at the top of the relevant refresh
file. Maybe there are missing or invalid values or there are duplicate
keys. In this case, you should either download a fresh CSV file or try
to repair the source URL or file. It could be that the fetch function in
the relevant refresh file is broken and needs to be edited. Before
executing another refresh, do a dry run by adding `--dry-run` to the
command line to make sure the refresh will work.

In the event of a load with bad data, it is best to truncate the whole
table and reload it from the beginning. For example, if
`county_population` was loaded with wrong data, run
`TRUNCATE TABLE county_population;` as an SQL command. Alternatively, if
the table structure itself was somehow altered, you could drop the table
with `DROP TABLE` and recreate it from `sql/schema`. Run the relevant
loader, e.g. `python load_census.py`. For smaller tables with tens of
thousands of rows, this will take less than a minute. For a large table
with millions of rows, like `ghcn_daily_5yrs`, this will take perhaps
two minutes, but it will take ten minutes to pivot it into a wide-format
table. Since it should not take too much time to reload a table, it is
more reliable to truncate or drop a corrupted table instead of trying to
filter for the corrupted rows and deleting them.

## Reports

> One subsection per Part II visualization: the client question it
> answers, the code and queries that build it, how to regenerate it, and
> what to check when new data arrive.

### Seasonality playbook (example)

- **Client question:** how does hail exposure shift through the year,
  and when does the hurricane season take over?
- **Built by:** `reports/report.qmd`, using
  `sql/queries/q05-events-by-month.sql`.
- **Regenerate:** `quarto render reports/report.qmd` after a refresh.
- **When new data arrive:** the current year is partial; the chart marks
  it, and it shouldn't be compared with full years until it's complete.
- **Check after each refresh:** last year's monthly totals haven't
  changed unless the source revised them.

## Who owns what

*After the handoff, which team is responsible for each part, and who to
ask about the original design.*
