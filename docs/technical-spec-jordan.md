---
editor_options:
  markdown:
    wrap: 72
---

# Technical specification: [system name]

> **What goes here:** the design of your system, in the format
> professional data teams use for a technical specification. Fill in
> every section. Repeat the table, program, and query sections once for
> each table, program, and client query. The examples come from the
> shared course weather data; replace them, and delete these notes
> before you tag `handoff`. Keep this document in step with
> `sql/schema.sql` and `src/`.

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

> Every file a receiver needs to run or change the system.

| Object | Type | Description |
|------------------------|------------------------|------------------------|
| `sql/schema.sql` | SQL script | Creates every table, primary/foreign key, index, and data check in the `comet` schema |
| `src/load_geocoder_api.py` | Program | Looks up missing 5-digit county FIPS codes for the stations table using the U.S. Census Geocoder API |
| `src/refresh_nws.py` | Program | Refresh that downloads NWS zone-to-county correlation files, checks them, and updates `nws_zone_county` safely |
| `src/refresh_acs.py` | Program | Refresh that downloads Census ACS 5-year county population and median home value files, checks them, and updates `acs_county` safely |
| `src/refresh_stations_and_inventory.py` | Program | Refresh that downloads updated station and variable files from NOAA and updates `stations` and `ghcn_inventory` safely |
| `src/refresh_ghcn_daily.py` | Program | Refresh that downloads new 2026 daily weather data from NOAA, converts it to wide format, and updates `ghcn_daily_wide_2026` safely |
| `src/refresh_NOAA.py` | Program | Refresh that downloads the latest NOAA Storm Events CSVs and updates `storm_details_10yr`, `storm_fatalities_10yr`, `storm_locations_10yr`, and `storm_details_60yr` safely |
| `src/refresh_zillow.py` | Program | Refresh that reads new monthly home values from the Zillow CSV, converts them to long format, and updates `zillow_county_monthly` safely |
| `src/refresh_census.py` | Program | Refresh that reads annual county population estimates from the Census CSV, converts them to long format, and updates `county_population` safely |
| `src/report_noaa.py` | Program | Client report that compares 2016–2020 vs. 2021–2025 flood property damage, frequency, and severity by state |
| `src/r02-report-exposure.py` | Program | Client report that shows seasonal severe weather exposure and pricing risk levels by state, year, season, and hazard |
| `sql/queries/q01-flood-property-damage.sql` | Queries | Client query that analyzes 2016–2025 flood property damage trends, storm episode concentration, and inflation-adjusted changes |
| `sql/queries/q02-extreme-weather-variance/01_transform_ghcn_wide.sql` | Queries | SQL script that converts staged long weather records in `ghcn_daily_5yrs` into daily station rows in `ghcn_daily_wide` |
| `sql/queries/q02-extreme-weather-variance/02_production_script.sql` | Queries | SQL script that combines weather, station, population, and home value tables to build `state_seasonal_weather_exposure` |
| `sql/queries/q03-billion-dollar-events-by-decade.sql` | Queries | Client query that tracks trends in billion-dollar storm events and episodes per decade from the 1960s to the 2020s |
| `sql/queries/q04-damage-vs-fatalities-by-hazard.sql` | Queries | Client query that compares storm deaths against recorded property damage (2021–2025) to find hazards with under-counted damage |
| `sql/tests/t01_noaa_60yr.sql` | Tests | Checks `storm_details_60yr` table for unique event IDs, valid years, and coverage of 2016–2025 records. |
| `sql/tests/t01_noaa_dryrun.py` | Tests | Checks `refresh_noaa.py` dry-run mode to confirm table row counts and `ingestion_runs` logs remain unchanged. |
| `sql/tests/t01_noaa_refresh.sql` | Tests | Checks `storm_details_10yr` and `storm_fatalities_10yr` tables for unique event IDs, matching dates, and valid parent links. |
| `sql/tests/t01-q01-flood-property-damage.sql` | Tests | Checks flood damage calculations on sample data and validates `storm_details_10yr` inputs, returning zero rows when valid. |
| `sql/tests/t02_geocoder_api.sql` | Tests | Checks `stations` table for NULL handling, empty updates, and coordinate-to-FIPS matching. |
| `sql/tests/t02_load_ghcn.sql` | Tests | Checks `ghcn_daily_5yrs` table for estimated row counts before and after truncation. |
| `sql/tests/t02_refresh_zillow.sql` | Tests | Checks `zillow_county_monthly` table and `ingestion_runs` log for row counts and plausible home values. |
| `sql/tests/t02-county-pop.sql` | Tests | Checks `county_population` table for valid FIPS codes, years, names, and positive populations, returning zero rows when valid. |
| `sql/tests/t02-q02-exposure.sql` | Tests | Checks `state_seasonal_weather_exposure` table against an independent calculation and verifies row totals, returning zero rows when valid. |
| `sql/tests/t02-refresh-ghcn-wide.sql` | Tests | Checks `ghcn_daily_wide` table and `ingestion_runs` log for row counts, recent dates, and plausible weather values. |
| `sql/tests/t02-stations-inventory-census.sql` | Tests | Checks `stations`, `ghcn_inventory`, and `county_population` tables for row counts, year ranges, and storage sizes. |
| `sql/tests/t04-q04-hazard-inputs.sql` | Tests | Checks `storm_details_10yr`, `acs_county`, `nws_zone_county`, and `storm_fatalities_10yr` tables for valid inputs and mapping coverage, returning zero rows when valid. |

## High-level technical overview

> One paragraph: what the system does for the client, and how. Then your
> **scope**, one of your most important design decisions: which sources,
> which region, how many years, what's out of scope, and why.

*(example)* The system loads daily station weather for Pennsylvania and
serves queries on rainfall and temperature extremes. **Scope:**
GHCN-Daily stations in Pennsylvania, 2025 to the present. Out of scope:
other states (not needed for the client's question) and snowfall (too
often missing in this extract).

## Process flow diagram

> How data move from the sources to the client. Replace the example with
> your own; Mermaid diagrams like this one display on GitHub.

