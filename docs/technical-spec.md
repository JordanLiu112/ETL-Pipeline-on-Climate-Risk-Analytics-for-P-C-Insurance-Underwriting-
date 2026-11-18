# Technical specification: [system name]

> **What goes here:** the design of your system, in the format professional data teams
> use for a technical specification. Fill in every section. Repeat the table, program, and
> query sections once for each table, program, and client query. The examples come from
> the shared course weather data; replace them, and delete these notes before you tag
> `handoff`. Keep this document in step with `sql/schema.sql` and `src/`.

## Document header

|  |  |
|------------------------------------|------------------------------------|
| **Document name** | TS\_[team]\_[system], e.g. TS_dasher_storm-exposure |
| **Authors** |  |
| **Created on** |  |
| **Repository** | [GitHub link] |
| **Knowledge transfer log** | [`docs/kt-log.md`](kt-log.md) |

## Sign-offs

| Role | Name | Date |
|---|---|---|
| Builders (development) | | |
| Receivers (taking ownership) | | |

## Revision history

| Author | Reason for revision | Version | Date | Git tag or commit |
|---|---|---|---|---|
| | Initial authoring | 1.0 | | `handoff` |
| | | | | |

## Objects list

> Every file a receiver needs to run or change the system.

| Object | Type | Description |
|------------------------|------------------------|------------------------|
| `sql/schema.sql` | SQL script | Creates every table, key, and constraint |
| `src/refresh.py` | Program | Inbound interface: pulls new data and appends it safely |
| `src/report.py` | Program | Client report that takes parameters |
| **Transforms and client queries** | | |
| `sql/queries/q01-flood-property-damage.sql` | Query | Flood and flash-flood events and the property damage they caused, from `storm_details_10yr` |
| `sql/queries/q02-extreme-weather-variance/01_transform_ghcn_wide.sql` | SQL script (transform) | Pivots `ghcn_daily_5yrs` into `ghcn_daily_wide` (one row per station per day, about 10M rows), adds the foreign key to `stations` and an index on `obs_date`. Takes about 10 minutes |
| `sql/queries/q02-extreme-weather-variance/02_production_script.sql` | Query | Seasonal severe-weather exposure: counts hazard days per county and season, then weights them by population and Zillow home value at the state level |
| `sql/queries/q03-billion-dollar-events-by-decade.sql` | Query | Storm events with at least $1B in combined property and crop damage, by decade, from 1965 to 2025 (`storm_details_60yr`) |
| **Tests** | | |
| `sql/tests/` | Tests | Checks that return zero rows when the data and queries are right |
| **Outputs** | | |
| `data/clean/extreme_weather_by_county_season.csv` | Data (output) | q02 output: one row per county, year, and season, with hazard-day counts and seasonal extremes |
| `data/clean/severe_weather_exposure_by_state.csv` | Data (output) | q02 output: one row per state, year, and season, with population-weighted and home-value-weighted exposure per 100k |
| `reports/report.qmd` | Report | Part II report and visualizations |
| **Raw data** (ignored by Git; re-download as described in the runbook) | | |
| `data/raw/GHCN/` | Data (raw) | GHCN station list, inventory, and daily yearly CSVs from NOAA NCEI |
| `data/raw/Details/`, `Fatalities/`, `Locations/` | Data (raw) | NOAA Storm Events yearly `.csv.gz` files |
| `data/raw/Zillow/County_zhvi_uc_sfr_tier_0.33_0.67_sm_sa_month.csv` | Data (raw) | Zillow ZHVI for middle-tier single-family homes, by county and month |
| `data/raw/Census/co-est2025-alldata.csv` | Data (raw) | Census Bureau county population estimates (vintage 2025) |
| `data/ghcn_daily_wide_backup.csv.gz` | Data (backup) | Backup export of `ghcn_daily_wide`, for restoring the table without rerunning the load and the pivot |
| **Documentation** | | |
| `README.md` | Doc | Where to start: setup and first commands |
| `docs/runbook.md` | Doc | How to connect, refresh, check, and recover |
| `docs/kt-log.md` | Doc | Knowledge transfer plan and log |
| `ai/AI-LOG.md` | Doc | AI use log |

