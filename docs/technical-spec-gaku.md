------------------------------------------------------------------------

editor_options: markdown: wrap: 72 ---

# Technical specification: [system name]

> **What goes here:** the design of your system, in the format professional data teams use for a technical specification. Fill in every section. Repeat the table, program, and query sections once for each table, program, and client query. The examples come from the shared course weather data; replace them, and delete these notes before you tag `handoff`. Keep this document in step with `sql/schema.sql` and `src/`.

## Document header

|  |  |
|------------------------------------|------------------------------------|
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
|------------------------|------------------------|------------------------|
| `sql/schema.sql` | SQL script | Creates every table, key, and constraint |
| `src/refresh.py` | Program | Inbound interface: pulls new data and appends it safely |
| `src/report.py` | Program | Client report that takes parameters |
| `sql/queries/` | Queries | Client query library |
| `sql/tests/` | Tests | Checks that return zero rows when the data and queries are right |
| `reports/report.qmd` | Report | Part II report and visualizations |
| `src/load_csv.py` | Program | Performs the initial bulk load of NOAA Details, Fatalities, and Locations CSV files. |
| `src/refresh_NOAA.py` | Program | Refreshes NOAA Storm Events records with staging, validation, and insert/update handling. |
| `src/report_noaa.py` | Program | Produces the NOAA flood-property-damage report for Question 1. |
| `src/report_q03.py` | Program | Runs the decade-level billion-dollar storm event report with optional parameters. |
| `src/report_q04.py` | Program | Runs the hazard-type fatalities versus property-damage report with optional parameters. |
| `sql/queries/q01-flood-property-damage.sql` | Query | Compares flood property damage, event counts, and average damage across periods. |
| `sql/tests/t01_noaa_60yr.sql` | Test | Checks historical NOAA data. |
| `sql/tests/t01_noaa_dashboard.sql` | Test | Checks NOAA dashboard inputs. |
| `sql/tests/t01_noaa_dryrun.sql` | Test | Checks the NOAA refresh dry-run behavior. |
| `sql/tests/t01_noaa_refresh.sql` | Test | Checks the NOAA refresh results. |


## High-level technical overview

> One paragraph: what the system does for the client, and how. Then your **scope**, one of your most important design decisions: which sources, which region, how many years, what's out of scope, and why.