``` mermaid
flowchart LR
    subgraph Sources["1. External Sources & Raw Files (data/raw/)"]
        S1["NOAA GHCN-Daily<br/>(ghcnd-stations.txt, ghcnd-inventory.txt,<br/>2021–2026 .csv.gz)"]
        S2["U.S. Census Geocoder API<br/>(geocoding.geo.census.gov)"]
        S3["NOAA Storm Events<br/>(Details, Fatalities, Locations<br/>1966–2025 .csv.gz)"]
        S4["Zillow ZHVI & Census Pop<br/>(County_zhvi_*.csv,<br/>co-est2025-alldata.csv)"]
        S5["Census ACS 5-Yr & NWS GIS<br/>(acsdt5y*.dat, bp*.dbx)"]
    end

    subgraph Ingest["2. Initial Loaders & Incremental Refresh Scripts"]
        L1["load_stations_and_inventory.py<br/>& refresh_stations_and_inventory.py"]
        L2["load_geocoder_api.py<br/>(20-thread lat/lon -> FIPS)"]
        L3["load_ghcn_daily_2.py (2021–2026)<br/>& refresh_ghcn_daily.py (2026)"]
        L4["load_csv.py & refresh_NOAA.py<br/>(10yr & 60yr details)"]
        L5["load_zillow.py & refresh_zillow.py<br/>(Unpivot monthly columns -> long)"]
        L6["load_census.py & refresh_census.py<br/>(Unpivot yearly columns -> long)"]
        L7["load_acs.py & refresh_acs.py<br/>(Download & stage ACS 5-yr)"]
        L8["load_nws_zones.py & refresh_nws.py<br/>(Download & stage zone-county)"]
        STG[("Staging & Temp Tables<br/>(ghcn_daily_5yrs, stage_ghcn_long/wide,<br/>stage_stations/inventory, stage_noaa_*,<br/>stage_zillow/county_population,<br/>stage_acs, stage_nws_zone_county)")]
    end

    subgraph Validate["3. Validation & Integrity Gate"]
        V{"Staging Checks & Constraints<br/>(Duplicate/NULL keys, valid FIPS,<br/>tmax >= tmin, prcp/snow >= 0,<br/>foreign key & year/range checks)"}
        ERR["Stop & Roll Back<br/>(All-or-nothing transaction)"]
    end

    subgraph Trusted["4. Trusted PostgreSQL Schema (comet)"]
        T1[("stations & ghcn_inventory")]
        T2[("ghcn_daily_wide<br/>(Partitioned 2021–2026)")]
        T3[("storm_details_60yr / 10yr,<br/>storm_fatalities_10yr,<br/>storm_locations_10yr")]
        T4[("zillow_county_monthly &<br/>county_population")]
        T5[("acs_county &<br/>nws_zone_county")]
        T6[("state_seasonal_weather_exposure<br/>(02_production_script.sql)")]
        RUN[("ingestion_runs<br/>(Audit log)")]
    end

    subgraph Client["5. Analytical Queries & Client Reports"]
        Q1["q01-flood-property-damage.sql<br/>& report_noaa.py<br/>(2016–2020 vs 2021–2025 floods)"]
        Q2["02_production_script.sql<br/>& r02-report-exposure.py<br/>(Seasonal hazard & pricing index)"]
        Q3["q03-billion-dollar-events-by-decade.sql<br/>(1960s–2020s $1B+ storm trends)"]
        Q4["q04-damage-vs-fatalities-by-hazard.sql<br/>(Under-counted property damage)"]
    end

    S1 --> L1 & L3 --> STG
    S3 --> L4 --> STG
    S4 --> L5 & L6 --> STG
    S5 --> L7 & L8 --> STG

    STG -->|"01_transform_ghcn_wide.sql<br/>& ON CONFLICT UPSERT"| V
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

> Every table, its primary and foreign keys, and how the tables relate.
> Once your tables exist, compare it with VS Code's **Visualize Schema**
> on your team's schema: every line here should match a foreign key
> there.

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
        text station_id PK,FK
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
        varchar station_id PK,FK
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
        bigint event_id PK,FK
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

- *(example)* The GHCN-Daily yearly files are reachable from the course
  server.
- *(example)* A station with no observation row on a date is treated as
  not reporting, not as a dry day.
- If one station reports a severe weather event (e.g. heavy snow) in a
  county and passes automated quality checks, then it is assumed that a
  severe weather event has occurred in that county for that day, even if
  other stations within the county do not record severe weather on that
  day.
- The yearly county populations estimate from the US Census Bureau is
  reliable, and there is little to no change in county population from
  month to month.

## Dependencies

> Every source the system loads, plus anything else it needs to run.

| Source | Where it comes from | Access and terms | Updates | Tables it feeds |
|---------------|---------------|---------------|---------------|---------------|
| GHCN-Daily (example) | NOAA NCEI, <https://www.ncei.noaa.gov/products/land-based-station/global-historical-climatology-network-daily> | Public; no account needed | Daily, with late corrections | `stations`, `observations` |

- *(example)* Python 3.13 and the packages in `requirements.txt`; the
  course server `mads_f26`.

## Roles and authorizations

| Role | Who holds it | Can do |
|------------------------|------------------------|------------------------|
| `<team>_write` | The builders until Nov 23, then the receivers | Create and change tables in the team schema |
| `<team>_read` | The builders after Nov 23, and the TA | Read the team schema |

## Design decisions

> Three to five of your main choices, a short paragraph each: the
> choice, the alternative you rejected, and why.

*(example)* **Observations get their own table**, one row per station
per date, rather than one column per measurement type in a "long" table.
Most client queries compare temperature and precipitation on the same
day, which a long table would turn into a self-join. Enforced by
`UNIQUE (station_id, date)`.

We chose to filter GHCN daily meteorological data for observations at
U.S. Cooperative Observer Network (USC) and U.S. Weather Bureau /
National Weather Service (USW) stations. This was due to the
meteorological data being vast and most weather stations being temporary
volunteer rain gauges, which are largely unhelpful for answering the
second client query about severe weather exposure. USC and USW stations
usually record every day and have the equipment to measure different
kinds of severe weather. We searched specifically for measurements of
precipitation, snow, thunder, hail, and heavy wind, since these are
clear examples of severe weather that may damage buildings or
structures, which would be of interest to a Propety and Casulaty firm.
This approach means ignoring data on other weather elements, like sand,
which were considered not as relevant to the client's needs. That said,
the `load_ghcn_daily.py` script has variables that define the target
stations and target weather elements at the top, and these can be
adjusted as one sees fit.

GHCN daily meteorological data are rearranged from a long-format table,
with one row per measurement of a meteorological variable at one station
on a day, to a wide-format table, with one row per station per date with
measurements of chosen meteorological variables. We rejected keeping
GHCN daily meteorological data in long format, because the long-format
table consisted of around 50 million rows which would use up a
significant amount of storage and slow down any queries that utilize the
table. Pivoting to a wide table reduces the table size by around 75%
while keeping all the essential data.

## Known issues and limitations

> Everything a receiver should know before trusting a result: proxy
> measures (named as proxies), limitations, and unfinished work. Be
> specific.

- *(example)* The current year is partial; compare it with earlier years
  only by month, and only for complete months.

Regarding the calculation of seasonal severe weather exposure, our
methodology assumes that a severe weather event recorded at any station
in a county exposes all property in that county equally and weights
every event type equally; in reality, certain neighborhoods might be
more vulnerable to severe weather events than other neighborhoods, and
specific types of severe weather may be more damaging to buildings.
Another limitation is that a severe weather event is counted if it is
observed in a county by a weather station on a day, but we do not know
the duration of the event. We also weigh each event equally so long as a
measurement passes a predefined threshold (e.g. over 20 m/s of wind),
when it may be the case that a particularly severe event may be more
damaging and perhaps deserves a greater weight.

------------------------------------------------------------------------

## Database table: `stations` (example)

> One section per table.

|                   |                                                        |
|-------------------|-----------------------------------------------------|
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

## Database table: `stations`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | U.S. NWS or Co-op weather stations with geographic and county metadata |
| **Row unit** | One US NWS or Co-op weather station |
| **Primary key** | `station_id` |
| **Referenced by** | `ghcn_inventory.station_id`, `ghcn_daily_wide.station_id` |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `station_id` | GHCN station ID | GHCN station list | TEXT | X |  |
| `name` | Station name | GHCN station list | TEXT |  |  |
| `state` | Two-letter uppercase state code; can be missing | GHCN station list | CHAR(2) |  |  |
| `fips` | 5-digit county FIPS code | GHCN station list / spatial join | VARCHAR(5) |  |  |
| `lat` | Latitude (-90 to 90) | GHCN station list | DOUBLE PRECISION |  | degrees |
| `lon` | Longitude (-180 to 180) | GHCN station list | DOUBLE PRECISION |  | degrees |
| `elevation` | Station elevation; missing for some stations | GHCN station list | NUMERIC(7, 2) |  | meters |

## Database table: `ghcn_inventory`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Availability ranges (first and last year) for meteorological elements recorded at each GHCN station |
| **Row unit** | One station and one meteorological variable |
| **Primary key** | `(station_id, element)` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `station_id` | GHCN station ID (references `stations.station_id`) | GHCN inventory | TEXT | X |  |
| `lat` | Latitude (-90 to 90) | GHCN inventory | DOUBLE PRECISION |  | degrees |
| `lon` | Longitude (-180 to 180) | GHCN inventory | DOUBLE PRECISION |  | degrees |
| `element` | Meteorological element code (e.g., `TMAX`, `PRCP`) | GHCN inventory | TEXT | X |  |
| `first_year` | First year element was recorded (\>= 1750) | GHCN inventory | INTEGER |  | year |
| `last_year` | Last year element was recorded (\>= `first_year`) | GHCN inventory | INTEGER |  | year |

## Database table: `ingestion_runs`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Audit log of data ingestion pipeline executions (`src/refresh.py`) |
| **Row unit** | One run of `src/refresh.py` |
| **Primary key** | `run_id` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `run_id` | Auto-incrementing unique run identifier | `src/refresh.py` | BIGINT | X |  |
| `started_at` | Timestamp when the ingestion run started | `src/refresh.py` | TIMESTAMPTZ |  |  |
| `source` | Name or identifier of the ingested data source | `src/refresh.py` | TEXT |  |  |
| `rows_staged` | Number of rows staged during the run | `src/refresh.py` | INTEGER |  | rows |
| `rows_inserted` | Number of new rows inserted | `src/refresh.py` | INTEGER |  | rows |
| `rows_updated` | Number of existing rows updated | `src/refresh.py` | INTEGER |  | rows |

## Database table: `storm_details_60yr`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Historical severe weather event details from the NOAA Storm Events Database (1950–2026) |
| **Row unit** | One storm event |
| **Primary key** | `event_id` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `begin_yearmonth` | Year and month event began (YYYYMM) | NOAA Storm Events | INTEGER |  |  |
| `begin_day` | Day of month event began | NOAA Storm Events | INTEGER |  | days |
| `begin_time` | Local time event began (HHMM) | NOAA Storm Events | TEXT |  |  |
| `end_yearmonth` | Year and month event ended (YYYYMM) | NOAA Storm Events | INTEGER |  |  |
| `end_day` | Day of month event ended | NOAA Storm Events | INTEGER |  | days |
| `end_time` | Local time event ended (HHMM) | NOAA Storm Events | TEXT |  |  |
| `episode_id` | ID assigned by NWS to denote a broader weather episode | NOAA Storm Events | BIGINT |  |  |
| `event_id` | Unique ID assigned by NWS to the specific storm event | NOAA Storm Events | BIGINT | X |  |
| `state` | State name where the event occurred | NOAA Storm Events | TEXT |  |  |
| `state_fips` | 2-digit FIPS code for the state | NOAA Storm Events | TEXT |  |  |
| `year` | Four-digit year of the event | NOAA Storm Events | INTEGER |  | year |
| `month_name` | Name of the month of the event | NOAA Storm Events | TEXT |  |  |
| `event_type` | Classification of storm event (e.g., Tornado, Hail, Flash Flood) | NOAA Storm Events | TEXT |  |  |
| `cz_type` | Indicates whether location is County (`C`) or NWS Public Forecast Zone (`Z`) | NOAA Storm Events | TEXT |  |  |
| `cz_fips` | FIPS code assigned to the county or NWS forecast zone | NOAA Storm Events | TEXT |  |  |
| `cz_name` | County or NWS forecast zone name | NOAA Storm Events | TEXT |  |  |
| `wfo` | NWS Weather Forecast Office reporting the event | NOAA Storm Events | TEXT |  |  |
| `begin_date_time` | Formatted start date and time string | NOAA Storm Events | TEXT |  |  |
| `cz_timezone` | Time zone of the county or zone | NOAA Storm Events | TEXT |  |  |
| `end_date_time` | Formatted end date and time string | NOAA Storm Events | TEXT |  |  |
| `injuries_direct` | Direct injuries caused by the event | NOAA Storm Events | INTEGER |  | people |
| `injuries_indirect` | Indirect injuries caused by the event | NOAA Storm Events | INTEGER |  | people |
| `deaths_direct` | Direct fatalities caused by the event | NOAA Storm Events | INTEGER |  | people |
| `deaths_indirect` | Indirect fatalities caused by the event | NOAA Storm Events | INTEGER |  | people |
| `damage_property` | Estimated property damage | NOAA Storm Events | TEXT |  | USD |
| `damage_crops` | Estimated crop damage | NOAA Storm Events | TEXT |  | USD |
| `source` | Source reporting the weather event | NOAA Storm Events | TEXT |  |  |
| `magnitude` | Measured magnitude of the event (e.g., wind speed or hail size) | NOAA Storm Events | TEXT |  | knots / inches |
| `magnitude_type` | Type of wind measurement (e.g., `EG` = Estimated Gust, `MG` = Measured Gust) | NOAA Storm Events | TEXT |  |  |
| `flood_cause` | Reported cause of flooding | NOAA Storm Events | TEXT |  |  |
| `category` | Hurricane/tropical storm Saffir-Simpson category | NOAA Storm Events | TEXT |  |  |
| `tor_f_scale` | Fujita or Enhanced Fujita tornado rating | NOAA Storm Events | TEXT |  |  |
| `tor_length` | Length of tornado path | NOAA Storm Events | TEXT |  | miles |
| `tor_width` | Maximum width of tornado path | NOAA Storm Events | TEXT |  | yards |
| `tor_other_wfo` | Next NWS WFO if tornado crossed WFO boundaries | NOAA Storm Events | TEXT |  |  |
| `tor_other_cz_state` | Next state if tornado crossed state boundaries | NOAA Storm Events | TEXT |  |  |
| `tor_other_cz_fips` | Next county/zone FIPS if tornado crossed boundaries | NOAA Storm Events | TEXT |  |  |
| `tor_other_cz_name` | Next county/zone name if tornado crossed boundaries | NOAA Storm Events | TEXT |  |  |
| `begin_range` | Distance from reference location at event start | NOAA Storm Events | TEXT |  | miles |
| `begin_azimuth` | Compass direction from reference location at event start | NOAA Storm Events | TEXT |  |  |
| `begin_location` | Reference city/town at event start | NOAA Storm Events | TEXT |  |  |
| `end_range` | Distance from reference location at event end | NOAA Storm Events | TEXT |  | miles |
| `end_azimuth` | Compass direction from reference location at event end | NOAA Storm Events | TEXT |  |  |
| `end_location` | Reference city/town at event end | NOAA Storm Events | TEXT |  |  |
| `begin_lat` | Starting latitude of the event | NOAA Storm Events | DOUBLE PRECISION |  | degrees |
| `begin_lon` | Starting longitude of the event | NOAA Storm Events | DOUBLE PRECISION |  | degrees |
| `end_lat` | Ending latitude of the event | NOAA Storm Events | DOUBLE PRECISION |  | degrees |
| `end_lon` | Ending longitude of the event | NOAA Storm Events | DOUBLE PRECISION |  | degrees |
| `episode_narrative` | Detailed narrative description of the overarching weather episode | NOAA Storm Events | TEXT |  |  |
| `event_narrative` | Detailed narrative description of the specific storm event | NOAA Storm Events | TEXT |  |  |
| `data_source` | Origin system for the storm data record | NOAA Storm Events | TEXT |  |  |

## Database table: `storm_details_10yr`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Severe weather event details from the NOAA Storm Events Database (2015–2025); inherits identical structure from `storm_details_60yr` |
| **Row unit** | One storm event |
| **Primary key** | `event_id` |
| **Referenced by** | `storm_fatalities_10yr.event_id`, `storm_locations_10yr.event_id` |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `begin_yearmonth` | Year and month event began (YYYYMM) | NOAA Storm Events | INTEGER |  |  |
| `begin_day` | Day of month event began | NOAA Storm Events | INTEGER |  | days |
| `begin_time` | Local time event began (HHMM) | NOAA Storm Events | TEXT |  |  |
| `end_yearmonth` | Year and month event ended (YYYYMM) | NOAA Storm Events | INTEGER |  |  |
| `end_day` | Day of month event ended | NOAA Storm Events | INTEGER |  | days |
| `end_time` | Local time event ended (HHMM) | NOAA Storm Events | TEXT |  |  |
| `episode_id` | ID assigned by NWS to denote a broader weather episode | NOAA Storm Events | BIGINT |  |  |
| `event_id` | Unique ID assigned by NWS to the specific storm event | NOAA Storm Events | BIGINT | X |  |
| `state` | State name where the event occurred | NOAA Storm Events | TEXT |  |  |
| `state_fips` | 2-digit FIPS code for the state | NOAA Storm Events | TEXT |  |  |
| `year` | Four-digit year of the event | NOAA Storm Events | INTEGER |  | year |
| `month_name` | Name of the month of the event | NOAA Storm Events | TEXT |  |  |
| `event_type` | Classification of storm event | NOAA Storm Events | TEXT |  |  |
| `cz_type` | Indicates whether location is County (`C`) or NWS Public Forecast Zone (`Z`) | NOAA Storm Events | TEXT |  |  |
| `cz_fips` | FIPS code assigned to the county or NWS forecast zone | NOAA Storm Events | TEXT |  |  |
| `cz_name` | County or NWS forecast zone name | NOAA Storm Events | TEXT |  |  |
| `wfo` | NWS Weather Forecast Office reporting the event | NOAA Storm Events | TEXT |  |  |
| `begin_date_time` | Formatted start date and time string | NOAA Storm Events | TEXT |  |  |
| `cz_timezone` | Time zone of the county or zone | NOAA Storm Events | TEXT |  |  |
| `end_date_time` | Formatted end date and time string | NOAA Storm Events | TEXT |  |  |
| `injuries_direct` | Direct injuries caused by the event | NOAA Storm Events | INTEGER |  | people |
| `injuries_indirect` | Indirect injuries caused by the event | NOAA Storm Events | INTEGER |  | people |
| `deaths_direct` | Direct fatalities caused by the event | NOAA Storm Events | INTEGER |  | people |
| `deaths_indirect` | Indirect fatalities caused by the event | NOAA Storm Events | INTEGER |  | people |
| `damage_property` | Estimated property damage | NOAA Storm Events | TEXT |  | USD |
| `damage_crops` | Estimated crop damage | NOAA Storm Events | TEXT |  | USD |
| `source` | Source reporting the weather event | NOAA Storm Events | TEXT |  |  |
| `magnitude` | Measured magnitude of the event | NOAA Storm Events | TEXT |  | knots / inches |
| `magnitude_type` | Type of wind measurement (`EG`, `MG`, etc.) | NOAA Storm Events | TEXT |  |  |
| `flood_cause` | Reported cause of flooding | NOAA Storm Events | TEXT |  |  |
| `category` | Hurricane/tropical storm Saffir-Simpson category | NOAA Storm Events | TEXT |  |  |
| `tor_f_scale` | Fujita or Enhanced Fujita tornado rating | NOAA Storm Events | TEXT |  |  |
| `tor_length` | Length of tornado path | NOAA Storm Events | TEXT |  | miles |
| `tor_width` | Maximum width of tornado path | NOAA Storm Events | TEXT |  | yards |
| `tor_other_wfo` | Next NWS WFO if tornado crossed WFO boundaries | NOAA Storm Events | TEXT |  |  |
| `tor_other_cz_state` | Next state if tornado crossed state boundaries | NOAA Storm Events | TEXT |  |  |
| `tor_other_cz_fips` | Next county/zone FIPS if tornado crossed boundaries | NOAA Storm Events | TEXT |  |  |
| `tor_other_cz_name` | Next county/zone name if tornado crossed boundaries | NOAA Storm Events | TEXT |  |  |
| `begin_range` | Distance from reference location at event start | NOAA Storm Events | TEXT |  | miles |
| `begin_azimuth` | Compass direction from reference location at event start | NOAA Storm Events | TEXT |  |  |
| `begin_location` | Reference city/town at event start | NOAA Storm Events | TEXT |  |  |
| `end_range` | Distance from reference location at event end | NOAA Storm Events | TEXT |  | miles |
| `end_azimuth` | Compass direction from reference location at event end | NOAA Storm Events | TEXT |  |  |
| `end_location` | Reference city/town at event end | NOAA Storm Events | TEXT |  |  |
| `begin_lat` | Starting latitude of the event | NOAA Storm Events | DOUBLE PRECISION |  | degrees |
| `begin_lon` | Starting longitude of the event | NOAA Storm Events | DOUBLE PRECISION |  | degrees |
| `end_lat` | Ending latitude of the event | NOAA Storm Events | DOUBLE PRECISION |  | degrees |
| `end_lon` | Ending longitude of the event | NOAA Storm Events | DOUBLE PRECISION |  | degrees |
| `episode_narrative` | Detailed narrative description of the overarching weather episode | NOAA Storm Events | TEXT |  |  |
| `event_narrative` | Detailed narrative description of the specific storm event | NOAA Storm Events | TEXT |  |  |
| `data_source` | Origin system for the storm data record | NOAA Storm Events | TEXT |  |  |

## Database table: `storm_fatalities_10yr`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Individual fatality records linked to severe weather events in the NOAA Storm Events Database (2015–2025) |
| **Row unit** | One fatality |
| **Primary key** | `fatality_id` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `fat_yearmonth` | Year and month of fatality (YYYYMM) | NOAA Storm Events | INTEGER |  |  |
| `fat_day` | Day of month of fatality | NOAA Storm Events | INTEGER |  | days |
| `fat_time` | Time of fatality (HHMM) | NOAA Storm Events | TEXT |  |  |
| `fatality_id` | Unique ID assigned by NWS to the fatality record | NOAA Storm Events | BIGINT | X |  |
| `event_id` | Associated storm event ID (references `storm_details_10yr.event_id`) | NOAA Storm Events | BIGINT |  |  |
| `fatality_type` | Indicates Direct (`D`) or Indirect (`I`) fatality | NOAA Storm Events | TEXT |  |  |
| `fatality_date` | Formatted date and time of fatality | NOAA Storm Events | TEXT |  |  |
| `fatality_age` | Age of the deceased | NOAA Storm Events | INTEGER |  | years |
| `fatality_sex` | Sex of the deceased | NOAA Storm Events | TEXT |  |  |
| `fatality_location` | Setting/location where fatality occurred (e.g., Vehicle, Permanent Home) | NOAA Storm Events | TEXT |  |  |
| `event_yearmonth` | Year and month of the parent storm event (YYYYMM) | NOAA Storm Events | INTEGER |  |  |

## Database table: `storm_locations_10yr`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Geographic coordinates and reference points associated with storm events (2015–2025) |
| **Row unit** | One event location |
| **Primary key** | `(event_id, location_index)` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `yearmonth` | Year and month of event (YYYYMM) | NOAA Storm Events | INTEGER |  |  |
| `episode_id` | ID assigned by NWS to the broader weather episode | NOAA Storm Events | BIGINT |  |  |
| `event_id` | Associated storm event ID (references `storm_details_10yr.event_id`) | NOAA Storm Events | BIGINT | X |  |
| `location_index` | Sequential index for multiple points describing a single event | NOAA Storm Events | INTEGER | X |  |
| `range` | Distance from the reference city/town | NOAA Storm Events | NUMERIC |  | miles |
| `azimuth` | Compass direction from the reference city/town | NOAA Storm Events | TEXT |  |  |
| `location` | Name of the reference city or town | NOAA Storm Events | TEXT |  |  |
| `latitude` | Latitude of the event point | NOAA Storm Events | DOUBLE PRECISION |  | degrees |
| `longitude` | Longitude of the event point | NOAA Storm Events | DOUBLE PRECISION |  | degrees |
| `lat2` | Secondary latitude format string | NOAA Storm Events | TEXT |  |  |
| `lon2` | Secondary longitude format string | NOAA Storm Events | TEXT |  |  |

## Database table: `ghcn_daily_5yrs`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Raw long-format GHCN-Daily weather observations over 5 years; staged here before pivoting into `ghcn_daily_wide` |
| **Row unit** | One daily weather measurement of one meteorological variable at one station on one day |
| **Primary key** | `(station_id, obs_date, element)` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `station_id` | GHCN station ID | GHCN-Daily | VARCHAR(11) | X |  |
| `obs_date` | Observation date | GHCN-Daily | DATE | X |  |
| `element` | 4-character meteorological variable code (e.g., `TMAX`, `PRCP`) | GHCN-Daily | VARCHAR(4) | X |  |
| `value` | Measured value (scaled integer per GHCN specification) | GHCN-Daily | INTEGER |  | element-dependent |
| `m_flag` | Measurement flag | GHCN-Daily | VARCHAR(1) |  |  |
| `q_flag` | Quality flag | GHCN-Daily | VARCHAR(1) |  |  |
| `s_flag` | Source flag | GHCN-Daily | VARCHAR(1) |  |  |
| `obs_time` | Time of observation (HHMM) | GHCN-Daily | VARCHAR(4) |  |  |

## Database table: `zillow_county_monthly`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Monthly Zillow Home Value Index (ZHVI) across all home types by U.S. county |
| **Row unit** | Zillow Home Value Index (ZHVI) for all homes in one county for one month |
| **Primary key** | `(region_id, obs_date)` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `region_id` | Zillow unique region identifier | Zillow Research | INTEGER | X |  |
| `fips` | 5-digit state + county FIPS code (e.g., `06037`) | Zillow Research | VARCHAR(5) |  |  |
| `region_name` | County name (e.g., `Los Angeles County`) | Zillow Research | TEXT |  |  |
| `state` | Two-letter state abbreviation | Zillow Research | CHAR(2) |  |  |
| `metro` | Associated metropolitan statistical area name | Zillow Research | TEXT |  |  |
| `size_rank` | Zillow market size rank | Zillow Research | INTEGER |  |  |
| `obs_date` | Observation date (last day of the month) | Zillow Research | DATE | X |  |
| `zhvi` | Zillow Home Value Index | Zillow Research | NUMERIC(12, 2) |  | USD |

## Database table: `county_population`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Annual U.S. county population estimates |
| **Row unit** | US Census Bureau annual population estimate for one county for one year |
| **Primary key** | `(fips, obs_year)` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `fips` | 5-digit state + county FIPS code | US Census Bureau | VARCHAR(5) | X |  |
| `obs_year` | Calendar year of population estimate | US Census Bureau | INTEGER | X | year |
| `state_name` | State name | US Census Bureau | TEXT |  |  |
| `county_name` | County name | US Census Bureau | TEXT |  |  |
| `population` | Estimated total county population | US Census Bureau | INTEGER |  | people |

## Database table: `ghcn_daily_wide`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Pivoted wide-format GHCN-Daily weather observations (2021–2026), range-partitioned annually by `obs_date` |
| **Row unit** | One station on one day with all meteorological measurements |
| **Primary key** | `(station_id, obs_date)` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `station_id` | GHCN station ID (references `stations.station_id`) | GHCN-Daily (transformed) | VARCHAR(11) | X |  |
| `obs_date` | Observation date (partition key, 2021–2026) | GHCN-Daily (transformed) | DATE | X |  |
| `tmax` | Maximum daily temperature (\>= `tmin`) | GHCN-Daily (transformed) | INTEGER |  | tenths of °C |
| `tmin` | Minimum daily temperature (\<= `tmax`) | GHCN-Daily (transformed) | INTEGER |  | tenths of °C |
| `prcp` | Daily precipitation (\>= 0) | GHCN-Daily (transformed) | INTEGER |  | tenths of mm |
| `snow` | Daily snowfall (\>= 0) | GHCN-Daily (transformed) | INTEGER |  | mm |
| `wt03` | Weather type flag: thunder | GHCN-Daily (transformed) | INTEGER |  |  |
| `wt05` | Weather type flag: hail | GHCN-Daily (transformed) | INTEGER |  |  |
| `wsf5` | Fastest 5-second wind speed (\>= 0) | GHCN-Daily (transformed) | INTEGER |  | tenths of m/s |

## Database table: `state_seasonal_weather_exposure`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Aggregated seasonal exposure of population and property value to severe weather hazards by U.S. state (2021–2026) |
| **Row unit** | All types of severe weather exposure to people and property in one state in one season of one year |
| **Primary key** | `(state_name, obs_year, season)` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `state_name` | State name | Derived (GHCN + Census + Zillow) | TEXT | X |  |
| `obs_year` | Observation year (2021–2026) | Derived (GHCN + Census + Zillow) | INTEGER | X | year |
| `season` | Meteorological season (`1_Winter`, `2_Spring`, `3_Summer`, `4_Fall`) | Derived (GHCN + Census + Zillow) | TEXT | X |  |
| `total_state_population` | Total population of the state (\> 0) | Derived (US Census Bureau) | BIGINT |  | people |
| `hail_person_days` | Cumulative person-days exposed to hail | Derived | NUMERIC |  | person-days |
| `thunder_person_days` | Cumulative person-days exposed to thunder | Derived | NUMERIC |  | person-days |
| `wind_person_days` | Cumulative person-days exposed to high wind | Derived | NUMERIC |  | person-days |
| `rain_person_days` | Cumulative person-days exposed to heavy rain | Derived | NUMERIC |  | person-days |
| `snow_person_days` | Cumulative person-days exposed to snow | Derived | NUMERIC |  | person-days |
| `total_person_days` | Total person-days exposed across all weather hazards | Derived | NUMERIC |  | person-days |
| `hail_dollar_days` | Cumulative home value dollar-days exposed to hail | Derived | NUMERIC |  | USD-days |
| `thunder_dollar_days` | Cumulative home value dollar-days exposed to thunder | Derived | NUMERIC |  | USD-days |
| `wind_dollar_days` | Cumulative home value dollar-days exposed to high wind | Derived | NUMERIC |  | USD-days |
| `rain_dollar_days` | Cumulative home value dollar-days exposed to heavy rain | Derived | NUMERIC |  | USD-days |
| `snow_dollar_days` | Cumulative home value dollar-days exposed to snow | Derived | NUMERIC |  | USD-days |
| `total_dollar_days` | Total home value dollar-days exposed across all weather hazards | Derived | NUMERIC |  | USD-days |

## Database table: `acs_county`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | American Community Survey (ACS) 5-year estimates of county population and median home value |
| **Row unit** | One county in one ACS 5-year release |
| **Primary key** | `(fips, acs_year)` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `fips` | 5-digit county FIPS code | US Census ACS 5-Year (`src/load_acs.py`) | VARCHAR(5) | X |  |
| `acs_year` | Final year of the 5-year ACS release period (\>= 2009, e.g., 2024 = 2020–2024) | US Census ACS 5-Year (`src/load_acs.py`) | INTEGER | X | year |
| `population` | Total population estimate (`B01003_001`) | US Census ACS 5-Year (`src/load_acs.py`) | INTEGER |  | people |
| `population_moe` | Margin of error for population estimate; NULL when unavailable | US Census ACS 5-Year (`src/load_acs.py`) | INTEGER |  | people |
| `median_home_value` | Median owner-occupied home value (`B25077_001`); NULL when suppressed | US Census ACS 5-Year (`src/load_acs.py`) | INTEGER |  | USD |
| `median_home_value_moe` | Margin of error for median home value | US Census ACS 5-Year (`src/load_acs.py`) | INTEGER |  | USD |

## Database table: `nws_zone_county`

|  |  |
|-------------------|-----------------------------------------------------|
| **Description** | Historical crosswalk mapping NWS public forecast zones to U.S. counties across file vintages |
| **Row unit** | One NWS public forecast zone and one county it covers, in one version of the zone-county file |
| **Primary key** | `(vintage, state_fips, zone, fips)` |
| **Referenced by** |  |

| Field | Description | Data source | Data type | Key | Units |
|------------|------------|------------|------------|------------|------------|
| `vintage` | Effective date of the NWS zone-county correlation file | NWS Zone-County File (`src/load_nws_zones.py`) | DATE | X |  |
| `state_abbr` | Two-letter state abbreviation | NWS Zone-County File (`src/load_nws_zones.py`) | CHAR(2) |  |  |
| `state_fips` | 2-digit FIPS code of the zone's state (may differ from county's state) | NWS Zone-County File (`src/load_nws_zones.py`) | CHAR(2) | X |  |
| `zone` | 3-digit NWS forecast zone number (0–999) | NWS Zone-County File (`src/load_nws_zones.py`) | INTEGER | X |  |
| `zone_name` | Name of the NWS forecast zone | NWS Zone-County File (`src/load_nws_zones.py`) | TEXT |  |  |
| `cwa` | County Warning Area (NWS office responsible for the zone) | NWS Zone-County File (`src/load_nws_zones.py`) | TEXT |  |  |
| `fips` | 5-digit county FIPS code covered by the zone | NWS Zone-County File (`src/load_nws_zones.py`) | VARCHAR(5) | X |  |
| `county_name` | Name of the county covered by the zone | NWS Zone-County File (`src/load_nws_zones.py`) | TEXT |  |  |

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
3.  **Validate:** count duplicate station-dates, negative precipitation,
    `tmax` below `tmin`, and unknown stations. If any check fails, stop;
    the transaction rolls back and nothing changes.
4.  **Merge:** insert new rows and update changed ones, matched on
    `(station_id, date)`. An identical rerun changes nothing.
5.  **Log:** record the counts in `ingestion_runs`.

## Program: `src/refresh_zillow.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Pulls new monthly Zillow All Homes by County data and appends them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--start`, `--end` (exclusive), `--dry-run`, `--skip-download` |
| **Output** | Prints rows staged, inserted, and updated. E.g. "3070 rows staged, 0 inserted, 0 updated." Adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** read the source rows for the date range. It also creates
    a 5-character FIPS code from the state code and municipal code,
    converts the month columns into long-format rows, drops rows with
    NULL Zillow values, and rounds Zillow values to 2 decimal places to
    reflect dollar-and-cent digits.
2.  **Stage:** copy them into a temporary staging table.
3.  **Validate:** One row unit should be the Zillow Home Value Index
    (ZHVI) for all homes in one county for one month. So the queries
    look for two rows with the same region ID and observation date, NULL
    or negative Zillow values, non-5-digit FIPS codes, state codes that
    are not two characters, and missing keys. If any of the checks fail,
    the transaction aborts, and no changes are committed.
4.  **Merge:** insert new rows and update changed ones, matched on
    `(region_id, obs_date)`. An identical rerun changes nothing. It
    counts the number of rows that have been updated and the number of
    rows that have been inserted.
5.  **Log:** record the refresh in `ingestion_runs` with the source name
    and the numbers of rows staged, rows inserted, and rows updated.

## Program: `src/refresh_stations_and_inventory.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Pulls new daily GHCN station and inventory data and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--dry-run`, `--skip-download` |
| **Output** | Prints rows staged, inserted, and updated for `stations` and `ghcn_inventory`; adds a row for each file to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** download `ghcnd-stations.txt` and `ghcnd-inventory.txt`
    (unless `--skip-download` is passed), read the files for `USW` and
    `USC` stations.
2.  **Stage:** copy the rows into temporary `stage_stations` and
    `stage_inventory` tables.
3.  **Validate:** count duplicate stations, missing or invalid
    coordinates, duplicate station-elements, start years after end
    years, and inventory rows with unknown stations. If any check fails,
    the transaction rolls back and nothing changes.
4.  **Merge:** insert new rows and update changed ones: first in
    `stations` matched on `station_id`, and then in `ghcn_inventory`
    matched on `(station_id, element)`. If longitude and latitude values
    change, merge() resets FIPS to NULL so that calling
    `load_geocoder_api.py` can assign a new FIPS code. An identical
    rerun changes nothing.
5.  **Log:** record the refresh for both files in `ingestion_runs` and
    the numbers of rows staged, inserted, and updated.

## Program: `src/refresh_census.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Pulls yearly US Census county population estimates and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--csv`, `--start-year`, `--end-year` (inclusive), `--dry-run`, `--skip-download` |
| **Output** | Prints rows staged, inserted, and updated; adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** download and read the census CSV, filter for county-level
    rows, build a 5-digit FIPS code from the state and county codes, and
    convert the wide-format yearly columns into long-format rows.
2.  **Stage:** copy the rows into a temporary staging table
    `stage_county_population`.
3.  **Validate:** check staging table for duplicate `(fips, obs_year)`
    keys, invalid 5-digit FIPS codes, missing or out-of-range years,
    missing state or county names, and missing or negative population
    values. If any check fails, roll back the entire transaction so that
    nothing changes.
4.  **Merge:** insert new rows and update changed ones in
    `county_population`, matched on `(fips, obs_year)`. Running the
    refresh again changes nothing.
5.  **Log:** record the refresh and counts of staged, inserted, and
    updated rows in `ingestion_runs`.

## Program: `src/refresh_ghcn_daily.py`

> Note: This script refreshes the wide-format table `ghcn_daily_wide`,
> not the long-format table `ghcn_daily_5yrs`.

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Downloads 2026 daily GHCN weather observations, pivots them to wide format, and upserts them safely into `ghcn_daily_wide` |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--start`, `--end` (exclusive), `--skip-download`, `--dry-run` |
| **Output** | Prints wide rows staged, inserted, and updated; adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** download `2026.csv.gz` from NOAA (unless
    `--skip-download` is set), read the file for rows with `USW` and
    `USC` stations, target elements (`PRCP`, `TMAX`, `TMIN`, `SNOW`,
    `WT03`, `WT05`, `WSF5`), empty quality flags, and dates in
    `[start, end)`.