## High-level technical overview

The system measures how much severe weather U.S. people and property face, and how that
exposure changes by season, region, and decade, so that [client] can price weather risk
into assets. It brings four public sources together in the `comet` schema on the course
server, all keyed on the 5-digit county FIPS code. Daily station weather comes from NOAA
GHCN-Daily, with each station placed in its county through the Census Geocoder. Recorded
storm events and their damage, deaths, and locations come from the NOAA Storm Events
Database. County home values come from Zillow and county populations from the Census
Bureau. Python loaders copy each source into a base table in bulk. A SQL transform pivots
the daily weather into one row per station per day. The client queries then count
hazard days (hail, thunder, high wind, heavy rain, and heavy snow) for each county and
season, and weight them by population and home value. They also summarize storm damage,
for example flood property damage and billion-dollar events per decade.

**Scope:**

- **Region:** the United States, analyzed by county and rolled up by state.
- **Stations:** only GHCN first-order stations (USW) and long-running cooperative
  stations (USC). They are the most reliable, and leaving out volunteer rain gauges and
  remote stations keeps the daily table at about 10M rows, within the schema's 2 GB
  budget.
- **Weather variables:** seven GHCN elements. PRCP, TMAX, TMIN, and SNOW measure
  amounts; WT03 (thunder), WT05 (hail), and WSF5 (peak wind gust) mark hazards. Other
  elements are out of scope.
- **Years:**
  - Station weather, home values, and population cover **2021–2025**. Five years is
    long enough to compare seasons and short enough to fit the storage budget, and
    Zillow and Census values match that window.
  - Storm Events has two windows. Detail, fatality, and location tables cover the last
    **10 years (2016–2025)**. A detail table alone covers **60 years (1966–2025)**, for
    trends across decades.
- **Out of scope:** forecasting; U.S. territories and non-U.S. stations; adjusting
  damage for inflation (all dollars are nominal); and counties with no USW or USC
  station, which therefore have no hazard-day counts.

## Process flow diagram

> How data move from the sources to the client. Replace the example with your own; Mermaid
> diagrams like this one display on GitHub.

```mermaid
flowchart LR
    S[Source files or APIs] --> R[data/raw/]
    R --> T[(Staging table)]
    T --> V{Validation checks}
    V -- pass --> D[(Trusted tables)]
    V -- fail --> X[Stop and roll back]
    D --> Q[sql/queries/]
    D --> P[reports/]
```

## ER diagram

> Every table, its primary and foreign keys, and how the tables relate. Once your tables
> exist, compare it with VS Code's **Visualize Schema** on your team's schema: every line
> here should match a foreign key there.

```mermaid
erDiagram
    STATIONS ||--o{ OBSERVATIONS : "has"
    STATIONS {
        text station_id PK
        text name
        char state
        float lat
        float lon
        numeric elevation
    }
    OBSERVATIONS {
        bigint obs_id PK
        text station_id FK
        date date
        numeric tmax
        numeric tmin
        numeric precip
    }
```

## Assumptions

- **q04:** A blank or `'0'` `damage_property` on a Storm Events record means NOAA
  recorded no damage estimate, not that the event caused no property damage. q04
  counts these records as $0 in the damage totals, so a hazard type's share of all
  damage is a lower bound. It also reports them separately
  (`fatal_events_damage_blank`, `fatal_events_damage_zero`, and
  `pct_fatal_events_no_damage`), because a fatal event in a building-damaging hazard
  with no recorded damage is the under-counting signal the query looks for.

## Dependencies

> Every source the system loads, plus anything else it needs to run.