*(example)* The system loads daily station weather for Pennsylvania and serves queries on rainfall and temperature extremes. **Scope:** GHCN-Daily stations in Pennsylvania, 2025 to the present. Out of scope: other states (not needed for the client's question) and snowfall (too often missing in this extract).

## Process flow diagram

> How data move from the sources to the client. Replace the example with your own; Mermaid diagrams like this one display on GitHub.

``` mermaid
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

> Every table, its primary and foreign keys, and how the tables relate. Once your tables exist, compare it with VS Code's **Visualize Schema** on your team's schema: every line here should match a foreign key there.

``` mermaid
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

- *(example)* The GHCN-Daily yearly files are reachable from the course server.
- *(example)* A station with no observation row on a date is treated as not reporting, not as a dry day.

- We assume that NOAA's reported property damage estimates are sufficiently consistent across states and years to allow comparisons of flood-related financial losses. However, these estimates may be incomplete or inaccurate, so our results reflect reported damage rather than the true total economic impact of flooding.


## Dependencies

> Every source the system loads, plus anything else it needs to run.

| Source | Where it comes from | Access and terms | Updates | Tables it feeds |
|---------------|---------------|---------------|---------------|---------------|
| GHCN-Daily (example) | NOAA NCEI, <https://www.ncei.noaa.gov/products/land-based-station/global-historical-climatology-network-daily> | Public; no account needed | Daily, with late corrections | `stations`, `observations` |

- *(example)* Python 3.13 and the packages in `requirements.txt`; the course server `mads_f26`.

## Roles and authorizations

| Role | Who holds it | Can do |
|------------------------|------------------------|------------------------|
| `<team>_write` | The builders until Nov 23, then the receivers | Create and change tables in the team schema |
| `<team>_read` | The builders after Nov 23, and the TA | Read the team schema |

## Design decisions

> Three to five of your main choices, a short paragraph each: the choice, the alternative you rejected, and why.

*(example)* **Observations get their own table**, one row per station per date, rather than one column per measurement type in a "long" table. Most client queries compare temperature and precipitation on the same day, which a long table would turn into a self-join. Enforced by `UNIQUE (station_id, date)`.

**Separate recent and historical NOAA tables.** We use `storm_details_10yr` for the 2016–2025 analyses and `storm_details_60yr` for the longer-term comparison in Question 3. Using only the historical table for every question would give us a longer time series, but the NOAA event types and reporting coverage changed over time. Keeping the recent analyses separate makes their comparisons more consistent.

**Use a refresh script instead of reloading the tables each time.** The initial `load_csv.py` script is useful for a first load, but it skips records with existing keys. The NOAA refresh stages and validates incoming data before inserting new records or updating changed ones. We chose this approach over repeatedly truncating and reloading the tables so that reruns are safer and existing unchanged records are left alone.

**Separate event frequency from financial severity.** For Question 1, we compare both the number of Flood and Flash Flood event records and average property damage per event, rather than using total damage alone. For Question 3, we report both event-record counts and episode counts, and compare events per year rather than just the raw count in each decade. These measures help distinguish changes in the number of records from changes in reported losses, although a NOAA episode is not necessarily one entire storm.

**Use different damage measures for different questions.** Question 3 combines property and crop damage to identify event records exceeding the $1 billion threshold. Questions 1 and 4 use property damage because they focus on property losses. NOAA stores damage as text with suffixes such as `K`, `M`, and `B`, so the queries convert these amounts to dollars before comparing or summing them.

**Compare human and property impacts without treating the ratio as proof of missing damage.** Question 4 compares each hazard type's share of reported deaths with its share of recorded property damage, and separately counts fatal events with blank or zero damage. It also uses ACS population and NWS zone-to-county mappings to estimate population exposure. We limit the default comparison to 2021–2025 and hazard types with at least 10 deaths, rather than drawing conclusions from very small fatality counts.


## Known issues and limitations

> Everything a receiver should know before trusting a result: proxy measures (named as proxies), limitations, and unfinished work. Be specific.

- *(example)* The current year is partial; compare it with earlier years only by month, and only for complete months.

- **Historical NOAA coverage is inconsistent.** Before 1996, the Storm Events database included a narrower set of event types. Comparisons across decades may partly reflect changes in reporting coverage. The historical table's actual loaded starting year should be checked before interpreting the earliest decade.
- **Damage amounts are nominal and may be incomplete.** The queries do not adjust dollar values for inflation. This makes older events less likely to pass the billion-dollar threshold. NOAA damage amounts are estimates; in Questions 3 and 4, missing or unparseable damage amounts are effectively treated as zero when totals are calculated.
- **Event records are not the same as individual storms.** NOAA often records separate county- or zone-level events for one larger storm. Question 3 also reports episode counts, but one storm may span multiple episodes, and episode IDs are missing for older records. Its annual rates account for the number of years represented in each returned decade, not missing years within a period.
- **The flood analysis has a narrow definition.** Question 1 uses only `Flood` and `Flash Flood` records from 2016–2025. Major storms and individual years can dominate property-damage totals, so the sensitivity checks should be considered alongside the main rankings.
- **Question 4 does not establish that NOAA undercounted property damage.** A high ratio of fatalities to reported damage can reflect the nature of a hazard rather than a reporting error. The query has not been checked against independent building-damage labels.
- **Population exposure is approximate.** Question 4 maps NOAA zones to counties and uses ACS county populations, but not every event can be assigned to a county (including marine events). The query uses the newest available ACS vintage for 2025. Its `avg_exposed_population` calculation divides by five even when a shorter year range is requested, so that column should only be interpreted as an annual average for the default five-year period.
- **The NOAA refresh does not delete records removed by the source.** The refresh inserts new rows and updates changed ones, but a row that disappears from a later NOAA file remains in the database unless it is handled separately.
- **Testing is not complete for every query.** The Question 3 SQL file does not yet name a dedicated test. The final handoff should confirm the test files and run them against the submitted database.


------------------------------------------------------------------------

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

## Program: `src/refresh_NOAA.py`

| | |
|---|---|
| **Description** | Downloads or reads NOAA Storm Events Details, Fatalities, and Locations files for selected years, validates them, and safely merges new or changed records into the Comet tables. The project runbook also describes an option to refresh the historical Details table. |
| **Type** | Python command (extract, validate, transform, and load) |
| **Status** | Active NOAA refresh workflow |
| **Parameters** | `--team` (defaults to `comet`), `--start-year`, `--end-year` (both inclusive), `--offline`, and `--dry-run`. The runbook also lists `--include-60yr`; confirm that it exists in the exact handoff version. |
| **Output** | Prints the number of records staged, inserted, and updated for each year and source; records committed loads in `comet.ingestion_runs`. A dry run reports that its database changes were rolled back. |

**Pseudocode**

1. **Fetch:** For each requested year, identify the latest NOAA Storm Events Details, Fatalities, and Locations files, and download them into `data/raw/` if needed. With `--offline`, use files already stored locally.
2. **Stage:** Read the CSV or compressed CSV files and copy their contents into temporary staging tables. Check that the incoming columns match the target tables, treating missing source values appropriately.
3. **Validate:** Check for missing and duplicate keys, inconsistent years, invalid values or coordinates, and Fatalities/Locations records whose `event_id` does not exist in Details. Stop when a check fails.
4. **Merge:** Insert new rows and update changed rows by their keys, without changing identical rows. Details is merged before its dependent Fatalities and Locations records. When supported and requested, historical Details is also merged into `storm_details_60yr`.
5. **Log and commit:** Record staged, inserted, and updated counts in `ingestion_runs`. Commit the transaction if all steps pass; roll back on failure or when `--dry-run` is set.

The refresh is intended to be idempotent: rerunning unchanged source files should produce zero inserted and zero updated rows. It does not remove previously loaded rows that NOAA later deletes from its source files.

## Program: `src/load_csv.py`

| | |
|---|---|
| **Description** | Performs the initial bulk load of local NOAA Storm Events CSV and CSV.GZ files into the 10-year Details, Fatalities, and Locations tables and the historical Details table, skipping records that conflict with existing keys. |
| **Type** | Python script (initial extract and load) |
| **Status** | Initial-load / legacy utility; routine updates should use the NOAA refresh workflow |
| **Parameters** | No command-line parameters. The inspected script uses the `comet` schema and a fixed table-to-folder/year mapping: 2016–2025 for 10-year tables and 1966–2025 for `storm_details_60yr`. |
| **Output** | Prints the table name, data year, and number of new rows inserted after processing each file. |

**Pseudocode**

1. **Find files:** For each configured table and year, locate the matching NOAA file in `data/raw/Details`, `data/raw/Fatalities`, or `data/raw/Locations`. Stop if the script cannot find exactly one matching file.
2. **Read columns:** Open the CSV or compressed CSV and read its header to determine the incoming column names.
3. **Stage:** Create a temporary table matching the target table and bulk-copy the source CSV into the temporary table using PostgreSQL `COPY FROM STDIN`.
4. **Load:** Insert the staged records into the corresponding permanent table with `ON CONFLICT DO NOTHING`, so records with existing keys are skipped rather than updated.
5. **Commit:** Commit after each file and print how many records were inserted. Unlike the refresh workflow, this script does not run a full validation-and-update process or record results in `ingestion_runs`.

*The template already contains a `src/load_csv.py` entry. Replace or revise that entry rather than creating a duplicate section.*

## Program: `src/report_q01.py`

| | |
|---|---|
| **Description** | Produces the NOAA portion of the client-facing flood-risk report, comparing state-level property damage and distinguishing changes in reported flood-event frequency from changes in average reported damage per event. The current SQL also supports an episode-concentration view. |
| **Type** | Python reporting program or reusable report module (confirm how the current file is invoked) |
| **Status** | NOAA report component; intended to be combined with the team's other report components |
| **Parameters** | **Confirm from the script.** The earlier `report.py` accepted `--team`, optional `--state`, and `--limit`; do not copy those flags into the final specification unless `report_noaa.py` actually exposes them. |
| **Output** | **Confirm from the script.** Expected NOAA-based state comparisons and/or episode summaries for the team's report; specify whether the current file prints to the terminal, returns DataFrames, creates figures, or writes report artifacts. |

**Pseudocode** *(adjust to the functions actually defined in `report_noaa.py`)*

1. **Connect:** Establish a connection to the course PostgreSQL database using the Comet schema and the report's supported inputs.
2. **Query:** Read the relevant NOAA flood-damage queries from the SQL library, or execute the equivalent parameterized SQL where the reporting module is designed to do so.
3. **Transform:** Prepare the returned state-level and, if implemented, episode-level results for reporting. Preserve the distinction between NOAA event-record counts and average financial damage per event.
4. **Present:** Format tables, charts, and supporting explanations used in the NOAA section of the client report.
5. **Return or save:** Supply the report outputs to the final reporting workflow; describe the exact return values, output files, and invocation command once verified.

## Program: `src/report_q03.py`

| | |
|---|---|
| **Description** | Reports the number of billion-dollar NOAA storm events and episodes by decade, along with annual rates and total reported damage. |
| **Type** | Python reporting script |
| **Status** | Implemented; database execution to be verified |
| **Parameters** | `--team` (defaults to `comet`), optional `--start-year` and `--end-year` (inclusive), `--min-damage-billions` (defaults to 1), and optional `--limit` |
| **Output** | Prints one row per decade with years covered, qualifying event and episode counts, events per year, change in events per year, and total damage in billions of dollars. |

**Pseudocode**

1. **Connect:** Read the command-line parameters and connect to the course PostgreSQL database using `course_db`.
2. **Calculate damage:** Read `comet.storm_details_60yr` for the selected years and convert property and crop damage values from NOAA text formats (`H`, `K`, `M`, `B`) into dollars.
3. **Group by decade:** Count events meeting the damage threshold and distinct episodes, sum their damage, and count the years represented in each decade. Use `event_id` when `episode_id` is missing.
4. **Calculate rates:** Divide qualifying event counts by years covered and compare each decade's rate with the previous decade.
5. **Print results:** Display the results as a table in the terminal. The script only reads data and does not change any database tables.

## Program: `src/report_q04.py`

| | |
|---|---|
| **Description** | Compares NOAA fatalities and reported property damage across storm types to identify hazards with high fatalities relative to their recorded damage. |
| **Type** | Python reporting script |
| **Status** | Implemented; database execution to be verified |
| **Parameters** | `--team` (defaults to `comet`), `--start-year` (defaults to 2021), `--end-year` (defaults to 2025), `--min-deaths` (defaults to 10), and optional `--limit`. Years must be within 2021–2025. |
| **Output** | Prints results for each qualifying hazard type, including event counts, deaths, injuries, property damage, fatality-to-damage ratios, missing or zero damage counts, and population-based exposure measures. |

**Pseudocode**

1. **Connect:** Read the command-line parameters and connect to the course PostgreSQL database using `course_db`.
2. **Prepare events:** Read `comet.storm_details_10yr` for the selected years, calculate total deaths and injuries, and convert reported property damage into dollars.
3. **Match counties:** Use county FIPS codes and `comet.nws_zone_county` to identify counties affected by events, then match them to population estimates in `comet.acs_county`.
4. **Compare hazards:** Group records by event type, calculate damage and fatality measures, and estimate deaths and damage relative to exposed population. Mark hazards that commonly damage physical property.
5. **Print results:** Keep event types with at least the requested number of deaths and print each type's measures in the terminal. The script only reads data and does not change any database tables.

*The average exposed population calculation divides exposed person-years by five, as in the original query. This assumes the default 2021–2025 period; for a shorter selected range, that column should be interpreted cautiously.*

## Query: `q01-rainy-days-by-station` (example)

> One section per client query.

|  |  |
|------------------------------------|------------------------------------|
| **Client question** | Which Pennsylvania stations reported rain on the most days in September 2025? |
| **Row unit** | One station |
| **Test** | `sql/tests/t01-rainy-days-match.sql` |

| Field        | Description                     | Source         |
|--------------|---------------------------------|----------------|
| `station_id` | Station ID                      | `stations`     |
| `name`       | Station name                    | `stations`     |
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

## Query: `q01-flood-property-damage.sql`

| | |
|---|---|
| **Client question** | Which states saw the biggest rise in flood property damage, and is the trend driven by event frequency or event severity? |
| **Row unit** | Main comparison: one U.S. state across two five-year periods, 2016–2020 and 2021–2025. Supporting annual/episode analyses use one state-year or one grouped storm episode, as specified in each SQL block. |
| **Test** | Relevant NOAA data and dashboard checks are listed below. **Confirm which test directly validates this query and add a Q01-specific zero-row test if none does.** |

**Main state-comparison output** (the block marked `REPORT_Q01_STATES_START` / `REPORT_Q01_STATES_END`):

| Field | Description | Source |
|---|---|---|
| `state` | State name | `storm_details_10yr` |
| `damage_increase_millions` | Change in reported nominal flood property damage from 2016–2020 to 2021–2025, in millions of U.S. dollars | `storm_details_10yr.damage_property` |
| `earlier_events` | Number of Flood and Flash Flood event records in 2016–2020 | `storm_details_10yr.event_type`, `year` |
| `later_events` | Number of Flood and Flash Flood event records in 2021–2025 | `storm_details_10yr.event_type`, `year` |
| `frequency_change_pct` | Percentage change in the number of event records between periods | Calculated from `earlier_events`, `later_events` |
| `earlier_avg_damage` | Average reported property damage per event record in 2016–2020, in nominal U.S. dollars | `storm_details_10yr.damage_property` |
| `later_avg_damage` | Average reported property damage per event record in 2021–2025, in nominal U.S. dollars | `storm_details_10yr.damage_property` |
| `severity_change_pct` | Percentage change in average reported financial damage per event record | Calculated from `earlier_avg_damage`, `later_avg_damage` |

**Additional episode-comparison output** (the block marked `REPORT_Q01_EPISODES_START` / `REPORT_Q01_EPISODES_END`):

| Field | Description | Source |
|---|---|---|
| `episode_key` | NOAA episode ID prefixed with `EP-`, or a unique event fallback for missing episode IDs | `storm_details_10yr.episode_id`, `event_id` |
| `first_year`, `last_year` | Earliest and latest years represented in the episode group | `storm_details_10yr.year` |
| `event_records` | Number of NOAA event records in the group | `storm_details_10yr.event_id` |
| `state_count`, `states` | Number and names of states represented | `storm_details_10yr.state` |
| `has_tropical_record` | Whether the group contains a Hurricane, Tropical Storm, or Storm Surge/Tide record | `storm_details_10yr.event_type` |
| `events_without_damage_estimate` | Records without a parseable property-damage estimate | `storm_details_10yr.damage_property` |
| `damage_usd` | Sum of parseable property damage within the group, in U.S. dollars | `storm_details_10yr.damage_property` |

The main query converts NOAA property-damage strings ending in `K`, `M`, and `B` into numeric dollars. It filters to `Flood` and `Flash Flood` records between 2016 and 2025 and excludes non-state jurisdictions from its state-ranking comparison. It compares total reported damage, event-record frequency, and average reported financial damage per record. Supporting SQL examines annual changes, large episodes, CPI-adjusted comparisons, and a sensitivity check excluding the highest-damage year in each five-year period. The episode block broadens the weather scope to include Hurricane (Typhoon), Tropical Storm, and Storm Surge/Tide records; do not treat it as identical to the flood-only state ranking.

## Test: `t01_noaa_60yr.sql`

| | |
|---|---|
| **Description** | Checks the historical NOAA Details table for duplicate or missing event IDs, valid years, and whether records from the 10-year Details table are included. |
| **Type** | PostgreSQL validation SQL |
| **Status** | Implemented; execution results should be verified |
| **Parameters** | None (uses the `comet` schema) |
| **Output** | Returns PASS or FAIL for each check, along with expected and observed counts. Additional queries show historical year coverage and event counts for selected years. |

**Pseudocode**

1. **Check event IDs:** Count duplicate or missing `event_id` values in `storm_details_60yr`.
2. **Check year range:** Verify that all historical records have years between 1950 and 2026.
3. **Check completeness:** Confirm that every 2016–2025 record in `storm_details_10yr` is also present in `storm_details_60yr`.
4. **Report results:** Compare observed counts against the expected value of zero and return PASS or FAIL.
5. **Inspect coverage:** Display the earliest and latest years loaded, the total number of historical records, and event counts for selected boundary years.

## Test: `t01_noaa_refresh.sql`

| | |
|---|---|
| **Description** | Checks the integrity of NOAA Details and Fatalities records after loading or refreshing the data. |
| **Type** | PostgreSQL validation SQL |
| **Status** | Implemented; execution results should be verified |
| **Parameters** | None (uses the `comet` schema and 2016–2025 Details records for the main checks) |
| **Output** | Returns PASS or FAIL for each check, along with expected and observed counts. Additional queries show yearly Details coverage and recent NOAA ingestion logs. |

**Pseudocode**

1. **Check event IDs:** Verify that Details records from 2016–2025 have unique, non-null `event_id` values.
2. **Check fatality dates:** Confirm that Fatalities records have an `event_yearmonth` matching the parent Details record's `begin_yearmonth`.
3. **Check references:** Verify that every Fatalities record has a matching `event_id` in the Details table.
4. **Report results:** Compare observed counts against the expected value of zero and return PASS or FAIL.
5. **Inspect coverage and logs:** Display yearly Details record counts and recent entries in `ingestion_runs` to review the loading history.

## Test: `t01_noaa_dryrun.py`

| | |
|---|---|
| **Description** | Tests the NOAA refresh's dry-run mode by comparing database row counts before and after running the refresh for 2025. |
| **Type** | Python integration test |
| **Status** | Passed |
| **Parameters** | None (uses the `comet` schema and runs the refresh for 2025 with `--dry-run`) |
| **Output** | Prints row counts before and after the refresh, command output, and PASS or FAIL. The test passed with unchanged counts in all five tables. |

**Pseudocode**

1. **Connect:** Connect to the course PostgreSQL database and record row counts for the NOAA Details, Fatalities, Locations, historical Details, and `ingestion_runs` tables.
2. **Run dry-run:** Execute `src/refresh_noaa.py` for 2025 with `--dry-run`.
3. **Check execution:** Confirm that the refresh completes successfully with exit code 0.
4. **Compare counts:** Count the rows in the same five tables again and compare them with the original counts.
5. **Report results:** Return PASS if the refresh succeeds and all row counts remain unchanged. Otherwise, return FAIL.

**Test result:** The dry-run completed successfully, and all five tables retained their original row counts. The `ingestion_runs` table remained at 179 records.

**Limitation:** Unchanged row counts do not guarantee that individual row values were unchanged. The test verifies row-count consistency but does not compare individual records.