2.  **Stage:** copy the long-format rows into a temporary
    `stage_ghcn_long` table, then pivot them by `(station_id, obs_date)`
    into a temporary `stage_ghcn_wide` table.
3.  **Validate:** check staging table for duplicate
    `(station_id, obs_date)` rows, dates outside 2026, negative
    precipitation, negative snowfall, and unknown stations not in
    `stations`. If any check fails, roll back the entire transaction so
    that nothing changes.
4.  **Merge:** insert new rows and update changed ones in
    `ghcn_daily_wide`, matched on `(station_id, obs_date)`. Running the
    refresh again changes nothing.
5.  **Log:** record the source name and counts of staged, inserted, and
    updated rows in `ingestion_runs`.

## Program: `src/refresh_nws.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Pulls NWS zone-to-county correlation files and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--dry-run`, `--skip-download` |
| **Output** | Prints rows staged, inserted, and updated for `nws_zone_county`; adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** download the configured NWS `.dbx` correlation files
    (unless `--skip-download` is passed), parse pipe-delimited rows,
    infer each zone's 2-digit state FIPS code from majority county state
    membership, and pair each vintage date with
    `(state_fips, zone, fips)`[cite: 26].
2.  **Stage:** copy the rows into a temporary `stage_nws_zone_county`
    table.