| Source | Where it comes from | Access and terms | Updates | Tables it feeds |
|---------------|---------------|---------------|---------------|---------------|
| GHCN-Daily station list and inventory (`ghcnd-stations.txt`, `ghcnd-inventory.txt`) | NOAA NCEI, <https://www.ncei.noaa.gov/pub/data/ghcn/daily/> | Public; no account needed | Daily | `stations`, `ghcn_inventory` |
| GHCN-Daily yearly observations (`by_year/<year>.csv.gz`) | NOAA NCEI, <https://www.ncei.noaa.gov/pub/data/ghcn/daily/by_year/> | Public; no account needed | Daily, with late corrections to past days | `ghcn_daily_5yrs` → `ghcn_daily_wide` (via the q02 transform; 2026 refreshed straight into `ghcn_daily_wide`) |
| Census Geocoder (coordinates → county) | U.S. Census Bureau API, <https://geocoding.geo.census.gov/geocoder/geographies/coordinates> | Public; no API key. We cap requests at 20 parallel threads to stay within its limits | On demand; geography changes rarely | `stations.fips` |
| NOAA Storm Events (details, fatalities, locations) | NOAA NCEI, <https://www.ncei.noaa.gov/pub/data/swdi/stormevents/csvfiles/> | Public; no account needed | Monthly; past years are re-issued as revised files (new `_c<date>` suffix) | `storm_details_10yr`, `storm_fatalities_10yr`, `storm_locations_10yr`, `storm_details_60yr` |
| NWS zone–county correlation file (`bp<date>.dbx`) | NWS GIS, <https://www.weather.gov/gis/ZoneCounty> | Public; no account needed | A few times a year, when zones are renumbered | `nws_zone_county` |
| Zillow Home Value Index (ZHVI), all homes, middle tier, smoothed and seasonally adjusted, by county | Zillow Research, <https://www.zillow.com/research/data/> (downloaded by hand) | Free for research use under Zillow's terms of use; cite Zillow | Monthly, mid-month | `zillow_county_monthly` |
| County population estimates (`co-est2025-alldata.csv`, vintage 2025) | U.S. Census Bureau Population Estimates Program, <https://www2.census.gov/programs-surveys/popest/datasets/> | Public domain; no account needed | Yearly (new vintage each spring) | `county_population` |
| American Community Survey 5-year table-based summary files | U.S. Census Bureau, <https://www2.census.gov/programs-surveys/acs/summary_file/> | Public domain; bulk files need no API key | Yearly (each December) | `acs_county` |

**Software and services**

- **Python 3.13** (3.11 or newer) and the pinned packages in `requirements.txt`:
  `course-db` (course connection helper), `psycopg[binary]`, `azure-identity`,
  `pandas`, `requests`, `matplotlib`, `seaborn`, `plotnine`, and the Jupyter packages
  Quarto uses to run Python (`ipykernel`, `nbclient`, `nbformat`, `pyyaml`).
- **Course PostgreSQL server** `mads_f26`, team schema `comet`, signed in with a CMU
  account through Microsoft Entra ID (no password; `az login --allow-no-subscriptions`
  helps if the browser sign-in fails). The schema has a 2 GB storage budget.
- **Quarto** to render `reports/report.qmd`.
- **Network access** from the machine running the loaders to the NOAA, Census, and NWS
  sites above. Zillow has no stable download link, so its CSV must be placed in
  `data/raw/Zillow/` by hand before `src/refresh_zillow.py` runs.
- **Order of loading:** `sql/schema.sql` first; then stations and inventory before the
  geocoder and the daily weather (`ghcn_daily_wide` has a foreign key to `stations`);
  then the q02 transform; the Storm Events, NWS zone, Zillow, Census, and ACS loads are
  independent of each other.

## Roles and authorizations

| Role | Who holds it | Can do |
|------------------------|------------------------|------------------------|
| `<team>_write` | The builders until Nov 23, then the receivers | Create and change tables in the team schema |
| `<team>_read` | The builders after Nov 23, and the TA | Read the team schema |

## Design decisions

> Three to five of your main choices, a short paragraph each: the choice, the
> alternative you rejected, and why.

*(example)* **Observations get their own table**, one row per station per date, rather
than one column per measurement type in a "long" table. Most client queries compare
temperature and precipitation on the same day, which a long table would turn into a
self-join. Enforced by `UNIQUE (station_id, date)`.

## Known issues and limitations

