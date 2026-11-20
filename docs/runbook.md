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
=======
---
editor_options:
 markdown:
   wrap: 72
---


# Runbook


## Connect


*How to connect from VS Code and from Python, and how to check that it
worked.*


1. If you have not already, install PostgreSQL, connect to the MADS
  course database, install Python 3.13 and the requisite course
  packages, and set up a virtual environment.
  1. `python3.13 -m venv .venv` and
     `.venv/bin/python -m pip install -r requirements.txt`, then select
     the `.venv` interpreter in VS Code. The install should end with
     "Successfully installed …".
  2. `export PGUSER="andrewid@andrew.cmu.edu"` and
     `python -m course_db`. It should print "Connected to mads_f26 as
     …".
2. Open Visual Studio Code, select Open Folder, and choose the
  repository `comet-data-engineering`. Click on the PostgreSQL
  elephant icon on the left side and make sure you are connected to the
  MADS course database. Check that the Python 3.13 virtual environment
  with all the course packages is activated with Cmd+Shift+P and
  `Python: Select Interpreter`.
3. From the repository's main folder, activate the Python environment and test your database connection:


   ```bash
   source .venv/bin/activate
   python -m course_db
   ```
4. In your terminal, run the command
  `python src/refresh_stations_and_inventory.py --team comet --dry-run`.
  It should print the number of rows it would stage, insert, and update
  for the stations and inventory tables. E.g. "stations: 24730 staged,
  0 inserted, 0 updated. ghcn_inventory: 327629 staged, 0 inserted, 0
  updated. Dry run: undoing all changes." If the output looks like
  this, then that confirms a successful connection.


## Refresh the data