3.  **Validate:** count duplicate `(vintage, state_fips, zone, fips)`
    keys, invalid 2-digit state FIPS codes, invalid 5-digit county FIPS
    codes, out-of-range zone numbers (`0`–`999`), and missing zone or
    county names. If any check fails, the transaction rolls back and
    nothing changes.
4.  **Merge:** insert new rows and update changed ones in
    `nws_zone_county` matched on `(vintage, state_fips, zone, fips)`. An
    identical rerun changes nothing.
5.  **Log:** record the refresh in `ingestion_runs` along with the
    numbers of rows staged, inserted, and updated.

## Program: `src/refresh_acs.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Pulls Census ACS 5-year county population and median home value files and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--years`, `--dry-run`, `--skip-download` |
| **Output** | Prints rows staged, inserted, and updated for `acs_county`; adds a row to `ingestion_runs` |

**Pseudocode**

1.  **Fetch:** download `acsdt5y<year>-b01003.dat` (population) and
    `acsdt5y<year>-b25077.dat` (median home value) for each requested
    year (unless `--skip-download` is passed), filter for county rows
    (`0500000US`), convert negative Census suppression codes to `NULL`,
    and join estimates and margins of error by `(fips, acs_year)`[cite:
    27].
2.  **Stage:** copy the rows into a temporary `stage_acs` table.
3.  **Validate:** count duplicate `(fips, acs_year)` keys, missing or
    negative population values, invalid 5-digit county FIPS codes, and
    years with fewer than 3,000 counties[cite: 27]. If any check fails,
    the transaction rolls back and nothing changes[cite: 27].
