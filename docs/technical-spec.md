# Technical specification: [system name]

> **What goes here:** the design of your system, in the format professional data teams
> use for a technical specification. Fill in every section. Repeat the table, program, and
> query sections once for each table, program, and client query. The examples come from
> the shared course weather data; replace them, and delete these notes before you tag
> `handoff`. Keep this document in step with `sql/schema.sql` and `src/`.

## Document header

| | |
|---|---|
| **Document name** | TS_[team]_[system], e.g. TS_dasher_storm-exposure |
| **Authors** | |
| **Created on** | |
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
|---|---|---|
| **Setup** | | |
| `requirements.txt` | Config | Python packages (pinned versions), including `course_db`, `psycopg`, `pandas`, and `requests` |
| `src/course_db.py` | Library | Connects to `mads_f26` with a CMU sign-in; `connect(team="comet")` sets the role to `comet_write` and the search path to `comet` |
| **Schema** | | |
| `sql/schema.sql` | SQL script | Creates every base table in the `comet` schema: `stations`, `ghcn_inventory`, `ghcn_daily_5yrs`, `storm_details_60yr`, `storm_details_10yr`, `storm_fatalities_10yr`, `storm_locations_10yr`, `zillow_county_monthly`, `county_population` |
| **Initial loads** (run in this order) | | |
| `src/load_stations_and_inventory.py` | Program (load) | Parses the fixed-width GHCN `ghcnd-stations.txt` and `ghcnd-inventory.txt` from `data/raw/GHCN/`, keeps only USW and USC stations, and truncates and reloads `stations` and `ghcn_inventory` |
| `src/load_geocoder_api.py` | Program (load, API) | Calls the U.S. Census Geocoder for each station's latitude and longitude, adds a `fips` column to `stations`, and fills it with the 5-digit county FIPS code |
| `src/load_ghcn_daily.py` | Program (load) | Streams the GHCN-Daily yearly CSVs in `data/raw/GHCN/` into `ghcn_daily_5yrs` (about 50M rows). Keeps PRCP, TMAX, TMIN, SNOW, WT03, WT05, and WSF5 at USW and USC stations. Truncates first, all in one transaction |
| `src/load_csv.py` | Program (load) | Loads the NOAA Storm Events CSVs in `data/raw/Details/`, `Fatalities/`, and `Locations/` into the four `storm_*` tables through a temporary staging table. `ON CONFLICT DO NOTHING` makes reruns safe |
| `src/load_zillow.py` | Program (load) | Unpivots the Zillow county ZHVI file from wide to long, builds the FIPS code, keeps 2021 onward, and truncates and reloads `zillow_county_monthly` |
| `src/load_census.py` | Program (load) | Keeps the county rows of the Census `co-est2025-alldata.csv`, unpivots the 2021–2025 population estimates, and truncates and reloads `county_population` |
| **Refresh and report** | | |
| `src/refresh.py` | Program | Inbound interface: pulls new data and appends it safely through staging, validation, and a merge |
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

- *(example)* The GHCN-Daily yearly files are reachable from the course server.
- *(example)* A station with no observation row on a date is treated as not reporting,
  not as a dry day.

## Dependencies

> Every source the system loads, plus anything else it needs to run.

| Source | Where it comes from | Access and terms | Updates | Tables it feeds |
|---|---|---|---|---|
| GHCN-Daily station list and inventory | NOAA NCEI, `ghcnd-stations.txt` and `ghcnd-inventory.txt` at <https://www.ncei.noaa.gov/pub/data/ghcn/daily/>. Product page: <https://www.ncei.noaa.gov/products/land-based-station/global-historical-climatology-network-daily> | Public U.S. government data; no account or key | Station list changes rarely; inventory years grow daily | `stations`, `ghcn_inventory` |
| GHCN-Daily observations | NOAA NCEI yearly files `YYYY.csv.gz` at <https://www.ncei.noaa.gov/pub/data/ghcn/daily/by_year/> (2021–2025), saved to `data/raw/GHCN/` | Public; no account or key | Daily; past days can be corrected later | `ghcn_daily_5yrs`, then `ghcn_daily_wide` through the q02 transform |
| NOAA Storm Events Database | NOAA NCEI bulk CSVs at <https://www.ncei.noaa.gov/pub/data/swdi/stormevents/csvfiles/>: `details`, `fatalities`, and `locations` files, one per year, saved to `data/raw/Details/`, `Fatalities/`, and `Locations/`. Search interface: <https://www.ncei.noaa.gov/stormevents/> | Public; no account or key | Monthly, a few months behind. A revised year gets a new file whose `_cYYYYMMDD` date is its creation date, so file names change | `storm_details_60yr`, `storm_details_10yr`, `storm_fatalities_10yr`, `storm_locations_10yr` |
| U.S. Census Geocoder (API) | `geographies/coordinates` endpoint at <https://geocoding.geo.census.gov/geocoder/geographies/coordinates>, called by `src/load_geocoder_api.py` | Public; no key. No published rate limit, so the loader limits itself to 20 requests at a time | When county boundaries change (rare) | The `fips` column of `stations` |
| Zillow Home Value Index (ZHVI) | Zillow Research, <https://www.zillow.com/research/data/>: county, single-family homes, middle tier (33rd–67th percentile), smoothed and seasonally adjusted. File `County_zhvi_uc_sfr_tier_0.33_0.67_sm_sa_month.csv` in `data/raw/Zillow/` | Free download. Zillow's terms of use apply, and published results must credit Zillow | Monthly, around mid-month. Past values can be revised | `zillow_county_monthly` |
| Census county population estimates | U.S. Census Bureau Population Estimates Program, vintage 2025, `co-est2025-alldata.csv` at <https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/counties/totals/>, saved to `data/raw/Census/` | Public; no account or key | Yearly, about each March. Each vintage revises the earlier years | `county_population` |

