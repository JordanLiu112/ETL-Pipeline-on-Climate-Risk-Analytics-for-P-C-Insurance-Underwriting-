------------------------------------------------------------------------

editor_options: markdown: wrap: 72 ---

# Technical specification: [system name]

> **What goes here:** the design of your system, in the format professional data teams use for a technical specification. Fill in every section. Repeat the table, program, and query sections once for each table, program, and client query. The examples come from the shared course weather data; replace them, and delete these notes before you tag `handoff`. Keep this document in step with `sql/schema.sql` and `src/`.

## Document header

|  |  |
|----|----|
| **Document name** | TS\_[team]\_[system], e.g. TS_dasher_storm-exposure |
| **Authors** |  |
| **Created on** |  |
| **Repository** | [GitHub link] |
| **Knowledge transfer log** | [`docs/kt-log.md`](kt-log.md) |

## Sign-offs

| Role                         | Name | Date |
|------------------------------|------|------|
| Builders (development)       |      |      |
| Receivers (taking ownership) |      |      |

## Revision history

| Author | Reason for revision | Version | Date | Git tag or commit |
|--------|---------------------|---------|------|-------------------|
|        | Initial authoring   | 1.0     |      | `handoff`         |
|        |                     |         |      |                   |

## Objects list

> Every file a receiver needs to run or change the system.

| Object | Type | Description |
|----|----|----|
| `sql/schema.sql` | SQL script | Creates every table, key, and constraint |
| `src/refresh.py` | Program | Inbound interface: pulls new data and appends it safely |
| `src/report.py` | Program | Client report that takes parameters |
| `sql/queries/` | Queries | Client query library |
| `sql/tests/` | Tests | Checks that return zero rows when the data and queries are right |
| `reports/report.qmd` | Report | Part II report and visualizations |

## High-level technical overview

> One paragraph: what the system does for the client, and how. Then your **scope**, one of your most important design decisions: which sources, which region, how many years, what's out of scope, and why.