4.  **Merge:** insert new rows and update changed ones in `acs_county`
    matched on `(fips, acs_year)`. An identical rerun changes
    nothing[cite: 27].
5.  **Log:** record the refresh in `ingestion_runs` along with the
    numbers of rows staged, inserted, and updated[cite: 27].

## Program: `src/load_zillow.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Performs a full truncate-and-load of monthly Zillow All Homes by County data from 2021 onward |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load (superseded by `src/refresh_zillow.py`) |
| **Parameters** | None (uses hardcoded `comet` schema and CSV path) |
| **Output** | Prints rows prepared and loaded into `zillow_county_monthly` |

**Pseudocode**

1.  **Fetch:** download and read the Zillow CSV, build 5-digit FIPS
    codes from state codes and municipal codes, convert the monthly
    columns into long-format rows, drop rows with missing Zillow values,
    round values to 2 decimal places, and filter for dates from
    `2021-01-01` onward.
2.  **Truncate:** delete all existing rows in `zillow_county_monthly`.
3.  **Load:** bulk-copy the prepared rows directly into
    `zillow_county_monthly` via `COPY FROM STDIN`.

## Program: `src/load_census.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Performs a full truncate-and-load of 2021–2025 US Census county population estimates into `comet.county_population` |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load (superseded by `src/refresh_census.py`) |
| **Parameters** | None (uses hardcoded `comet` schema and `data/raw/Census/co-est2025-alldata.csv`) |
| **Output** | Prints rows prepared and rows loaded into `comet.county_population` |