**Other things the system needs to run:**

- **Python 3.13** and the pinned packages in `requirements.txt`:
  - `course-db`, `psycopg`, and `azure-identity` for the database connection.
  - `pandas` for the Zillow and Census loaders.
  - `requests` for the Census Geocoder.
  - `matplotlib`, `seaborn`, and `plotnine` for charts.
  - `ipykernel`, `nbclient`, `nbformat`, and `pyyaml` so Quarto can run Python.
- **The course PostgreSQL server:** database `mads_f26` at
  `mads-pg-skg.postgres.database.azure.com`. Only CMU network or sign-in access is
  needed, not a password.
- **A CMU (Microsoft Entra) account** with `PGUSER` set to your Andrew email address.
  This account must belong to `comet_write` to load data, or `comet_read` to query. The
  Azure CLI (`az login --allow-no-subscriptions`) is optional; without it, a browser
  opens to sign in.
- **Storage budget:** the `comet` schema must stay under 2 GB. The biggest tables are
  `ghcn_daily_5yrs` (about 50M rows, before the q02 transform drops it) and
  `ghcn_daily_wide` (about 10M rows).
- **Quarto** to render `reports/report.qmd` to HTML.

## Roles and authorizations

| Role | Who holds it | Can do |
|---|---|---|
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

| | |
|---|---|
| **Description** | U.S. weather stations from the GHCN-Daily station list |
| **Row unit** | One weather station |
| **Primary key** | `station_id` |
| **Referenced by** | `observations.station_id` |

| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `station_id` | GHCN station ID, e.g. `USW00094823` | GHCN station list | TEXT | X | |
| `name` | Station name | GHCN station list | TEXT | | |
| `state` | Two-letter state code; can be missing | GHCN station list | CHAR(2) | | |
| `lat` | Latitude | GHCN station list | DOUBLE PRECISION | | degrees |
| `lon` | Longitude; negative in the U.S. | GHCN station list | DOUBLE PRECISION | | degrees |
| `elevation` | Elevation; missing for some stations | GHCN station list | NUMERIC | | meters |

## Program: `src/refresh.py` (example)

> One section per program.

| | |
|---|---|
| **Description** | Pulls new observations and appends them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--start`, `--end` (exclusive), `--dry-run` |
| **Output** | Prints rows staged, inserted, and updated; adds a row to `ingestion_runs` |

**Pseudocode**

1. **Fetch:** read the source rows for the date range.
2. **Stage:** copy them into a temporary staging table.
3. **Validate:** count duplicate station-dates, negative precipitation, `tmax` below
   `tmin`, and unknown stations. If any check fails, stop; the transaction rolls back and
   nothing changes.
4. **Merge:** insert new rows and update changed ones, matched on `(station_id, date)`. An
   identical rerun changes nothing.
5. **Log:** record the counts in `ingestion_runs`.

## Query: `q01-rainy-days-by-station` (example)

> One section per client query.

| | |
|---|---|
| **Client question** | Which Pennsylvania stations reported rain on the most days in September 2025? |
| **Row unit** | One station |
| **Test** | `sql/tests/t01-rainy-days-match.sql` |

| Field | Description | Source |
|---|---|---|
| `station_id` | Station ID | `stations` |
| `name` | Station name | `stations` |
| `rainy_days` | Days with precipitation above 0 | `observations` |