*(example)* The system loads daily station weather for Pennsylvania and serves queries on rainfall and temperature extremes. **Scope:** GHCN-Daily stations in Pennsylvania, 2025 to the present. Out of scope: other states (not needed for the client's question) and snowfall (too often missing in this extract).

## Process flow diagram

> How data move from the sources to the client. Replace the example with your own; Mermaid diagrams like this one display on GitHub.

``` mermaid
flowchart LR
    subgraph Sources["1. External Sources & Raw Files (data/raw/)"]
        S1["NOAA GHCN-Daily\n(ghcnd-stations.txt, ghcnd-inventory.txt,\n2021–2026 .csv.gz)"]
        S2["U.S. Census Geocoder API\n(geocoding.geo.census.gov)"]
        S3["NOAA Storm Events\n(Details, Fatalities, Locations\n1966–2025 .csv.gz)"]
        S4["Zillow ZHVI & Census Pop\n(County_zhvi_*.csv,\nco-est2025-alldata.csv)"]
        S5["Census ACS 5-Yr & NWS GIS\n(acsdt5y*.dat, bp*.dbx)"]
    end

    subgraph Ingest["2. Initial Loaders & Incremental Refresh Scripts"]
        L1["load_stations_and_inventory.py\n& refresh_stations_and_inventory.py"]
        L2["load_geocoder_api.py\n(20-thread lat/lon -> FIPS)"]
        L3["load_ghcn_daily_2.py (2021–2026)\n& refresh_ghcn_daily.py (2026)"]
        L4["load_csv.py & refresh_NOAA.py\n(10yr + optional 60yr details)"]
        L5["load_zillow.py & refresh_zillow.py\n(Melt monthly dates -> long)"]
        L6["load_census.py & refresh_census.py\n(Melt POPESTIMATE -> long)"]
        L7["load_acs.py & load_nws_zones.py\n(Download & stage counties/zones)"]
        STG[("Staging & Temp Tables\n(ghcn_daily_5yrs, stage_ghcn_long/wide,\nstage_stations/inventory, stage_noaa_*,\nstage_zillow/county_population/acs)")]
    end

    subgraph Validate["3. Validation & Integrity Gate"]
        V{"Staging Checks & Constraints\n(Duplicate/NULL keys, valid FIPS,\ntmax >= tmin, prcp/snow >= 0,\nforeign key & year/range checks)"}
        ERR["Stop & Roll Back\n(All-or-nothing transaction)"]
    end

    subgraph Trusted["4. Trusted PostgreSQL Schema (comet)"]
        T1[("stations & ghcn_inventory")]
        T2[("ghcn_daily_wide\n(Partitioned 2021–2026)")]
        T3[("storm_details_60yr / 10yr,\nstorm_fatalities_10yr,\nstorm_locations_10yr")]
        T4[("zillow_county_monthly &\ncounty_population")]
        T5[("acs_county &\nnws_zone_county")]
        T6[("state_seasonal_weather_exposure\n(02_production_script.sql)")]
        RUN[("ingestion_runs\n(Audit log)")]
    end

    subgraph Client["5. Analytical Queries & Client Reports"]
        Q1["q01-flood-property-damage.sql\n& report_noaa.py\n(2016–2020 vs 2021–2025 floods)"]
        Q2["02_production_script.sql\n& r02-report-exposure.py\n(Seasonal hazard & pricing index)"]
        Q3["q03-billion-dollar-events-by-decade.sql\n(1960s–2020s $1B+ storm trends)"]
        Q4["q04-damage-vs-fatalities-by-hazard.sql\n(Under-counted property damage)"]
    end

    S1 --> L1 & L3 --> STG
    S3 --> L4 --> STG
    S4 --> L5 & L6 --> STG
    S5 --> L7 --> STG

    STG -->|"01_transform_ghcn_wide.sql\n& ON CONFLICT UPSERT"| V
    V -->|"Fail"| ERR
    V -->|"Pass"| T1 & T2 & T3 & T4 & T5
    V -->|"Pass"| RUN

    T1 <-->|"Resolve NULL FIPS"| L2
    S2 --> L2

    T3 --> Q1
    T1 & T2 & T4 --> T6 --> Q2
    T3 --> Q3
    T3 & T5 --> Q4
```

## ER diagram

> Every table, its primary and foreign keys, and how the tables relate. Once your tables exist, compare it with VS Code's **Visualize Schema** on your team's schema: every line here should match a foreign key there.

``` mermaid
erDiagram
    STATIONS ||--o{ GHCN_INVENTORY : "has inventory"
    STATIONS ||--o{ OBSERVATIONS : "records"
    STATIONS ||--o{ GHCN_DAILY_WIDE : "records"
    STORM_DETAILS_10YR ||--o{ STORM_FATALITIES_10YR : "has fatalities"
    STORM_DETAILS_10YR ||--o{ STORM_LOCATIONS_10YR : "has locations"

    STATIONS {
        text station_id PK
        text name
        char state
        varchar fips
        double_precision lat
        double_precision lon
        numeric elevation
    }

    GHCN_INVENTORY {
        text station_id PK, FK
        text element PK
        double_precision lat
        double_precision lon
        integer first_year
        integer last_year
    }

    OBSERVATIONS {
        bigint obs_id PK
        text station_id FK
        date date
        numeric tmax
        numeric tmin
        numeric precip
    }

    GHCN_DAILY_WIDE {
        varchar station_id PK, FK
        date obs_date PK
        integer tmax
        integer tmin
        integer prcp
        integer snow
        integer wt03
        integer wt05
        integer wsf5
    }

    GHCN_DAILY_5YRS {
        varchar station_id PK
        date obs_date PK
        varchar element PK
        integer value
        varchar m_flag
        varchar q_flag
        varchar s_flag
        varchar obs_time
    }

    STATE_SEASONAL_WEATHER_EXPOSURE {
        text state_name PK
        integer obs_year PK
        text season PK
        bigint total_state_population
        numeric hail_person_days
        numeric thunder_person_days
        numeric wind_person_days
        numeric rain_person_days
        numeric snow_person_days
        numeric total_person_days
        numeric hail_dollar_days
        numeric thunder_dollar_days
        numeric wind_dollar_days
        numeric rain_dollar_days
        numeric snow_dollar_days
        numeric total_dollar_days
    }

    STORM_DETAILS_60YR {
        bigint event_id PK
        bigint episode_id
        integer begin_yearmonth
        integer begin_day
        text begin_time
        integer end_yearmonth
        integer end_day
        text end_time
        text state
        text state_fips
        integer year
        text month_name
        text event_type
        text cz_type
        text cz_fips
        text cz_name
        text wfo
        text begin_date_time
        text cz_timezone
        text end_date_time
        integer injuries_direct
        integer injuries_indirect
        integer deaths_direct
        integer deaths_indirect
        text damage_property
        text damage_crops
        text source
        text magnitude
        text magnitude_type
        text flood_cause
        text category
        text tor_f_scale
        text tor_length
        text tor_width
        text tor_other_wfo
        text tor_other_cz_state
        text tor_other_cz_fips
        text tor_other_cz_name
        text begin_range
        text begin_azimuth
        text begin_location
        text end_range
        text end_azimuth
        text end_location
        double_precision begin_lat
        double_precision begin_lon
        double_precision end_lat
        double_precision end_lon
        text episode_narrative
        text event_narrative
        text data_source
    }

    STORM_DETAILS_10YR {
        bigint event_id PK
        bigint episode_id
        integer begin_yearmonth
        integer begin_day
        text begin_time
        integer end_yearmonth
        integer end_day
        text end_time
        text state
        text state_fips
        integer year
        text month_name
        text event_type
        text cz_type
        text cz_fips
        text cz_name
        text wfo
        text begin_date_time
        text cz_timezone
        text end_date_time
        integer injuries_direct
        integer injuries_indirect
        integer deaths_direct
        integer deaths_indirect
        text damage_property
        text damage_crops
        text source
        text magnitude
        text magnitude_type
        text flood_cause
        text category
        text tor_f_scale
        text tor_length
        text tor_width
        text tor_other_wfo
        text tor_other_cz_state
        text tor_other_cz_fips
        text tor_other_cz_name
        text begin_range
        text begin_azimuth
        text begin_location
        text end_range
        text end_azimuth
        text end_location
        double_precision begin_lat
        double_precision begin_lon
        double_precision end_lat
        double_precision end_lon
        text episode_narrative
        text event_narrative
        text data_source
    }

    STORM_FATALITIES_10YR {
        bigint fatality_id PK
        bigint event_id FK
        integer fat_yearmonth
        integer fat_day
        text fat_time
        text fatality_type
        text fatality_date
        integer fatality_age
        text fatality_sex
        text fatality_location
        integer event_yearmonth
    }

    STORM_LOCATIONS_10YR {
        bigint event_id PK, FK
        integer location_index PK
        integer yearmonth
        bigint episode_id
        numeric range
        text azimuth
        text location
        double_precision latitude
        double_precision longitude
        text lat2
        text lon2
    }

    ZILLOW_COUNTY_MONTHLY {
        integer region_id PK
        date obs_date PK
        varchar fips
        text region_name
        char state
        text metro
        integer size_rank
        numeric zhvi
    }

    COUNTY_POPULATION {
        varchar fips PK
        integer obs_year PK
        text state_name
        text county_name
        integer population
    }

    ACS_COUNTY {
        varchar fips PK
        integer acs_year PK
        integer population
        integer population_moe
        integer median_home_value
        integer median_home_value_moe
    }

    NWS_ZONE_COUNTY {
        date vintage PK
        char state_fips PK
        integer zone PK
        varchar fips PK
        char state_abbr
        text zone_name
        text cwa
        text county_name
    }

    INGESTION_RUNS {
        bigint run_id PK
        timestamptz started_at
        text source
        integer rows_staged
        integer rows_inserted
        integer rows_updated
    }
```

## Assumptions

- *(example)* The GHCN-Daily yearly files are reachable from the course server.
- *(example)* A station with no observation row on a date is treated as not reporting, not as a dry day.

## Dependencies

> Every source the system loads, plus anything else it needs to run.

| Source | Where it comes from | Access and terms | Updates | Tables it feeds |
|----|----|----|----|----|
| GHCN-Daily (example) | NOAA NCEI, <https://www.ncei.noaa.gov/products/land-based-station/global-historical-climatology-network-daily> | Public; no account needed | Daily, with late corrections | `stations`, `observations` |

- *(example)* Python 3.13 and the packages in `requirements.txt`; the course server `mads_f26`.

## Roles and authorizations

| Role | Who holds it | Can do |
|----|----|----|
| `<team>_write` | The builders until Nov 23, then the receivers | Create and change tables in the team schema |
| `<team>_read` | The builders after Nov 23, and the TA | Read the team schema |

## Design decisions

> Three to five of your main choices, a short paragraph each: the choice, the alternative you rejected, and why.

*(example)* **Observations get their own table**, one row per station per date, rather than one column per measurement type in a "long" table. Most client queries compare temperature and precipitation on the same day, which a long table would turn into a self-join. Enforced by `UNIQUE (station_id, date)`.

## Known issues and limitations

> Everything a receiver should know before trusting a result: proxy measures (named as proxies), limitations, and unfinished work. Be specific.

- *(example)* The current year is partial; compare it with earlier years only by month, and only for complete months.

------------------------------------------------------------------------

## Database table: `stations` (example)

> One section per table.

|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | U.S. weather stations from the GHCN-Daily station list |
| **Row unit**      | One weather station                                    |
| **Primary key**   | `station_id`                                           |
| **Referenced by** | `observations.station_id`                              |

| Field | Description | Data source | Data type | Key | Units |
|----|----|----|----|----|----|
| `station_id` | GHCN station ID, e.g. `USW00094823` | GHCN station list | TEXT | X |  |
| `name` | Station name | GHCN station list | TEXT |  |  |
| `state` | Two-letter state code; can be missing | GHCN station list | CHAR(2) |  |  |
| `lat` | Latitude | GHCN station list | DOUBLE PRECISION |  | degrees |
| `lon` | Longitude; negative in the U.S. | GHCN station list | DOUBLE PRECISION |  | degrees |
| `elevation` | Elevation; missing for some stations | GHCN station list | NUMERIC |  | meters |

## Program: `src/refresh.py` (example)

> One section per program.

|  |  |
|----|----|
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
|----|----|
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
5.  **Log:** record the refresh in `ingestion_runs` with the source name and the numbers of rows staged, rows inserted, and rows updated.

## Program: `src/refresh_stations_and_inventory.py`

|  |  |
|----|----|
| **Description** | Pulls new daily GHCN station and inventory data and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--dry-run`, `--skip-download` |
| **Output** | Prints rows staged, inserted, and updated for `stations` and `ghcn_inventory`; adds a row for each file to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** download `ghcnd-stations.txt` and `ghcnd-inventory.txt` (unless `--skip-download` is passed), read the files for `USW` and `USC` stations.
2.  **Stage:** copy the rows into temporary `stage_stations` and `stage_inventory` tables.
3.  **Validate:** count duplicate stations, missing or invalid coordinates, duplicate station-elements, start years after end years, and inventory rows with unknown stations. If any check fails, the transaction rolls back and nothing changes.
4.  **Merge:** insert new rows and update changed ones: first in `stations` matched on `station_id`, and then in `ghcn_inventory` matched on `(station_id, element)`. If longitude and latitude values change, merge() resets FIPS to NULL so that calling `load_geocoder_api.py` can assign a new FIPS code. An identical rerun changes nothing.
5.  **Log:** record the refresh for both files in `ingestion_runs` and the numbers of rows staged, inserted, and updated.

## Program: `src/refresh_census.py`

|  |  |
|----|----|
| **Description** | Pulls yearly US Census county population estimates and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--csv`, `--start-year`, `--end-year` (inclusive), `--dry-run` |
| **Output** | Prints rows staged, inserted, and updated; adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** read the census CSV, filter for county-level rows, build a 5-digit FIPS code from the state and county codes, and convert the wide-format `POPESTIMATE<YYYY>` columns into long-format rows.
2.  **Stage:** copy the rows into a temporary staging table `stage_county_population`.
3.  **Validate:** check staging table for duplicate `(fips, obs_year)` keys, invalid 5-digit FIPS codes, missing or out-of-range years, missing state or county names, and missing or negative population values. If any check fails, roll back the entire transaction so that nothing changes.
4.  **Merge:** insert new rows and update changed ones in `county_population`, matched on `(fips, obs_year)`. Running the refresh again changes nothing.
5.  **Log:** record the refresh and counts of staged, inserted, and updated rows in `ingestion_runs`.

## Program: `src/refresh_ghcn_daily.py`

> Note: This script refreshes the wide-format table `ghcn_daily_wide`, not the long-format table `ghcn_daily_5yrs`.

|  |  |
|----|----|
| **Description** | Downloads 2026 daily GHCN weather observations, pivots them to wide format, and upserts them safely into `ghcn_daily_wide` |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--start`, `--end` (exclusive), `--skip-download`, `--dry-run` |
| **Output** | Prints wide rows staged, inserted, and updated; adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** download `2026.csv.gz` from NOAA (unless `--skip-download` is set), read the file for rows with `USW` and `USC` stations, target elements (`PRCP`, `TMAX`, `TMIN`, `SNOW`, `WT03`, `WT05`, `WSF5`), empty quality flags, and dates in `[start, end)`.
2.  **Stage:** copy the long-format rows into a temporary `stage_ghcn_long` table, then pivot them by `(station_id, obs_date)` into a temporary `stage_ghcn_wide` table.
3.  **Validate:** check staging table for duplicate `(station_id, obs_date)` rows, dates outside 2026, negative precipitation, negative snowfall, and unknown stations not in `stations`. If any check fails, roll back the entire transaction so that nothing changes.
4.  **Merge:** insert new rows and update changed ones in `ghcn_daily_wide`, matched on `(station_id, obs_date)`. Running the refresh again changes nothing.
5.  **Log:** record the source name and counts of staged, inserted, and updated rows in `ingestion_runs`.

## Program: `src/load_zillow.py`

|  |  |
|----|----|
| **Description** | Performs a full truncate-and-load of monthly Zillow All Homes by County data from 2021 onward |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load (superseded by `src/refresh_zillow.py`) |
| **Parameters** | None (uses hardcoded `comet` schema and CSV path) |
| **Output** | Prints rows prepared and loaded into `zillow_county_monthly` |

**Pseudocode**

1.  **Fetch:** read the Zillow CSV, build 5-digit FIPS codes from state codes and municipal codes, convert the monthly columns into long-format rows, drop rows with missing Zillow values, round values to 2 decimal places, and filter for dates from `2021-01-01` onward.
2.  **Truncate:** delete all existing rows in `zillow_county_monthly`.
3.  **Load:** bulk-copy the prepared rows directly into `zillow_county_monthly` via `COPY FROM STDIN`.

## Program: `src/load_census.py`

|  |  |
|----|----|
| **Description** | Performs a full truncate-and-load of 2021–2025 US Census county population estimates into `comet.county_population` |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load (superseded by `src/refresh_census.py`) |
| **Parameters** | None (uses hardcoded `comet` schema and `data/raw/Census/co-est2025-alldata.csv`) |
| **Output** | Prints rows prepared and rows loaded into `comet.county_population` |

**Pseudocode**

1.  **Fetch:** read the census CSV, filter for county-level rows, build 5-digit FIPS codes from state and municipal codes, and convert the yearly columns into long-format rows.
2.  **Truncate:** drop all existing rows in `comet.county_population`.
3.  **Load:** bulk-copy the prepared rows directly into `comet.county_population` via `COPY FROM STDIN`.

## Program: `src/load_geocoder_api.py`

|  |  |
|----|----|
| **Description** | Matches 5-digit county FIPS codes to the latitude and longitude of weather stations in `comet.stations` via the U.S. Census Geocoder API |
| **Type** | Python script (API update) |
| **Status** | Initial load and refresh |
| **Parameters** | None (uses hardcoded `comet` schema) |
| **Output** | Prints total stations queried, progress every 2,500 stations, and the count of FIPS codes matched or updated. |

**Pseudocode**

1.  **Fetch:** add the FIPS code column to `comet.stations` if it does not already exist, then query all stations where FIPS is NULL and longitude and latitude have values.
2.  **Geocode:** send parallel requests across 20 worker threads to the U.S. Census Geocoder coordinates endpoint using each station's longitude and latitude to extract the 5-digit FIPS code.
3.  **Update:** update `comet.stations` with the FIPS codes using `executemany`.

## Program: `src/load_ghcn_daily.py`

|  |  |
|----|----|
| **Description** | Performs a full truncate-and-load of filtered GHCN daily weather observations from local CSV and CSV.GZ files into `ghcn_daily_5yrs` |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load |
| **Parameters** | None (uses hardcoded `comet` schema and `data/raw/GHCN` directory) |
| **Output** | Prints rows loaded per file and total rows loaded across all files |

**Pseudocode**

1.  **Truncate:** delete all existing rows in `ghcn_daily_5yrs` inside a single transaction.
2.  **Filter and Stream:** loop through all `.csv` and `.csv.gz` files in `data/raw/GHCN`, keeping only rows that start with `USW` or `USC`, match target weather elements (`PRCP`, `TMAX`, `TMIN`, `SNOW`, `WT03`, `WT05`, `WSF5`), and have an empty quality flag.
3.  **Load:** stream the filtered rows directly into `ghcn_daily_5yrs` via `COPY FROM STDIN`. Roll back the entire load if any step fails.

## Program: `src/load_stations_and_inventory.py`

|  |  |
|----|----|
| **Description** | Performs a full truncate-and-load of `USW` and `USC` station metadata and inventory records into `stations` and `ghcn_inventory` |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load (superseded by `src/refresh_stations_inventory.py`) |
| **Parameters** | None (uses hardcoded `comet` schema and `.txt` files in `data/raw/GHCN`) |
| **Output** | Prints rows loaded into `stations` and rows loaded into `ghcn_inventory` |

**Pseudocode**

1.  **Truncate:** clear `stations` and `ghcn_inventory` using `TRUNCATE TABLE ... CASCADE`.
2.  **Load Stations:** read columns (`station_id`, `name`, `state`, `lat`, `lon`, `elevation`) for `USW` and `USC` rows in `ghcnd-stations.txt` and bulk-copy them directly into `stations` first via `COPY FROM STDIN`. Bulk-copy into `ghcn_inventory` second, since `ghcn_inventory` has a foreign key on `station_id`.
3.  **Load Inventory:** read columns (`station_id`, `lat`, `lon`, `element`, `first_year`, `last_year`) for `USW` and `USC` rows in `ghcnd-inventory.txt` and bulk-copy them directly into `ghcn_inventory` via `COPY FROM STDIN`.

## Query: `q01-rainy-days-by-station` (example)

> One section per client query.

|  |  |
|----|----|
| **Client question** | Which Pennsylvania stations reported rain on the most days in September 2025? |
| **Row unit** | One station |
| **Test** | `sql/tests/t01-rainy-days-match.sql` |

| Field        | Description                     | Source         |
|--------------|---------------------------------|----------------|
| `station_id` | Station ID                      | `stations`     |
| `name`       | Station name                    | `stations`     |
| `rainy_days` | Days with precipitation above 0 | `observations` |

## Query: `01_transform_ghcn_wide.sql`

> Note: This script is a table transformation that helps answer client query 2. It pivots the raw long-format data from `ghcn_daily_5yrs` into the wide-format `ghcn_daily_wide` table (2021–2026) and truncates `ghcn_daily_5yrs` to save storage. Run this script to build `ghcn_daily_wide` before running `refresh_ghcn_daily.py`

|  |  |
|----|----|
| **Client question** | How does severe weather exposure (e.g., hail) vary by season across targeted regions, and what are the implications for seasonal asset pricing? |
| **Row unit** | One station on one day |
| **Test** | None |

| Field        | Description                          | Source            |
|--------------|--------------------------------------|-------------------|
| `station_id` | Weather station ID                   | `ghcn_daily_5yrs` |
| `obs_date`   | Observation date                     | `ghcn_daily_5yrs` |
| `tmax`       | Daily maximum temperature (`TMAX`)   | `ghcn_daily_5yrs` |
| `tmin`       | Daily minimum temperature (`TMIN`)   | `ghcn_daily_5yrs` |
| `prcp`       | Daily precipitation (`PRCP`)         | `ghcn_daily_5yrs` |
| `snow`       | Daily snowfall (`SNOW`)              | `ghcn_daily_5yrs` |
| `wt03`       | Thunder indicator (`WT03`)           | `ghcn_daily_5yrs` |
| `wt05`       | Hail indicator (`WT05`)              | `ghcn_daily_5yrs` |
| `wsf5`       | Fastest 5-second wind speed (`WSF5`) | `ghcn_daily_5yrs` |

## Queries: `02_production_script.sql`, `03_data_visualization.sql`

|  |  |
|----|----|
| **Client question** | How does severe weather exposure (e.g., hail) vary by season across targeted regions, and what are the implications for seasonal asset pricing? |
| **Row unit** | One state in one season of one year (2021–2025) |
| **Test** | None |

| Field | Description | Source |
|----|----|----|
| `state_name` | State name | `county_population` |
| `obs_year` | Observation year (2021–2025) | `ghcn_daily_wide`, `county_population`, `zillow_county_monthly` |
| `season` | Season (Winter, Spring, Summer, Fall) | `ghcn_daily_wide`, `zillow_county_monthly` |
| `total_state_population` | Total state population across counties with weather stations | `county_population` |
| `hail_person_days` | Population-weighted average hail days per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `thunder_person_days` | Population-weighted average thunderstorm days per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `wind_person_days` | Population-weighted average high-wind days (\>= 20.0 m/s) per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `rain_person_days` | Population-weighted average heavy rain days (\>= 25.4 mm) per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `snow_person_days` | Population-weighted average heavy snow days (\>= 100 mm) per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `total_person_days` | Population-weighted average unique severe weather days per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `hail_dollar_days` | Property-value-weighted average hail days in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `thunder_dollar_days` | Property-value-weighted average thunderstorm days in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `wind_dollar_days` | Property-value-weighted average high-wind days (\>= 20.0 m/s) in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `rain_dollar_days` | Property-value-weighted average heavy rain days (\>= 25.4 mm) in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `snow_dollar_days` | Property-value-weighted average heavy snow days (\>= 100 mm) in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `total_dollar_days` | Property-value-weighted average compound severe weather hazard events in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