**Pseudocode**

1.  **Fetch:** read the census CSV, filter for county-level rows, build
    5-digit FIPS codes from state and municipal codes, and convert the
    yearly columns into long-format rows.
2.  **Truncate:** drop all existing rows in `comet.county_population`.
3.  **Load:** bulk-copy the prepared rows directly into
    `comet.county_population` via `COPY FROM STDIN`.

## Program: `src/load_geocoder_api.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Matches 5-digit county FIPS codes to the latitude and longitude of weather stations in `comet.stations` via the U.S. Census Geocoder API |
| **Type** | Python script (API update) |
| **Status** | Initial load and refresh |
| **Parameters** | None (uses hardcoded `comet` schema) |
| **Output** | Prints total stations queried, progress every 2,500 stations, and the count of FIPS codes matched or updated. |

**Pseudocode**

1.  **Fetch:** add the FIPS code column to `comet.stations` if it does
    not already exist, then query all stations where FIPS is NULL and
    longitude and latitude have values.
2.  **Geocode:** send parallel requests across 20 worker threads to the
    U.S. Census Geocoder coordinates endpoint using each station's
    longitude and latitude to extract the 5-digit FIPS code.
3.  **Update:** update `comet.stations` with the FIPS codes using
    `executemany`.

## Program: `src/load_ghcn_daily.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Performs a full truncate-and-load of filtered GHCN daily weather observations from local CSV and CSV.GZ files into `ghcn_daily_5yrs` |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load |
| **Parameters** | None (uses hardcoded `comet` schema and `data/raw/GHCN` directory) |
| **Output** | Prints rows loaded per file and total rows loaded across all files |