> Everything a receiver should know before trusting a result: proxy measures (named as
> proxies), limitations, and unfinished work. Be specific.

- *(example)* The current year is partial; compare it with earlier years only by month,
  and only for complete months.

---

## Database table: `stations` (example)

> One section per table.

|                   |                                                        |
|------------------------------------|------------------------------------|
| **Description**   | U.S. weather stations from the GHCN-Daily station list |
| **Row unit**      | One weather station                                    |
| **Primary key**   | `station_id`                                           |
| **Referenced by** | `observations.station_id`                              |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `station_id` | GHCN station ID, e.g. `USW00094823` | GHCN station list | TEXT | X |  |
| `name` | Station name | GHCN station list | TEXT |  |  |
| `state` | Two-letter state code; can be missing | GHCN station list | CHAR(2) |  |  |
| `lat` | Latitude | GHCN station list | DOUBLE PRECISION |  | degrees |
| `lon` | Longitude; negative in the U.S. | GHCN station list | DOUBLE PRECISION |  | degrees |
| `elevation` | Elevation; missing for some stations | GHCN station list | NUMERIC |  | meters |

## Program: `src/refresh.py` (example)

> One section per program.

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Pulls new observations and appends them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--start`, `--end` (exclusive), `--dry-run` |
| **Output** | Prints rows staged, inserted, and updated; adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** read the source rows for the date range.
2.  **Stage:** copy them into a temporary staging table.
3.  **Validate:** count duplicate station-dates, negative precipitation, `tmax` below `tmin`, and unknown stations. If any check fails, stop; the transaction rolls back and nothing changes.
4.  **Merge:** insert new rows and update changed ones, matched on `(station_id, date)`. An identical rerun changes nothing.
5.  **Log:** record the counts in `ingestion_runs`.

## Program: `src/refresh_zillow.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Pulls new monthly Zillow All Homes by County data and appends them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--start`, `--end` (exclusive), `--dry-run` |
| **Output** | Prints rows staged, inserted, and updated. E.g. "3070 rows staged, 0 inserted, 0 updated." Adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** read the source rows for the date range. It also creates a 5-character FIPS code from the state code and municipal code, converts the month columns into long-format rows, drops rows with NULL Zillow values, and rounds Zillow values to 2 decimal places to reflect dollar-and-cent digits.
2.  **Stage:** copy them into a temporary staging table.
3.  **Validate:** One row unit should be the Zillow Home Value Index (ZHVI) for all homes in one county for one month. So the queries look for two rows with the same region ID and observation date, NULL or negative Zillow values, non-5-digit FIPS codes, state codes that are not two characters, and missing keys. If any of the checks fail, the transaction aborts, and no changes are committed.
4.  **Merge:** insert new rows and update changed ones, matched on `(region_id, obs_date)`. An identical rerun changes nothing. It counts the number of rows that have been updated and the number of rows that have been inserted.
5.  **Log:** record the counts in `ingestion_runs` with the source name, rows staged, rows inserted, and rows updated.

## Program: `src/refresh_stations_inventory.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Pulls new daily GHCN station and inventory data and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--dry-run` |
| **Output** | Prints rows staged, inserted, and updated for `stations` and `ghcn_inventory`; adds a row for each file to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** read the `USW` and `USC` rows from `ghcnd-stations.txt` and `ghcnd-inventory.txt`.
2.  **Stage:** copy the rows into temporary `stage_stations` and `stage_inventory` tables.
3.  **Validate:** count duplicate stations, missing or invalid coordinates, duplicate station-elements, start years after end years, and inventory rows with unknown stations. If any check fails, the transaction rolls back and nothing changes.
4.  **Merge:** insert new rows and update changed ones: first in `stations` matched on `station_id`, and then in `ghcn_inventory` matched on `(station_id, element)`. If longitude and latitude values change, merge() resets FIPS to NULL so that the API geocoder can give the new FIPS code. An identical rerun changes nothing.
5.  **Log:** record the counts for both files in `ingestion_runs`.

## Program: `src/refresh_census.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Pulls yearly US Census county population estimates and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--csv`, `--start-year`, `--end-year` (inclusive), `--dry-run` |
| **Output** | Prints rows staged, inserted, and updated; adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** read the Census CSV (default `data/raw/Census/co-est2025-alldata.csv`), filter for county-level rows (`SUMLEV == 50`), build a 5-digit FIPS code from the state and county codes, and convert the `POPESTIMATE<YYYY>` columns in the year range into long-format rows.
2.  **Stage:** copy the rows into a temporary `stage_county_population` table.
3.  **Validate:** count duplicate `(fips, obs_year)` keys, invalid 5-digit FIPS codes, missing or out-of-range years (before 1790 or after 2100), missing state or county names, and missing or negative population values. If any check fails, stop; the transaction rolls back and nothing changes.
4.  **Merge:** insert new rows and update changed ones in `county_population`, matched on `(fips, obs_year)`. An identical rerun changes nothing.
5.  **Log:** record the source name and counts in `ingestion_runs`.

## Program: `src/refresh_ghcn_daily.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Downloads 2026 daily GHCN weather observations, pivots them to wide format, and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--start`, `--end` (exclusive), `--skip-download`, `--dry-run` |
| **Output** | Prints wide rows staged, inserted, and updated; adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** download `2026.csv.gz` from NOAA (unless `--skip-download` is set), then read the file for `USW` and `USC` stations, target elements (`PRCP`, `TMAX`, `TMIN`, `SNOW`, `WT03`, `WT05`, `WSF5`), empty quality flags, and dates in `[start, end)`.
2.  **Stage:** copy the long-format rows into a temporary `stage_ghcn_long` table, then pivot them by `(station_id, obs_date)` into a temporary `stage_ghcn_wide` table.
3.  **Validate:** count duplicate `(station_id, obs_date)` rows, dates outside 2026, negative precipitation, negative snowfall, `tmax` below `tmin`, and unknown stations not in `stations`. If any check fails, stop; the transaction rolls back and nothing changes.
4.  **Merge:** insert new rows and update changed ones in `ghcn_daily_wide`, matched on `(station_id, obs_date)`. An identical rerun changes nothing.
5.  **Log:** record the source URL and counts in `ingestion_runs`.

## Program: `src/load_zillow.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Performs a full truncate-and-load of monthly Zillow All Homes by County data from 2021 onward |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load (superseded by `src/refresh_zillow.py`) |
| **Parameters** | None (uses hardcoded `comet` schema and CSV path) |
| **Output** | Prints rows prepared and loaded into `zillow_county_monthly` |