| Source | Command | How often to run it | How long it usually takes | What it prints when it succeeds |
| --- | --- | --- | --- | --- |
| [Zillow smoothed, seasonally adjusted values for All Homes by County](https://www.zillow.com/research/data/) | `python src/refresh_zillow.py --team comet --start 2025-11-01 --end 2027-01-01` | Monthly | 1-2 minutes | E.g. "214830 rows staged, 3870 inserted, 210960 updated." |
| [GHCN stations and inventory data](https://www.ncei.noaa.gov/products/land-based-station/global-historical-climatology-network-daily) | `python src/refresh_stations_and_inventory.py --team comet`<br>`python src/load_geocoder_api.py` | Daily | 1-2 minutes | E.g. "stations: 24730 staged, 0 inserted, 0 updated. ghcn_inventory: 327629 staged, 0 inserted, 0 updated. Resolving FIPS for 20 stations via Census Geocoder (20 threads)... Progress: 20 / 20 stations queried... No stations were updated." |
| [GHCN daily meteorological data (2026)](https://www.ncei.noaa.gov/pub/data/ghcn/daily/by_year/) | `python src/refresh_ghcn_daily.py --team comet` | Daily | 1-2 minutes | E.g. "1,908,863 rows staged, 1,815 inserted, 1,231 updated." |
| [Yearly US census data by county](https://www2.census.gov/programs-surveys/popest/datasets/) | `python src/refresh_census.py --team comet` | Yearly | 30 seconds | E.g. "15,720 rows staged, 0 inserted, 0 updated." |
| [Census ACS 5-year county summary files](https://www2.census.gov/programs-surveys/acs/summary_file/) | `python src/refresh_acs.py --team comet` | Yearly (every December) | 30 seconds | E.g. "12,887 rows staged, 0 inserted, 0 updated." |
| [NWS Zone-County correlation files](https://www.weather.gov/gis/ZoneCounty) | `python src/refresh_nws.py --team comet` | Semiannually or as NWS updates zones | 30 seconds | E.g. "33,269 rows staged, 0 inserted, 0 updated." |
| [NOAA Storm Events](https://www.ncei.noaa.gov/access/storm-events-database/) | `python src/refresh_noaa.py --team comet --start-year 2016 --end-year 2025 --include-60yr` | Monthly | 1-2 minutes | E.g. "Refresh committed successfully." |




Note: Before refreshing GHCN-Daily data, always refresh GHCN stations and inventory data first, because station IDs are a foreign key in the wide-format GHCN-Daily table. Also, `load_geocoder_api.py` must be run as part of the stations and inventory refresh in order to insert or update FIPS codes for stations.




## Check the output
After each refresh, run the corresponding tests in `sql/tests/` to verify that the data was loaded correctly. These tests check for missing values, duplicate records, invalid data, and unexpected row counts. Some return PASS/FAIL results, while others return zero rows when no problems are found. Expected row counts vary by table, so compare them with the reference values below.
 For example,
for the tables on GHCN stations and inventory data and US census county
population estimates data, you can check that the refreshes worked in
`sql/tests/t02-stations-inventory-census.sql`. Most tables have tests to count
the number of rows in each table to make sure they match or are similar
to previous counts. There should normally be about 10-30K rows. Other
tests check the latest rows added to the tables. There is also a test to
check the size of each table. There are also tests for missing or invalid
data.


Most tables should not be more than a few hundred megabytes, but there
are two tables in our schema that exceed 1000 MB. The total schema size
is 3.85 GB. This is well below the 8 GB budget.


The tables should normally look like the following:


### Table Row Counts, Newest Loaded Dates, Sizes, and Tests


| Table name | Row count | Newest loaded date | Table size | Tests
| --- | --- | --- | --- | --- |
| acs_county | 12887 | 2024 | 1312 kB | `sql/tests/t04-q04-hazard-inputs.sql` |
| county_population | 15720 | 2025 | 1840 kB | `sql/tests/t02-county-pop.sql` |
| ghcn_daily_wide | 14010736 | 2026-11-14 | 0 bytes | `sql/tests/t02-refresh-ghcn-wide.sql` |
| ghcn_inventory | 327630 | 2026 | 37 MB | `sql/tests/t02-stations-inventory-census.sql` |
| nws_zone_county | 33269 | 2026-04-16 | 4184 kB | `sql/tests/t04-q04-hazard-inputs.sql` |
| state_seasonal_weather_exposure | 1000 | 2025 | 328 kB | `sql/tests/t02-q02-exposure.sql` |
| stations | 24730 | N/A | 6080 kB | `sql/tests/t02-stations-inventory-census.sql`, `sql/tests/t02_geocoder_api.sql` |
| storm_details_10yr | 711827 | 2025-12-31 | 660 MB | `sql/tests/t01_noaa_refresh.sql` |
| storm_details_60yr | 1990888 | 2025-12-31 | 1565 MB | `sql/tests/t01_noaa_60yr.sql` |
| storm_fatalities_10yr | 10841 | 2025-12-29 | 2824 kB | `sql/tests/t01_noaa_refresh.sql` |
| storm_locations_10yr | 635588 | 2025-12 | 96 MB | `sql/tests/t01_noaa_refresh.sql` |
| zillow_county_monthly | 214892 | 2026-10-31 | 61 MB | `sql/tests/t02_refresh_zillow.sql` |


### Recent Ingestion Runs (as of 2026-11-17)


| run_id | source | started_at | rows_staged | rows_inserted | rows_updated |
| --- | --- | --- | --- | --- | --- |
| 329 | Zillow County Home Value Estimates | 2026-11-17 20:49:49 | 709865 | 495035 | 0 |
| 328 | GHCN Daily Meteorological Data | 2026-11-17 20:44:55 | 1916885 | 12060 | 3377 |
| 322 | US Census County Population Estimates | 2026-11-17 20:35:43 | 15720 | 0 | 0 |
| 321 | Zillow County Home Value Estimates | 2026-11-17 20:07:26 | 214830 | 3870 | 210960 |
| 319 | GHCN Stations and Inventory Data | 2026-11-16 15:35:52 | 327625 | 1 | 57 |
| 318 | GHCN Stations and Inventory Data | 2026-11-16 15:35:52 | 24730 | 0 | 0 |
| 317 | Zillow County Home Value Estimates | 2026-11-16 02:11:45 | 323060 | 323060 | 0 |
| 316 | Census ACS 5-year county (B01003, B25077) | 2026-11-16 02:11:37 | 12887 | 12887 | 0 |
| 315 | GHCN Daily Meteorological Data | 2026-11-15 20:20:49 | 1908863 | 0 | 0 |


### Sample: stations


| station_id | name | state | lat | lon | elevation | fips |
| --- | --- | --- | --- | --- | --- | --- |
| USC00044374 | JESS VALLEY | CA | 41.2706 | -120.2983 | 1621.20 | 06049 |
| USC00053655 | GUFFEY 5 N | CO | 38.8167 | -105.5333 | 2745.00 | 08093 |
| USC00107628 | REUBENS | ID | 46.3333 | -116.55 | 1074.10 | 16069 |


### Sample: ghcn_inventory


| station_id | lat | lon | element | first_year | last_year |
| --- | --- | --- | --- | --- | --- |
| USC00010008 | 31.5703 | -85.2483 | PRCP | 1948 | 2014 |
| USC00010008 | 31.5703 | -85.2483 | SNOW | 1948 | 2010 |
| USC00010008 | 31.5703 | -85.2483 | SNWD | 1948 | 2010 |


### Sample: ghcn_daily_wide


| station_id | obs_date | tmax | tmin | prcp | snow | wt03 | wt05 | wsf5 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| USC00053496 | 2026-03-13 | 100 | 6 | 0 | 0.0 |  |  |  |
| USW00054767 | 2026-06-13 | 306 | 161 | 0 |  |  |  |  |
| USW00014858 | 2026-10-09 | 156 | -6 | 0 |  |  |  |  |


### Sample: storm_details_10yr


| begin_yearmonth | begin_day | begin_time | end_yearmonth | end_day | end_time | episode_id | event_id | state | state_fips | event_type |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 201509 | 18 | 1544 | 201509 | 18 | 1553 | 99979 | 602745 | ILLINOIS | 17 | Tornado |
| 201501 | 27 | 1200 | 201501 | 28 | 400 | 92561 | 559139 | NEW HAMPSHIRE | 33 | Winter Storm |
| 201501 | 24 | 700 | 201501 | 24 | 2100 | 92625 | 555067 | NEW HAMPSHIRE | 33 | Heavy Snow |


### Sample: storm_fatalities_10yr


| fat_yearmonth | fat_day | fat_time | fatality_id | event_id | fatality_type | fatality_date | fatality_age | fatality_sex | fatality_location | event_yearmonth |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 201505 | 24 | 0 | 28999 | 581658 | D | 05/24/2015 00:00:00 | 6 | M | Permanent Home |  |
| 201508 | 30 | 0 | 29351 | 602095 | D | 08/30/2015 00:00:00 | 50 | F | Under Tree |  |
| 201510 | 3 | 0 | 29225 | 597789 | D | 10/03/2015 00:00:00 | 9 | M | In Water |  |


### Sample: storm_locations_10yr


| yearmonth | episode_id | event_id | location_index | range | azimuth | location | latitude | longitude | lat2 | lon2 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 201506 | 95346 | 591920 | 2 | 2.08 | NE | SOUTH PLATTE | 39.42 | -105.141 | 3925200 | 1058460 |
| 201506 | 95346 | 591920 | 3 | 3.5 | S | SOUTH PLATTE | 39.35 | -105.181 | 3921000 | 10510860 |
| 201506 | 95346 | 591920 | 4 | 5.99 | SE | BUFFALO CREEK | 39.31 | -105.204 | 3918600 | 10512240 |


### Sample: storm_details_60yr


| begin_yearmonth | begin_day | begin_time | end_yearmonth | end_day | end_time | episode_id | event_id | state | state_fips | year | month_name | event_type | cz_type | cz_fips | cz_name | wfo | begin_date_time | cz_timezone | end_date_time | injuries_direct | injuries_indirect | deaths_direct | deaths_indirect | damage_property | damage_crops | source | magnitude | magnitude_type | flood_cause | category | tor_f_scale | tor_length | tor_width | tor_other_wfo | tor_other_cz_state | tor_other_cz_fips | tor_other_cz_name | begin_range | begin_azimuth | begin_location | end_range | end_azimuth | end_location | begin_lat | begin_lon | end_lat | end_lon | episode_narrative | event_narrative | data_source |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 196504 | 19 | 1350 | 196504 | 19 | 1350 |  | 9979216 | ALABAMA | 1 | 1965 | April | Hail | C | 97 | MOBILE |  | 19-APR-65 13:50:00 | CST | 19-APR-65 13:50:00 | 0 | 0 | 0 | 0 | 0 | 0 |  | 2.00 |  |  |  |  | 0 | 0 |  |  |  |  |  |  |  |  |  |  | 30.58 | -88.08 |  |  |  |  | PUB |
| 196501 | 25 | 2150 | 196501 | 25 | 2150 |  | 10062822 | MISSOURI | 29 | 1965 | January | Tornado | C | 19 | BOONE |  | 25-JAN-65 21:50:00 | CST | 25-JAN-65 21:50:00 | 0 | 0 | 0 | 0 | .03K | 0 |  | 0 |  |  |  | F0 | .1 | 10 |  |  |  |  |  |  |  |  |  |  | 38.78 | -92.27 |  |  |  |  | PUB |
| 196504 | 12 | 427 | 196504 | 12 | 427 |  | 10077976 | NEW YORK | 36 | 1965 | April | Hail | C | 0 |  |  | 12-APR-65 04:27:00 | CST | 12-APR-65 04:27:00 | 0 | 0 | 0 | 0 | 0 | 0 |  | 1.00 |  |  |  |  | 0 | 0 |  |  |  |  |  |  |  |  |  |  | 40.7 | -72.68 |  |  |  |  | PUB |


### Sample: zillow_county_monthly


| region_id | fips | region_name | state | metro | size_rank | obs_date | zhvi |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2074 | 55135 | Waupaca County | WI |  | 982 | 2021-01-31 | 188253.33 |
| 2461 | 53047 | Okanogan County | WA |  | 1161 | 2021-01-31 | 244797.34 |
| 224 | 30047 | Lake County | MT |  | 1442 | 2021-01-31 | 372699.23 |


### Sample: county_population


| fips | obs_year | state_name | county_name | population |
| --- | --- | --- | --- | --- |
| 01001 | 2021 | Alabama | Autauga County | 59207 |
| 01003 | 2021 | Alabama | Baldwin County | 239450 |
| 01005 | 2021 | Alabama | Barbour County | 24510 |


### Sample: acs_county


| fips | acs_year | population | population_moe | median_home_value | median_home_value_moe |
| --- | --- | --- | --- | --- | --- |
| 01001 | 2021 | 58239 |  | 164900 | 6871 |
| 01003 | 2021 | 227131 |  | 226600 | 5984 |
| 01005 | 2021 | 25259 |  | 89500 | 11054 |


### Sample: nws_zone_county


| vintage | state_abbr | state_fips | zone | zone_name | cwa | fips | county_name |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2022-03-22 | AL | 01 | 1 | Lauderdale | HUN | 01077 | Lauderdale |
| 2022-03-22 | AL | 01 | 2 | Colbert | HUN | 01033 | Colbert |
| 2022-03-22 | AL | 01 | 3 | Franklin | HUN | 01059 | Franklin |


### Sample: state_seasonal_weather_exposure


| state_name | obs_year | season | total_state_population | hail_person_days | thunder_person_days | wind_person_days | rain_person_days | snow_person_days | total_person_days | hail_dollar_days | thunder_dollar_days | wind_dollar_days | rain_dollar_days | snow_dollar_days | total_dollar_days |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Alabama | 2021 | 1_Winter | 4869839 | 0E-24 | 5.0787574291470416 | 0.33369850625451888656 | 6.9814995937237350 | 0.08194644627881948459 | 9.4700342249507633 | 0E-28 | 5.1528849319129158 | 0.33905236032534472784 | 7.1301470810476559 | 0.09094319359822721103 | 12.7130275668841437 |
| Alabama | 2021 | 2_Spring | 4869839 | 0.18133556366031813372 | 10.5068167551329726 | 0.94185577798362533135 | 11.6984586143402277 | 0E-24 | 16.2262633323196106 | 0.23493269225458225351 | 10.5524077859885942 | 0.87617415167318971899 | 11.8985623306251820 | 0E-28 | 23.5620769605415481 |
| Alabama | 2021 | 3_Summer | 4869839 | 0E-24 | 25.2581873856610044 | 0.45300573591857964914 | 14.9084265414113280 | 0E-24 | 33.5831535703747085 | 0E-28 | 25.2409212914047974 | 0.38061390200145860118 | 15.5281240631748168 | 0E-28 | 41.1496592565810728 |




## When something fails


| What you see | What it means | What to do |
| --- | --- | --- |
| `refresh_stations_and_inventory.py` stops with "ModuleNotFoundError: No module named 'psycopg'". This could happen to any other file too. | The project's virtual environment is not activated; nothing was loaded | Make sure you are connected to the MADS SQL course database. Open the command palette with Cmd+Shift+P, select `Python: Select Interpreter`, and set the path to your `.venv` (3.13) environment. You may need to find and enter the path manually if VS Code does not initially detect it. If the virtual environment is active, you should be able to see `(.venv)` in your terminal. |
| For `refresh_ghcn_daily.py`, the refresh fails with the message "Validation failed; nothing was loaded: tmax below tmin: 1" | While verifying the staging table against checks, one of them failed: maximum temperature must not be below minimum temperature at a station on an observed day | This may be due to some of the daily meteorological data being bad data. When a measurement fails automated quality checks and is unreliable, perhaps due to broken equipment, GHCN does not delete the row but adds a character to the fifth column. This is the quality flag, which is usually left blank. If it is not empty, then something is wrong with the data. We have already coded filters in the load and refresh scripts to reject rows that have an issue in the quality flag `parts[5]`, so double-check that those filters are still there. |
| SQL test fails to run with "pgsql: Execution failed: No file corresponding to the given URI" | The VS Code PostgreSQL extension tried to execute an editor tab whose URI doesn't map to a tracked file on disk. | Try saving the file. If the file was renamed, moved, or deleted, try closing and reopening it. Alternatively, you can open the command palette with Cmd+Shift+P and run `Developer: Reload Window`. |
| SQL test fails to run with "relation [table name] does not exist" | The SQL session is in `public` and not in the `comet` schema, so it cannot see the tables. | Run `SET search_path = comet, course, public;` with Ctrl+Enter.<br><br>Alternatively, type `comet.` before the table name in the SQL script, e.g. `SELECT * FROM comet.stations`. |
| `SELECT COUNT(*)` returns 0 for a table that should contain data. | The table is empty, possibly because the data was not loaded or records were deleted. | First, confirm that you are querying the correct table in the `comet` schema. Check `comet.ingestion_runs` for recent refreshes and review any errors. If the table is unexpectedly empty, investigate the cause before rerunning the appropriate refresh script. |






## Recover


A failed load or refresh should not have changed any table, because each script is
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


If incorrect data was committed, first identify the affected records and check the ingestion logs. Correct the source data or refresh script, then run a dry run to verify the fix. If it succeeds, rerun the refresh and check the relevant SQL tests. Only consider truncating or recreating tables if a full reload is necessary, after checking foreign-key dependencies. For example, if `county_population` was loaded with wrong data, run `TRUNCATE TABLE county_population;` as an SQL command. Alternatively, if the table structure itself was somehow altered, you could drop the table with `DROP TABLE` and recreate it from `sql/schema.sql`. Run the relevant loader, e.g. `python src/refresh_census.py –team comet`. For smaller tables with tens of thousands of rows, this will take less than a minute. For a large table with millions of rows, like `ghcn_daily_wide`, this will take perhaps two minutes, but it will take ten minutes to pivot it into a wide-format table. Since it should not take too much time to reload a table, it is more reliable to truncate or drop a corrupted table instead of trying to filter for the corrupted rows and deleting them.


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


(Part II visualizations are no longer part of the handoff pack, so this section has been left blank.)


## Who owns what


After the handoff, the receiver team, Cupid, receives write access to a copy of this repository. The builder team, Comet, keeps its own access to the system. The receivers are responsible for running the refreshes in their version of the repository. Team Comet is responsible for completing the Part II Visualizations and report for the first four core business questions by 2026-12-01.


For questions about the original design, contact the team member responsible for the relevant client question. Contact Gaku for any questions related to client query 1. This extends to the tables, loaders, refreshes, SQL queries, tests, and report programs that concern NOAA storm events, details, and fatalities data. On client query 2, questions should be directed to Jordan. This includes any questions about the tables, loaders, refreshes, SQL queries, tests, and report programs that concern GHCN daily meteorological data, weather stations and inventory data, Zillow data, and US Census county population estimates data. Questions about client queries 3 and 4 should be directed to Jeremy. This encompasses the tables, loaders, and tests for the US Census Bureau ACS data and the NWS GIS Zone-County data. Ask Gaku about the report programs for client queries 3 and 4.