**Pseudocode**

1.  **Truncate:** delete all existing rows in `ghcn_daily_5yrs` inside a
    single transaction.
2.  **Filter and Stream:** loop through all `.csv` and `.csv.gz` files
    in `data/raw/GHCN`, keeping only rows that start with `USW` or
    `USC`, match target weather elements (`PRCP`, `TMAX`, `TMIN`,
    `SNOW`, `WT03`, `WT05`, `WSF5`), and have an empty quality flag.
3.  **Load:** stream the filtered rows directly into `ghcn_daily_5yrs`
    via `COPY FROM STDIN`. Roll back the entire load if any step fails.

## Program: `src/load_stations_and_inventory.py`

|  |  |
|------------------------------------|------------------------------------|
| **Description** | Performs a full truncate-and-load of `USW` and `USC` station metadata and inventory records into `stations` and `ghcn_inventory` |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load (superseded by `src/refresh_stations_inventory.py`) |
| **Parameters** | None (uses hardcoded `comet` schema and `.txt` files in `data/raw/GHCN`) |
| **Output** | Prints rows loaded into `stations` and rows loaded into `ghcn_inventory` |

**Pseudocode**

1.  **Truncate:** clear `stations` and `ghcn_inventory` using
    `TRUNCATE TABLE ... CASCADE`.