**Pseudocode**

1.  **Fetch:** read `data/raw/Zillow/County_zhvi_uc_sfrcondo_tier_0.33_0.67_sm_sa_month.csv`, build a 5-digit FIPS code from `StateCodeFIPS` and `MunicipalCodeFIPS`, convert the monthly columns into long-format rows, drop rows with missing Zillow values, round values to 2 decimal places, and filter for dates from `2021-01-01` onward.
2.  **Truncate:** delete all existing rows in `zillow_county_monthly`.
3.  **Load:** bulk-copy the prepared rows directly into `zillow_county_monthly` via `COPY FROM STDIN` without staging, validation checks, or logging to `ingestion_runs`.

## Program: `src/load_census.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Performs a full truncate-and-load of 2021–2025 US Census county population estimates into `comet.county_population` |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load (superseded by `src/refresh_census.py`) |
| **Parameters** | None (uses hardcoded `comet` schema and `data/raw/Census/co-est2025-alldata.csv`) |
| **Output** | Prints rows prepared and rows loaded into `comet.county_population` |

**Pseudocode**

1.  **Fetch:** read `data/raw/Census/co-est2025-alldata.csv` with `latin-1` encoding, filter for county-level rows (`SUMLEV == 50`), build a 5-digit FIPS code from `STATE` and `COUNTY`, convert `POPESTIMATE2021` through `POPESTIMATE2025` columns into long-format rows, and extract the integer year.
2.  **Truncate:** delete all existing rows in `comet.county_population`.
3.  **Load:** bulk-copy the prepared rows directly into `comet.county_population` via `COPY FROM STDIN` without staging, validation checks, or logging to `ingestion_runs`.