2.  **Load Stations:** read columns (`station_id`, `name`, `state`,
    `lat`, `lon`, `elevation`) for `USW` and `USC` rows in
    `ghcnd-stations.txt` and bulk-copy them directly into `stations`
    first via `COPY FROM STDIN`. Bulk-copy into `ghcn_inventory` second,
    since `ghcn_inventory` has a foreign key on `station_id`.
3.  **Load Inventory:** read columns (`station_id`, `lat`, `lon`,
    `element`, `first_year`, `last_year`) for `USW` and `USC` rows in
    `ghcnd-inventory.txt` and bulk-copy them directly into
    `ghcn_inventory` via `COPY FROM STDIN`.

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

> Note: This script is a table transformation that helps answer client
> query 2. It pivots the raw long-format data from `ghcn_daily_5yrs`
> into the wide-format `ghcn_daily_wide` table (2021–2026) and truncates
> `ghcn_daily_5yrs` to save storage. Run this script to build
> `ghcn_daily_wide` before running `refresh_ghcn_daily.py`

|  |  |
|------------------------------------|------------------------------------|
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
|------------------------------------|------------------------------------|
| **Client question** | How does severe weather exposure (e.g., hail) vary by season across targeted regions, and what are the implications for seasonal asset pricing? |
| **Row unit** | One state in one season of one year (2021–2025) |
| **Test** | None |

| Field | Description | Source |
|------------------------|------------------------|------------------------|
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