## Program: `src/load_csv.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Loads NOAA Storm Events CSV and CSV.GZ files into 10-year and 60-year tables while skipping duplicate keys |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load |
| **Parameters** | None (uses hardcoded `comet` schema and `TABLES` mapping covering 2016–2025 for 10-year tables and 1966–2025 for `storm_details_60yr`) |
| **Output** | Prints table name, year, and count of new rows inserted after each file commits |

**Pseudocode**

1.  **Fetch:** find the single matching `StormEvents_<folder>-ftp_*_d<year>_c*.csv*` file in `data/raw/<Folder>` for each table and year (raising an error if zero or multiple files match), and read the header row to get lowercase column names.
2.  **Stage:** create a temporary `stage` table matching the target table's columns and bulk-copy the CSV or `.csv.gz` file into it via `COPY FROM STDIN`.
3.  **Load:** insert rows from `stage` into the target table using `ON CONFLICT DO NOTHING` to skip duplicate keys, commit the transaction after each file, and print the count of new rows without running validation checks or logging to `ingestion_runs`.

## Program: `src/load_geocoder_api.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Looks up missing 5-digit county FIPS codes for weather stations via the U.S. Census Geocoder API and updates `comet.stations` |
| **Type** | Python script (API enrichment / update) |
| **Status** | Initial load |
| **Parameters** | None (uses hardcoded `comet` schema and `MAX_WORKERS = 20`) |
| **Output** | Prints total stations queried, progress every 2,500 stations, and the count of station FIPS records updated |

**Pseudocode**

1.  **Fetch:** add the `fips` column to `comet.stations` if it does not exist, then query all stations where `fips` is `NULL` and both `lat` and `lon` are present.
2.  **Geocode:** send parallel HTTP GET requests across 20 worker threads to the U.S. Census Geocoder coordinates endpoint using each station's longitude (`x`) and latitude (`y`) to extract the 5-digit county `GEOID` (or `STATE` + `COUNTY`).
3.  **Update:** batch-update `comet.stations` with the resolved FIPS codes using `executemany`.

## Program: `src/load_ghcn_daily.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Performs a full truncate-and-load of filtered GHCN daily weather observations from local CSV and CSV.GZ files into `ghcn_daily_5yrs` |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load |
| **Parameters** | None (uses hardcoded `comet` schema and `data/raw/GHCN` directory) |
| **Output** | Prints rows loaded per file and total rows loaded across all files |

**Pseudocode**

1.  **Truncate:** delete all existing rows in `ghcn_daily_5yrs` inside a single transaction.
2.  **Filter and Stream:** loop through all `.csv` and `.csv.gz` files in `data/raw/GHCN`, keeping only rows that start with `USW` or `USC`, match target weather elements (`PRCP`, `TMAX`, `TMIN`, `SNOW`, `WT03`, `WT05`, `WSF5`), and have an empty quality flag.
3.  **Load:** stream the filtered lines directly into `ghcn_daily_5yrs` via `COPY FROM STDIN` without a staging table, validation checks, or logging to `ingestion_runs` (rolling back the entire load if any file fails).

## Program: `src/load_stations_and_inventory.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Performs a full truncate-and-load of `USW` and `USC` station metadata and inventory records into `stations` and `ghcn_inventory` |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load (superseded by `src/refresh_stations_inventory.py`) |
| **Parameters** | None (uses hardcoded `comet` schema and fixed-width `.txt` files in `data/raw/GHCN`) |
| **Output** | Prints rows loaded into `stations` and rows loaded into `ghcn_inventory` |

**Pseudocode**

1.  **Truncate:** clear `stations` and `ghcn_inventory` using `TRUNCATE TABLE ... CASCADE`.
2.  **Load Stations:** read fixed-width columns (`station_id`, `name`, `state`, `lat`, `lon`, `elevation`) for `USW` and `USC` lines in `ghcnd-stations.txt` and bulk-copy them directly into `stations` via `COPY FROM STDIN` first so foreign key references exist.
3.  **Load Inventory:** read fixed-width columns (`station_id`, `lat`, `lon`, `element`, `first_year`, `last_year`) for `USW` and `USC` lines in `ghcnd-inventory.txt` and bulk-copy them directly into `ghcn_inventory` via `COPY FROM STDIN` without staging, validation checks, or logging to `ingestion_runs`.

## Query: `q01-rainy-days-by-station` (example)

> One section per client query.

|  |  |
|------------------------------------|------------------------------------|
| **Client question** | Which Pennsylvania stations reported rain on the most days in September 2025? |
| **Row unit** | One station |
| **Test** | `sql/tests/t01-rainy-days-match.sql` |

| Field | Description | Source |
|---|---|---|
| `station_id` | Station ID | `stations` |
| `name` | Station name | `stations` |
| `rainy_days` | Days with precipitation above 0 | `observations` |

## Query: `01_transform_ghcn_wide.sql`

> Note: This script is a table transformation rather than a client `SELECT` query. It pivots raw long-format observations from `ghcn_daily_5yrs` into the year-partitioned `ghcn_daily_wide` table (2021–2026) and truncates `ghcn_daily_5yrs`.

|  |  |
|------------------------------------|------------------------------------|
| **Client question** | N/A (builds the `ghcn_daily_wide` table for downstream queries) |
| **Row unit** | One station on one day |
| **Test** | None |

| Field | Description | Source |
|--------------|---------------------------------|----------------|
| `station_id` | Weather station ID | `ghcn_daily_5yrs` |
| `obs_date` | Observation date | `ghcn_daily_5yrs` |
| `tmax` | Daily maximum temperature (`TMAX`) | `ghcn_daily_5yrs` |
| `tmin` | Daily minimum temperature (`TMIN`) | `ghcn_daily_5yrs` |
| `prcp` | Daily precipitation (`PRCP`) | `ghcn_daily_5yrs` |
| `snow` | Daily snowfall (`SNOW`) | `ghcn_daily_5yrs` |
| `wt03` | Thunder indicator (`WT03`) | `ghcn_daily_5yrs` |
| `wt05` | Hail indicator (`WT05`) | `ghcn_daily_5yrs` |
| `wsf5` | Fastest 5-second wind speed (`WSF5`) | `ghcn_daily_5yrs` |

## Query: `02_production_script.sql`

|  |  |
|------------------------------------|------------------------------------|
| **Client question** | How does severe weather exposure (e.g., hail) vary by season across targeted regions, and what are the implications for seasonal asset pricing? |
| **Row unit** | One state in one season of one year (2021–2025) |
| **Test** | None |

| Field | Description | Source |
|--------------|---------------------------------|----------------|
| `state_name` | State name | `county_population` |
| `obs_year` | Observation year (2021–2025) | `ghcn_daily_wide`, `county_population`, `zillow_county_monthly` |
| `season` | Meteorological season (`1_Winter`, `2_Spring`, `3_Summer`, `4_Fall`) | `ghcn_daily_wide`, `zillow_county_monthly` |
| `total_state_population` | Total state population across counties with weather stations | `county_population` |
| `hail_person_days` | Population-weighted average hail days per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `thunder_person_days` | Population-weighted average thunderstorm days per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `wind_person_days` | Population-weighted average high-wind days (>= 20.0 m/s) per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `rain_person_days` | Population-weighted average heavy rain days (>= 25.4 mm) per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `snow_person_days` | Population-weighted average heavy snow days (>= 100 mm) per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `total_person_days` | Population-weighted average unique severe weather days per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `hail_dollar_days` | Property-value-weighted average hail days in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `thunder_dollar_days` | Property-value-weighted average thunderstorm days in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `wind_dollar_days` | Property-value-weighted average high-wind days (>= 20.0 m/s) in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `rain_dollar_days` | Property-value-weighted average heavy rain days (>= 25.4 mm) in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `snow_dollar_days` | Property-value-weighted average heavy snow days (>= 100 mm) in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `total_dollar_days` | Property-value-weighted average compound severe weather hazard events in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |