---
editor_options:
 markdown:
   wrap: 72
---


# Technical specification: Comet Climate Risk




## Document header


|  |  |
|----|----|
| **Document name** | TS_comet_comet-data-engineering |
| **Authors** | Gaku Aihara, Jeremy Li, Jordan Liu |
| **Created on** | 2026-11-20 |
| **Repository** | https://github.com/JordanLiu112/comet-data-engineering/tree/main |
| **Knowledge transfer log** | [`docs/kt-log.md`](kt-log.md) |


## Sign-offs


| Role                         | Name | Date |
|------------------------------|------|------|
| Builders (development)       | Comet (Gaku Aihara, Jeremy Li, Jordan Liu) | 2026-11-20 |
| Receivers (taking ownership) | Cupid (Richard Jiang, Brandon Cheung, April Geng, Snehil Rayal) | 2026-11-23 (expected) |


## Revision history


| Author | Reason for revision | Version | Date | Git tag or commit |
|--------|---------------------|---------|------|-------------------|
| Gaku, Jeremy, Jordan | Initial authoring   | 1.0     | 2026-11-20 | `handoff`         |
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


> Every file a receiver needs to run or change the system.


| Object | Type | Description |
|----|----|----|
| `sql/schema.sql` | SQL script | Creates every table, primary/foreign key, index, and data check in the `comet` schema |
| `src/load_geocoder_api.py` | Program | Looks up missing 5-digit county FIPS codes for the stations table using the U.S. Census Geocoder API |
| `src/refresh_nws.py` | Program | Refresh that downloads NWS zone-to-county correlation files, checks them, and updates `nws_zone_county` safely |
| `src/refresh_acs.py` | Program | Refresh that downloads Census ACS 5-year county population and median home value files, checks them, and updates `acs_county` safely |
| `src/refresh_stations_and_inventory.py` | Program | Refresh that downloads station and inventory `.txt` files from NOAA and updates `stations` and `ghcn_inventory` safely |
| `src/refresh_ghcn_daily.py` | Program | Refresh that downloads new 2026 daily weather data from NOAA, converts it to wide format, and updates `ghcn_daily_wide_2026` safely |
| `src/refresh_NOAA.py` | Program | Refresh that downloads the latest NOAA Storm Events CSVs and updates `storm_details_10yr`, `storm_fatalities_10yr`, `storm_locations_10yr`, and `storm_details_60yr` safely |
| `src/refresh_zillow.py` | Program | Refresh that downloads smoothed, seasonally adjusted county-level Zillow values for all homes, converts the data to long format, and updates `zillow_county_monthly` safely |
| `src/refresh_census.py` | Program | Refresh that downloads annual county population estimates from the U.S. Census Bureau, converts them to long format, and updates `county_population` safely |
| `src/report_q01.py` | Program | Client report that compares 2016–2020 vs. 2021–2025 flood property damage, frequency, and severity by state |
| `src/report_q02.py` | Program | Client report that shows seasonal severe weather exposure and risk by state, year, season, and weather hazard type |
| `src/report_q03.py` | Program | Client report that tracks billion-dollar storm events, episodes per year, and total damage by decade |
| `src/report_q04.py` | Program | Client report that compares property damage, fatalities, and exposed population across weather hazard types |
| `sql/queries/q01-flood-property-damage.sql` | Queries | Client query that analyzes 2016–2025 flood property damage trends, storm episode concentration, and inflation-adjusted changes |
| `sql/queries/q02-extreme-weather-variance/01_transform_ghcn_wide.sql` | Queries | SQL script that converts the long-format `ghcn_daily_5yrs` table into the wide-format `ghcn_daily_wide` table |
| `sql/queries/q02-extreme-weather-variance/02_production_script.sql` | Queries | SQL script that combines weather, station, population, and home value tables to build the `state_seasonal_weather_exposure` table |
| `sql/queries/q02-extreme-weather-variance/03_data_visualization.sql` | Queries | Redundant SQL script that selects all columns and rows from `state_seasonal_weather_exposure` for making a Part II visualization without rebuilding the table |
| `sql/queries/q03-billion-dollar-events-by-decade.sql` | Queries | Client query that tracks trends in billion-dollar storm events and episodes per decade from the 1960s to the 2020s |
| `sql/queries/q04-damage-vs-fatalities-by-hazard.sql` | Queries | Client query that compares storm deaths against recorded property damage from 2021–2025 |
| `sql/tests/t01_noaa_60yr.sql` | Tests | Checks `storm_details_60yr` table for unique event IDs, valid years, and coverage for 2016–2025 data. |
| `sql/tests/t01_noaa_dryrun.py` | Tests | Checks the dry run of `refresh_noaa.py` to confirm table row counts and `ingestion_runs` logs remain unchanged. |
| `sql/tests/t01_noaa_refresh.sql` | Tests | Checks `storm_details_10yr` and `storm_fatalities_10yr` tables for unique event IDs, matching dates, and valid links. |
| `sql/tests/t01-q01-flood-property-damage.sql` | Tests | Checks flood damage data and the `storm_details_10yr` table for valid values, returning zero rows when valid. |
| `sql/tests/t02_geocoder_api.sql` | Tests | Checks `stations` table for NULL handling, empty updates, and correct FIPS codes, returning zero rows when valid. |
| `sql/tests/t02_load_ghcn.sql` | Tests | Checks `ghcn_daily_5yrs` table for estimated row counts before and after its truncation, returning zero rows when valid.. |
| `sql/tests/t02_refresh_zillow.sql` | Tests | Checks `zillow_county_monthly` table and `ingestion_runs` log for row counts and plausible home values, returning zero rows when valid.. |
| `sql/tests/t02-county-pop.sql` | Tests | Checks `county_population` table for valid FIPS codes, years, names, and positive populations, returning zero rows when valid. |
| `sql/tests/t02-q02-exposure.sql` | Tests | Checks `state_seasonal_weather_exposure` table against an alternative calculation and verify the total values, returning zero rows when valid. |
| `sql/tests/t02-refresh-ghcn-wide.sql` | Tests | Checks `ghcn_daily_wide` table and `ingestion_runs` log for row counts, recently loaded dates, and plausible weather values, returning zero rows when valid. |
| `sql/tests/t02-stations-inventory-census.sql` | Tests | Checks `stations`, `ghcn_inventory`, and `county_population` tables for row counts, year ranges, and table storage sizes, returning zero rows when valid. |
| `sql/tests/t03-billion-dollar-events-match.sql` | Tests | Checks `storm_details_60yr` data against alternative calculations, returning zero rows when valid. |
| `sql/tests/t04-q04-hazard-inputs.sql` | Tests | Checks `storm_details_10yr`, `acs_county`, `nws_zone_county`, and `storm_fatalities_10yr` tables for valid values and mapping coverage, returning zero rows when successful. |


## High-level technical overview


The Comet Climate Risk system is a PostgreSQL database built for a property and casualty insurance company's underwriting and exposure team. It combines weather and storm data to help analysts identify geographic and seasonal patterns in severe weather risk, examine changes in property damage, and distinguish between the frequency and severity of storm events. The system supports regional risk assessment and decisions but does not predict losses for individual properties or calculated insurance premiums. Our sources consist of GHCN-Daily meteorological data, NOAA storm events data, Zillow home value data, and US Census Bureau data. Our scope consists of the continental US, which was one of our most important design decisions. This greatly increased the amount of data and the complexity of our queries. Our year coverage varies by client query. The first client query covers the last ten years and the third covers the last sixty. The second and fourth queries cover 2021-2025. Other countries and years are out of scope, because they are not needed for the client’s questions. We also dropped meteorological observations of fog, sand, and mist, which were not considered severe weather elements that were damaging to property and relevant to the client. 






## Process flow diagram


```mermaid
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


> Every table, its primary and foreign keys, and how the tables relate. Once your tables exist, compare it with VS Code's **Visualize Schema** on your team's schema: every line here should match a foreign key there.


```mermaid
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


- If one station reports a severe weather event (e.g. heavy snow) in a county and passes automated quality checks, then it is assumed that a severe weather event has occurred in that county for that day, even if other stations within the county do not record severe weather on that day.
- The yearly county populations estimate from the US Census Bureau is reliable, and there is little to no change in county population from month to month.
- We assume that NOAA's reported property damage estimates are sufficiently consistent across states and years to allow comparisons of flood-related financial losses. However, these estimates may be incomplete or inaccurate, so our results reflect reported damage rather than the true total economic impact of flooding.




## Dependencies


> Every source the system loads, plus anything else it needs to run.


| Source | Where it comes from | Access and terms | Updates | Tables it feeds |
|---------------|---------------|---------------|---------------|---------------|
| GHCN-Daily station list and inventory (`ghcnd-stations.txt`, `ghcnd-inventory.txt`) | NOAA NCEI, <https://www.ncei.noaa.gov/pub/data/ghcn/daily/> | Public; no account needed | Daily | `stations`, `ghcn_inventory` |
| GHCN-Daily yearly observations (`by_year/<year>.csv.gz`) | NOAA NCEI, <https://www.ncei.noaa.gov/pub/data/ghcn/daily/by_year/> | Public; no account needed | Daily | `ghcn_daily_5yrs` → `ghcn_daily_wide` via the q02 transform; 2026 data is refreshed directly into `ghcn_daily_wide` |
| Census Geocoder (coordinates → county) | U.S. Census Bureau API, <https://geocoding.geo.census.gov/geocoder/geographies/coordinates> | Public; no API key needed | On demand, but geographies hardly change | `stations.fips` |
| NOAA Storm Events (details, fatalities, locations) | NOAA NCEI, <https://www.ncei.noaa.gov/pub/data/swdi/stormevents/csvfiles/> | Public; no account needed | Monthly; past years are revised with a new `_c<date>` suffix | `storm_details_10yr`, `storm_fatalities_10yr`, `storm_locations_10yr`, `storm_details_60yr` |
| NWS zone–county correlation file (`bp<date>.dbx`) | NWS GIS, <https://www.weather.gov/gis/ZoneCounty> | Public; no account needed | A few times a year, when zones are renumbered | `nws_zone_county` |
| Zillow Home Value Index (ZHVI), all homes, smoothed and seasonally adjusted, by county | Zillow Research, <https://www.zillow.com/research/data/> | Public; no account needed | Monthly, mid-month | `zillow_county_monthly` |
| County population estimates (`co-est2025-alldata.csv`) | U.S. Census Bureau Population Estimates Program, <https://www2.census.gov/programs-surveys/popest/datasets/> | Public; no account needed | Yearly, each spring | `county_population` |
| American Community Survey 5-year summary files | U.S. Census Bureau, <https://www2.census.gov/programs-surveys/acs/summary_file/> | Public; no API key needed | Yearly, each December | `acs_county` |


**Software and services**


- **Python 3.13** (3.11 or newer) and the pinned packages in `requirements.txt`:
 `course-db` (course connection helper), `psycopg[binary]`, `azure-identity`,
 `pandas`, `requests`, `matplotlib`, `seaborn`, `plotnine`, and the Jupyter packages
 Quarto uses to run Python (`ipykernel`, `nbclient`, `nbformat`, `pyyaml`).
- **Course PostgreSQL server** `mads_f26`, team schema `comet`, signed in with a CMU
 account through Microsoft Entra ID (no password; `az login --allow-no-subscriptions`
 helps if the browser sign-in fails). The schema has a 8 GB storage budget.
- **Quarto** to render `reports/report.qmd`.
- **Network access** from the machine running the loaders to the NOAA, Census, and NWS
 sites above. Zillow has no stable download link, so the URL must be updated or its CSV must be placed in `data/raw/Zillow/` by hand before `src/refresh_zillow.py` runs.
- **Order of loading:** `sql/schema.sql` first; then stations and inventory before the
 geocoder and the GHCN-Daily weather (`ghcn_daily_wide` has a foreign key to `stations`); then the q02 transform; the Storm Events, NWS zone, Zillow, Census, and ACS loads are independent of each other.




## Roles and authorizations


| Role | Who holds it | Can do |
|----|----|----|
| `comet_write` | The builders maintain write access after the handoff on Nov 23 | Create and change tables in the team schema |
| `cupid_write` | The receivers acquire write access after Nov 23 | Create and change tables in the team schema |


## Design decisions


We chose to keep recent and historical NOAA Storm Events data in separate tables. The storm_details_10yr table contains records from 2016–2025 and is used for the more recent analyses, while storm_details_60yr contains historical records for the longer-term comparison in Question 3. We considered using the historical table for all questions, but NOAA's reporting practices and the types of events recorded have changed over time. For example, NOAA only recorded tornado, wind, and hail events before 1996. Using the more recent data for Questions 1 and 4 allows us to make comparisons across years with more consistent reporting coverage, while the historical table allows us to examine longer-term trends.
For Question 1, we chose to examine both the number of reported flood events and the average property damage per event rather than looking only at total property damage. An increase in total damage does not necessarily mean that floods are becoming more frequent, since a small number of particularly destructive events could account for most of the increase. We therefore compared the number of flood and flash flood records and the average reported damage per record between 2016–2020 and 2021–2025. For Question 3, we similarly chose to report both event counts and episode counts because a single larger storm can generate multiple NOAA event records across different counties or zones. We also calculated events per year rather than comparing decade totals directly, since the first and last decades in our dataset do not contain ten full years of observations.
We chose to filter GHCN-Daily meteorological data for observations at U.S. Cooperative Observer Network (USC) and U.S. Weather Bureau / National Weather Service (USW) stations. This was due to the meteorological data being vast and most weather stations being temporary volunteer rain gauges, which are largely unhelpful for answering the second client query about severe weather exposure. USC and USW stations usually record every day and have the equipment to measure different kinds of severe weather. We searched specifically for measurements of precipitation, snow, thunder, hail, and heavy wind, since these are clear examples of severe weather that may damage buildings or structures, which would be of interest to a Property and Casualty firm. This approach means ignoring data on other weather elements, like sand, which were considered not as relevant to the client's needs. That said, the `load_ghcn_daily.py` script has variables that define the target stations and target weather elements at the top, and these can be adjusted as one sees fit. Additionally, only quality-checked meteorological measurements with empty Q-flags are loaded, because GHCN does not remove bad measurements from its database and just adds a character in the Q-flag column. 


GHCN daily meteorological data are rearranged from a long-format table, with one row per measurement of a meteorological variable at one station on a day, to a wide-format table, with one row per station per date with measurements of chosen meteorological variables. We rejected keeping GHCN daily meteorological data in long format, because the long-format table consisted of around 50 million rows which would use up a significant amount of storage and slow down any queries that utilize the table. Pivoting to a wide table reduces the table size by around 75% while keeping all the essential data. 
We chose to use different damage measures depending on the business question being addressed. For Question 3, we combined property and crop damage to identify storm event records with at least $1 billion in total reported damage. We could have used only property damage, but including crop losses provides a broader measure of the financial impact of severe weather. For Questions 1 and 4, we focused specifically on property damage because those questions concern physical property losses. NOAA stores these damage estimates as text with suffixes such as K, M, and B, representing thousands, millions, and billions of dollars. We converted these values into numeric dollar amounts before calculating totals and comparisons so that the different damage magnitudes could be analyzed consistently.
For Question 4, we chose to compare each storm type's share of reported fatalities with its share of recorded property damage to identify hazards that may have disproportionately high human impacts relative to their reported financial losses. However, we decided not to interpret a high fatality-to-damage ratio alone as evidence that property damage was underreported, since some hazards, such as extreme heat, can cause fatalities without necessarily damaging buildings. We therefore also examined the percentage of fatal events with missing or zero recorded property damage and distinguished hazards that typically cause structural damage from those that do not. We used American Community Survey (ACS) county population data and NWS zone-to-county mappings to account for differences in population exposure. The reason why we used ACS data instead of reusing county population estimate data from client query 2 is due to the ACS summaries providing a median home value for each county, including small, rural counties that may lack weather stations or Zillow home value estimates. We also limited the analysis to 2021–2025 and required at least 10 deaths per hazard type to avoid making comparisons based on very small fatality counts.






## Known issues and limitations
NOAA Storm Events data have some limitations when comparing severe weather over time. Before 1996, the database only included a narrower range of storm types, such as tornadoes, wind, and hail. This means that the increase in reported storm events across decades may be partly due to changes in NOAA's reporting practices rather than an actual increase in severe weather. Another limitation is that the property and crop damage estimates are reported in nominal dollars, meaning they are not adjusted for inflation in Question 3. As a result, older events are less likely to meet the $1 billion threshold compared to more recent events. NOAA's damage estimates may also be incomplete, and Questions 3 and 4 effectively treat missing or unparseable damage values as zero when calculating total damage. Furthermore, the current year is partial.
Another limitation is that NOAA event records do not necessarily represent individual storms. A single storm may affect multiple counties or zones, resulting in several event records for the same larger weather event. For Question 3, we included episode counts alongside event counts to provide another way of measuring storm activity. However, one storm can still span multiple episodes, and episode IDs are unavailable for older records. We also calculated events per year to account for decades with fewer than ten years of data, although this does not fully account for gaps in historical reporting.
For Question 1, we limited our analysis to Flood and Flash Flood records from 2016–2025, meaning that damage associated with other storm types is not included in the main comparison. We also found that a small number of particularly destructive storms can account for a large share of a state's total property damage. Therefore, an increase in reported flood damage does not necessarily indicate a consistent increase over time. To address this, we examined annual damage patterns and performed sensitivity checks that excluded the most expensive year from each five-year period. These additional analyses should be considered alongside the main state rankings.
Regarding the calculation of seasonal severe weather exposure, our methodology assumes that a severe weather event recorded at any station in a county exposes all property in that county equally and weights every event type equally; in reality, certain neighborhoods might be more vulnerable to severe weather events than other neighborhoods, and specific types of severe weather may be more damaging to buildings. Another limitation is that a severe weather event is counted if it is observed in a county by a weather station on a day, but we do not know the duration of the event. We also weigh each event equally so long as a measurement passes a predefined threshold (e.g. over 20 m/s of wind), when it may be the case that a particularly severe event may be more damaging and perhaps deserves a greater weight. Also, some small, rural counties may lack weather stations or Zillow home value estimates, so there may be small gaps in coverage. 
Regarding Question 4, our analysis compares fatalities with reported property damage to identify storm types that may have disproportionately high human impacts relative to their financial losses. However, a high fatality-to-damage ratio does not necessarily mean that NOAA underestimated property damage, since certain hazards can cause fatalities without causing significant damage to buildings. We also used ACS county population estimates and NWS zone-to-county mappings to approximate the population exposed to each hazard. This assumes that the population of an affected county provides a reasonable measure of exposure, even though not everyone in the county may have experienced the event. Some events, particularly marine events, cannot be assigned to a county. Additionally, the analysis uses the newest available ACS estimates for 2025, and the average exposed population calculation assumes a five-year period, so it would need to be adjusted if a shorter period were selected.
Another limitation concerns our NOAA refresh process. The refresh script inserts new records and updates existing records when their values change, but it does not delete records that NOAA may have removed from newer versions of its source files. This means that previously loaded records could remain in our database even if they are no longer included in the latest NOAA data. We chose to preserve existing records rather than automatically deleting them, but this should be considered when interpreting the data after future refreshes.




------------------------------------------------------------------------




## Database table: `stations`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | U.S. NWS or Co-op weather stations with geographic and county metadata |
| **Row unit**      | One US NWS or Co-op weather station |
| **Primary key**   | `station_id` |
| **Referenced by** | `ghcn_inventory.station_id`, `ghcn_daily_wide.station_id` |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `station_id` | GHCN station ID | GHCN station list | TEXT | X | |
| `name` | Station name | GHCN station list | TEXT | | |
| `state` | State code; can be missing | GHCN station list | CHAR(2) | | |
| `fips` | 5-digit county FIPS code | GHCN station list / spatial join | VARCHAR(5) | | |
| `lat` | Latitude (-90 to 90) | GHCN station list | DOUBLE PRECISION | | degrees |
| `lon` | Longitude (-180 to 180) | GHCN station list | DOUBLE PRECISION | | degrees |
| `elevation` | Station elevation; missing for some stations | GHCN station list | NUMERIC(7, 2) | | meters |


## Database table: `ghcn_inventory`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Availability ranges (first and last year) for meteorological elements recorded at each GHCN station |
| **Row unit**      | One station and one meteorological variable |
| **Primary key**   | `(station_id, element)` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `station_id` | GHCN station ID (references `stations.station_id`) | GHCN inventory | TEXT | X | |
| `lat` | Latitude (-90 to 90) | GHCN inventory | DOUBLE PRECISION | | degrees |
| `lon` | Longitude (-180 to 180) | GHCN inventory | DOUBLE PRECISION | | degrees |
| `element` | Meteorological element code (e.g., `TMAX`, `PRCP`) | GHCN inventory | TEXT | X | |
| `first_year` | First year element was recorded (>= 1750) | GHCN inventory | INTEGER | | year |
| `last_year` | Last year element was recorded (>= `first_year`) | GHCN inventory | INTEGER | | year |


## Database table: `ingestion_runs`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Audit log of data ingestion pipeline executions (`src/refresh.py`) |
| **Row unit**      | One run of `src/refresh.py` |
| **Primary key**   | `run_id` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `run_id` | Auto-incrementing unique run identifier | `src/refresh.py` | BIGINT | X | |
| `started_at` | Timestamp when the ingestion run started | `src/refresh.py` | TIMESTAMPTZ | | |
| `source` | Name or identifier of the ingested data source | `src/refresh.py` | TEXT | | |
| `rows_staged` | Number of rows staged during the run | `src/refresh.py` | INTEGER | | rows |
| `rows_inserted` | Number of new rows inserted | `src/refresh.py` | INTEGER | | rows |
| `rows_updated` | Number of existing rows updated | `src/refresh.py` | INTEGER | | rows |


## Database table: `storm_details_60yr`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Historical severe weather event details from the NOAA Storm Events Database (1950–2026) |
| **Row unit**      | One storm event |
| **Primary key**   | `event_id` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `begin_yearmonth` | Year and month event began (YYYYMM) | NOAA Storm Events | INTEGER | | |
| `begin_day` | Day of month event began | NOAA Storm Events | INTEGER | | days |
| `begin_time` | Local time event began (HHMM) | NOAA Storm Events | TEXT | | |
| `end_yearmonth` | Year and month event ended (YYYYMM) | NOAA Storm Events | INTEGER | | |
| `end_day` | Day of month event ended | NOAA Storm Events | INTEGER | | days |
| `end_time` | Local time event ended (HHMM) | NOAA Storm Events | TEXT | | |
| `episode_id` | ID assigned by NWS to denote a broader weather episode | NOAA Storm Events | BIGINT | | |
| `event_id` | Unique ID assigned by NWS to the specific storm event | NOAA Storm Events | BIGINT | X | |
| `state` | State name where the event occurred | NOAA Storm Events | TEXT | | |
| `state_fips` | 2-digit FIPS code for the state | NOAA Storm Events | TEXT | | |
| `year` | Four-digit year of the event | NOAA Storm Events | INTEGER | | year |
| `month_name` | Name of the month of the event | NOAA Storm Events | TEXT | | |
| `event_type` | Classification of storm event (e.g., Tornado, Hail, Flash Flood) | NOAA Storm Events | TEXT | | |
| `cz_type` | Indicates whether location is County (`C`) or NWS Public Forecast Zone (`Z`) | NOAA Storm Events | TEXT | | |
| `cz_fips` | FIPS code assigned to the county or NWS forecast zone | NOAA Storm Events | TEXT | | |
| `cz_name` | County or NWS forecast zone name | NOAA Storm Events | TEXT | | |
| `wfo` | NWS Weather Forecast Office reporting the event | NOAA Storm Events | TEXT | | |
| `begin_date_time` | Formatted start date and time string | NOAA Storm Events | TEXT | | |
| `cz_timezone` | Time zone of the county or zone | NOAA Storm Events | TEXT | | |
| `end_date_time` | Formatted end date and time string | NOAA Storm Events | TEXT | | |
| `injuries_direct` | Direct injuries caused by the event | NOAA Storm Events | INTEGER | | people |
| `injuries_indirect` | Indirect injuries caused by the event | NOAA Storm Events | INTEGER | | people |
| `deaths_direct` | Direct fatalities caused by the event | NOAA Storm Events | INTEGER | | people |
| `deaths_indirect` | Indirect fatalities caused by the event | NOAA Storm Events | INTEGER | | people |
| `damage_property` | Estimated property damage | NOAA Storm Events | TEXT | | USD |
| `damage_crops` | Estimated crop damage | NOAA Storm Events | TEXT | | USD |
| `source` | Source reporting the weather event | NOAA Storm Events | TEXT | | |
| `magnitude` | Measured magnitude of the event (e.g., wind speed or hail size) | NOAA Storm Events | TEXT | | knots / inches |
| `magnitude_type` | Type of wind measurement (e.g., `EG` = Estimated Gust, `MG` = Measured Gust) | NOAA Storm Events | TEXT | | |
| `flood_cause` | Reported cause of flooding | NOAA Storm Events | TEXT | | |
| `category` | Hurricane/tropical storm Saffir-Simpson category | NOAA Storm Events | TEXT | | |
| `tor_f_scale` | Fujita or Enhanced Fujita tornado rating | NOAA Storm Events | TEXT | | |
| `tor_length` | Length of tornado path | NOAA Storm Events | TEXT | | miles |
| `tor_width` | Maximum width of tornado path | NOAA Storm Events | TEXT | | yards |
| `tor_other_wfo` | Next NWS WFO if tornado crossed WFO boundaries | NOAA Storm Events | TEXT | | |
| `tor_other_cz_state` | Next state if tornado crossed state boundaries | NOAA Storm Events | TEXT | | |
| `tor_other_cz_fips` | Next county/zone FIPS if tornado crossed boundaries | NOAA Storm Events | TEXT | | |
| `tor_other_cz_name` | Next county/zone name if tornado crossed boundaries | NOAA Storm Events | TEXT | | |
| `begin_range` | Distance from reference location at event start | NOAA Storm Events | TEXT | | miles |
| `begin_azimuth` | Compass direction from reference location at event start | NOAA Storm Events | TEXT | | |
| `begin_location` | Reference city/town at event start | NOAA Storm Events | TEXT | | |
| `end_range` | Distance from reference location at event end | NOAA Storm Events | TEXT | | miles |
| `end_azimuth` | Compass direction from reference location at event end | NOAA Storm Events | TEXT | | |
| `end_location` | Reference city/town at event end | NOAA Storm Events | TEXT | | |
| `begin_lat` | Starting latitude of the event | NOAA Storm Events | DOUBLE PRECISION | | degrees |
| `begin_lon` | Starting longitude of the event | NOAA Storm Events | DOUBLE PRECISION | | degrees |
| `end_lat` | Ending latitude of the event | NOAA Storm Events | DOUBLE PRECISION | | degrees |
| `end_lon` | Ending longitude of the event | NOAA Storm Events | DOUBLE PRECISION | | degrees |
| `episode_narrative` | Detailed narrative description of the overarching weather episode | NOAA Storm Events | TEXT | | |
| `event_narrative` | Detailed narrative description of the specific storm event | NOAA Storm Events | TEXT | | |
| `data_source` | Origin system for the storm data record | NOAA Storm Events | TEXT | | |




## Database table: `storm_details_10yr`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Severe weather event details from the NOAA Storm Events Database (2015–2025); inherits identical structure from `storm_details_60yr` |
| **Row unit**      | One storm event |
| **Primary key**   | `event_id` |
| **Referenced by** | `storm_fatalities_10yr.event_id`, `storm_locations_10yr.event_id` |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `begin_yearmonth` | Year and month event began  | NOAA Storm Events | INTEGER | | |
| `begin_day` | Day of month event began | NOAA Storm Events | INTEGER | | days |
| `begin_time` | Local time event began | NOAA Storm Events | TEXT | | |
| `end_yearmonth` | Year and month event ended | NOAA Storm Events | INTEGER | | |
| `end_day` | Day of month event ended | NOAA Storm Events | INTEGER | | days |
| `end_time` | Local time event ended  | NOAA Storm Events | TEXT | | |
| `episode_id` | ID assigned by NWS to denote a broader weather episode | NOAA Storm Events | BIGINT | | |
| `event_id` | Unique ID assigned by NWS to the specific storm event | NOAA Storm Events | BIGINT | X | |
| `state` | State name where the event occurred | NOAA Storm Events | TEXT | | |
| `state_fips` | 2-digit FIPS code for the state | NOAA Storm Events | TEXT | | |
| `year` | Four-digit year of the event | NOAA Storm Events | INTEGER | | year |
| `month_name` | Name of the month of the event | NOAA Storm Events | TEXT | | |
| `event_type` | Classification of storm event | NOAA Storm Events | TEXT | | |
| `cz_type` | Indicates whether location is County (`C`) or NWS Public Forecast Zone (`Z`) | NOAA Storm Events | TEXT | | |
| `cz_fips` | FIPS code assigned to the county or NWS forecast zone | NOAA Storm Events | TEXT | | |
| `cz_name` | County or NWS forecast zone name | NOAA Storm Events | TEXT | | |
| `wfo` | NWS Weather Forecast Office reporting the event | NOAA Storm Events | TEXT | | |
| `begin_date_time` | Formatted start date and time string | NOAA Storm Events | TEXT | | |
| `cz_timezone` | Time zone of the county or zone | NOAA Storm Events | TEXT | | |
| `end_date_time` | Formatted end date and time string | NOAA Storm Events | TEXT | | |
| `injuries_direct` | Direct injuries caused by the event | NOAA Storm Events | INTEGER | | people |
| `injuries_indirect` | Indirect injuries caused by the event | NOAA Storm Events | INTEGER | | people |
| `deaths_direct` | Direct fatalities caused by the event | NOAA Storm Events | INTEGER | | people |
| `deaths_indirect` | Indirect fatalities caused by the event | NOAA Storm Events | INTEGER | | people |
| `damage_property` | Estimated property damage | NOAA Storm Events | TEXT | | USD |
| `damage_crops` | Estimated crop damage | NOAA Storm Events | TEXT | | USD |
| `source` | Source reporting the weather event | NOAA Storm Events | TEXT | | |
| `magnitude` | Measured magnitude of the event | NOAA Storm Events | TEXT | | knots / inches |
| `magnitude_type` | Type of wind measurement (`EG`, `MG`, etc.) | NOAA Storm Events | TEXT | | |
| `flood_cause` | Reported cause of flooding | NOAA Storm Events | TEXT | | |
| `category` | Hurricane/tropical storm Saffir-Simpson category | NOAA Storm Events | TEXT | | |
| `tor_f_scale` | Fujita or Enhanced Fujita tornado rating | NOAA Storm Events | TEXT | | |
| `tor_length` | Length of tornado path | NOAA Storm Events | TEXT | | miles |
| `tor_width` | Maximum width of tornado path | NOAA Storm Events | TEXT | | yards |
| `tor_other_wfo` | Next NWS WFO if tornado crossed WFO boundaries | NOAA Storm Events | TEXT | | |
| `tor_other_cz_state` | Next state if tornado crossed state boundaries | NOAA Storm Events | TEXT | | |
| `tor_other_cz_fips` | Next county/zone FIPS if tornado crossed boundaries | NOAA Storm Events | TEXT | | |
| `tor_other_cz_name` | Next county/zone name if tornado crossed boundaries | NOAA Storm Events | TEXT | | |
| `begin_range` | Distance from reference location at event start | NOAA Storm Events | TEXT | | miles |
| `begin_azimuth` | Compass direction from reference location at event start | NOAA Storm Events | TEXT | | |
| `begin_location` | Reference city/town at event start | NOAA Storm Events | TEXT | | |
| `end_range` | Distance from reference location at event end | NOAA Storm Events | TEXT | | miles |
| `end_azimuth` | Compass direction from reference location at event end | NOAA Storm Events | TEXT | | |
| `end_location` | Reference city/town at event end | NOAA Storm Events | TEXT | | |
| `begin_lat` | Starting latitude of the event | NOAA Storm Events | DOUBLE PRECISION | | degrees |
| `begin_lon` | Starting longitude of the event | NOAA Storm Events | DOUBLE PRECISION | | degrees |
| `end_lat` | Ending latitude of the event | NOAA Storm Events | DOUBLE PRECISION | | degrees |
| `end_lon` | Ending longitude of the event | NOAA Storm Events | DOUBLE PRECISION | | degrees |
| `episode_narrative` | Detailed narrative description of the overarching weather episode | NOAA Storm Events | TEXT | | |
| `event_narrative` | Detailed narrative description of the specific storm event | NOAA Storm Events | TEXT | | |
| `data_source` | Origin system for the storm data record | NOAA Storm Events | TEXT | | |


## Database table: `storm_fatalities_10yr`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Individual fatality records linked to severe weather events in the NOAA Storm Events Database (2015–2025) |
| **Row unit**      | One fatality |
| **Primary key**   | `fatality_id` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `fat_yearmonth` | Year and month of fatality (YYYYMM) | NOAA Storm Events | INTEGER | | |
| `fat_day` | Day of month of fatality | NOAA Storm Events | INTEGER | | days |
| `fat_time` | Time of fatality  | NOAA Storm Events | TEXT | | |
| `fatality_id` | Unique ID assigned by NWS to the fatality record | NOAA Storm Events | BIGINT | X | |
| `event_id` | Associated storm event ID (references `storm_details_10yr.event_id`) | NOAA Storm Events | BIGINT | | |
| `fatality_type` | Indicates Direct (`D`) or Indirect (`I`) fatality | NOAA Storm Events | TEXT | | |
| `fatality_date` | Formatted date and time of fatality | NOAA Storm Events | TEXT | | |
| `fatality_age` | Age of the deceased | NOAA Storm Events | INTEGER | | years |
| `fatality_sex` | Sex of the deceased | NOAA Storm Events | TEXT | | |
| `fatality_location` | Setting/location where fatality occurred (e.g., Vehicle, Permanent Home) | NOAA Storm Events | TEXT | | |
| `event_yearmonth` | Year and month of the parent storm event | NOAA Storm Events | INTEGER | | |


## Database table: `storm_locations_10yr`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Geographic coordinates and reference points associated with storm events (2015–2025) |
| **Row unit**      | One event location |
| **Primary key**   | `(event_id, location_index)` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `yearmonth` | Year and month of event (YYYYMM) | NOAA Storm Events | INTEGER | | |
| `episode_id` | ID assigned by NWS to the broader weather episode | NOAA Storm Events | BIGINT | | |
| `event_id` | Associated storm event ID (references `storm_details_10yr.event_id`) | NOAA Storm Events | BIGINT | X | |
| `location_index` | Sequential index for multiple points describing a single event | NOAA Storm Events | INTEGER | X | |
| `range` | Distance from the reference city/town | NOAA Storm Events | NUMERIC | | miles |
| `azimuth` | Compass direction from the reference city/town | NOAA Storm Events | TEXT | | |
| `location` | Name of the reference city or town | NOAA Storm Events | TEXT | | |
| `latitude` | Latitude of the event point | NOAA Storm Events | DOUBLE PRECISION | | degrees |
| `longitude` | Longitude of the event point | NOAA Storm Events | DOUBLE PRECISION | | degrees |
| `lat2` | Secondary latitude format string | NOAA Storm Events | TEXT | | |
| `lon2` | Secondary longitude format string | NOAA Storm Events | TEXT | | |


## Database table: `ghcn_daily_5yrs`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Raw long-format GHCN-Daily weather observations over 5 years; staged here before pivoting into `ghcn_daily_wide` |
| **Row unit**      | One daily weather measurement of one meteorological variable at one station on one day |
| **Primary key**   | `(station_id, obs_date, element)` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `station_id` | GHCN station ID | GHCN-Daily | VARCHAR(11) | X | |
| `obs_date` | Observation date | GHCN-Daily | DATE | X | |
| `element` | 4-character meteorological variable code | GHCN-Daily | VARCHAR(4) | X | |
| `value` | Measured value (scaled integer per GHCN specification) | GHCN-Daily | INTEGER | | element-dependent |
| `m_flag` | Measurement flag | GHCN-Daily | VARCHAR(1) | | |
| `q_flag` | Quality flag | GHCN-Daily | VARCHAR(1) | | |
| `s_flag` | Source flag | GHCN-Daily | VARCHAR(1) | | |
| `obs_time` | Time of observation (HHMM) | GHCN-Daily | VARCHAR(4) | | |


## Database table: `zillow_county_monthly`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Monthly Zillow Home Value Index (ZHVI) across all home types by U.S. county |
| **Row unit**      | Zillow Home Value Index (ZHVI) for all homes in one county for one month |
| **Primary key**   | `(region_id, obs_date)` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `region_id` | Zillow unique region identifier | Zillow Research | INTEGER | X | |
| `fips` | 5-digit state + county FIPS code | Zillow Research | VARCHAR(5) | | |
| `region_name` | County name (e.g., `Los Angeles County`) | Zillow Research | TEXT | | |
| `state` | Two-letter state abbreviation | Zillow Research | CHAR(2) | | |
| `metro` | Associated metropolitan statistical area name | Zillow Research | TEXT | | |
| `size_rank` | Zillow market size rank | Zillow Research | INTEGER | | |
| `obs_date` | Observation date (last day of the month) | Zillow Research | DATE | X | |
| `zhvi` | Zillow Home Value Index | Zillow Research | NUMERIC(12, 2) | | USD |


## Database table: `county_population`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Annual U.S. county population estimates |
| **Row unit**      | US Census Bureau annual population estimate for one county for one year |
| **Primary key**   | `(fips, obs_year)` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `fips` | 5-digit state + county FIPS code | US Census Bureau | VARCHAR(5) | X | |
| `obs_year` | Calendar year of population estimate | US Census Bureau | INTEGER | X | year |
| `state_name` | State name | US Census Bureau | TEXT | | |
| `county_name` | County name | US Census Bureau | TEXT | | |
| `population` | Estimated total county population | US Census Bureau | INTEGER | | people |


## Database table: `ghcn_daily_wide`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Pivoted wide-format GHCN-Daily weather observations (2021–2026), range-partitioned annually by `obs_date` |
| **Row unit**      | One station on one day with all meteorological measurements |
| **Primary key**   | `(station_id, obs_date)` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `station_id` | GHCN station ID (references `stations.station_id`) | GHCN-Daily (transformed) | VARCHAR(11) | X | |
| `obs_date` | Observation date | GHCN-Daily (transformed) | DATE | X | |
| `tmax` | Maximum daily temperature | GHCN-Daily (transformed) | INTEGER | | tenths of °C |
| `tmin` | Minimum daily temperature | GHCN-Daily (transformed) | INTEGER | | tenths of °C |
| `prcp` | Daily precipitation | GHCN-Daily (transformed) | INTEGER | | tenths of mm |
| `snow` | Daily snowfall | GHCN-Daily (transformed) | INTEGER | | mm |
| `wt03` | Weather type flag: thunder | GHCN-Daily (transformed) | INTEGER | | |
| `wt05` | Weather type flag: hail | GHCN-Daily (transformed) | INTEGER | | |
| `wsf5` | Fastest 5-second wind speed | GHCN-Daily (transformed) | INTEGER | | tenths of m/s |


## Database table: `state_seasonal_weather_exposure`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Aggregated seasonal exposure of population and property value to severe weather hazards by U.S. state (2021–2026) |
| **Row unit**      | All types of severe weather exposure to people and property in one state in one season of one year |
| **Primary key**   | `(state_name, obs_year, season)` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `state_name` | State name | Derived (GHCN + Census + Zillow) | TEXT | X | |
| `obs_year` | Observation year | Derived (GHCN + Census + Zillow) | INTEGER | X | year |
| `season` | Meteorological season | Derived (GHCN + Census + Zillow) | TEXT | X | |
| `total_state_population` | Total population of the state (> 0) | Derived (US Census Bureau) | BIGINT | | people |
| `hail_person_days` | Cumulative person-days exposed to hail | Derived | NUMERIC | | person-days |
| `thunder_person_days` | Cumulative person-days exposed to thunder | Derived | NUMERIC | | person-days |
| `wind_person_days` | Cumulative person-days exposed to high wind | Derived | NUMERIC | | person-days |
| `rain_person_days` | Cumulative person-days exposed to heavy rain | Derived | NUMERIC | | person-days |
| `snow_person_days` | Cumulative person-days exposed to snow | Derived | NUMERIC | | person-days |
| `total_person_days` | Total person-days exposed across all weather hazards | Derived | NUMERIC | | person-days |
| `hail_dollar_days` | Cumulative home value dollar-days exposed to hail | Derived | NUMERIC | | USD-days |
| `thunder_dollar_days` | Cumulative home value dollar-days exposed to thunder | Derived | NUMERIC | | USD-days |
| `wind_dollar_days` | Cumulative home value dollar-days exposed to high wind | Derived | NUMERIC | | USD-days |
| `rain_dollar_days` | Cumulative home value dollar-days exposed to heavy rain | Derived | NUMERIC | | USD-days |
| `snow_dollar_days` | Cumulative home value dollar-days exposed to snow | Derived | NUMERIC | | USD-days |
| `total_dollar_days` | Total home value dollar-days exposed across all weather hazards | Derived | NUMERIC | | USD-days |


## Database table: `acs_county`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | American Community Survey (ACS) 5-year estimates of county population and median home value |
| **Row unit**      | One county in one ACS 5-year release |
| **Primary key**   | `(fips, acs_year)` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `fips` | 5-digit county FIPS code | US Census ACS 5-Year (`src/load_acs.py`) | VARCHAR(5) | X | |
| `acs_year` | Final year of the 5-year ACS release period | US Census ACS 5-Year (`src/load_acs.py`) | INTEGER | X | year |
| `population` | Total population estimate | US Census ACS 5-Year (`src/load_acs.py`) | INTEGER | | people |
| `population_moe` | Margin of error for population estimate; NULL when unavailable | US Census ACS 5-Year (`src/load_acs.py`) | INTEGER | | people |
| `median_home_value` | Median owner-occupied home value | US Census ACS 5-Year (`src/load_acs.py`) | INTEGER | | USD |
| `median_home_value_moe` | Margin of error for median home value | US Census ACS 5-Year (`src/load_acs.py`) | INTEGER | | USD |


## Database table: `nws_zone_county`


|                   |                                                        |
|-------------------|--------------------------------------------------------|
| **Description**   | Historical crosswalk mapping NWS public forecast zones to U.S. counties across file vintages |
| **Row unit**      | One NWS public forecast zone and one county it covers, in one version of the zone-county file |
| **Primary key**   | `(vintage, state_fips, zone, fips)` |
| **Referenced by** | |


| Field | Description | Data source | Data type | Key | Units |
|---|---|---|---|---|---|
| `vintage` | Effective date of the NWS zone-county correlation file | NWS Zone-County File (`src/load_nws_zones.py`) | DATE | X | |
| `state_abbr` | Two-letter state abbreviation | NWS Zone-County File (`src/load_nws_zones.py`) | CHAR(2) | | |
| `state_fips` | 2-digit FIPS code of the zone's state | NWS Zone-County File (`src/load_nws_zones.py`) | CHAR(2) | X | |
| `zone` | 3-digit NWS forecast zone number) | NWS Zone-County File (`src/load_nws_zones.py`) | INTEGER | X | |
| `zone_name` | Name of the NWS forecast zone | NWS Zone-County File (`src/load_nws_zones.py`) | TEXT | | |
| `cwa` | County Warning Area | NWS Zone-County File (`src/load_nws_zones.py`) | TEXT | | |
| `fips` | 5-digit county FIPS code covered by the zone | NWS Zone-County File (`src/load_nws_zones.py`) | VARCHAR(5) | X | |
| `county_name` | Name of the county covered by the zone | NWS Zone-County File (`src/load_nws_zones.py`) | TEXT | | |




## Program: `src/refresh_zillow.py`


|  |  |
|----|----|
| **Description** | Pulls new monthly Zillow All Homes by County data and appends them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--start`, `--end` (exclusive), `--dry-run`, `--skip-download` |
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
| **Parameters** | `--team`, `--csv`, `--start-year`, `--end-year` (inclusive), `--dry-run`, `--skip-download` |
| **Output** | Prints rows staged, inserted, and updated; adds a row to `ingestion_runs` |


**Pseudocode**


1.  **Fetch:** download and read the census CSV, filter for county-level rows, build a 5-digit FIPS code from the state and county codes, and convert the wide-format yearly columns into long-format rows.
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


## Program: `src/refresh_nws.py`


|  |  |
|----|----|
| **Description** | Pulls NWS zone-to-county correlation files and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--dry-run`, `--skip-download` |
| **Output** | Prints rows staged, inserted, and updated for `nws_zone_county`; adds a row to `ingestion_runs` |


**Pseudocode**


1.  **Fetch:** download the configured NWS `.dbx` correlation files (unless `--skip-download` is passed), parse pipe-delimited rows, infer each zone's 2-digit state FIPS code from majority county state membership, and pair each vintage date with `(state_fips, zone, fips)`[cite: 26].
2.  **Stage:** copy the rows into a temporary `stage_nws_zone_county` table.
3.  **Validate:** count duplicate `(vintage, state_fips, zone, fips)` keys, invalid 2-digit state FIPS codes, invalid 5-digit county FIPS codes, out-of-range zone numbers (`0`–`999`), and missing zone or county names. If any check fails, the transaction rolls back and nothing changes.
4.  **Merge:** insert new rows and update changed ones in `nws_zone_county` matched on `(vintage, state_fips, zone, fips)`. An identical rerun changes nothing.
5.  **Log:** record the refresh in `ingestion_runs` along with the numbers of rows staged, inserted, and updated.


## Program: `src/refresh_acs.py`


|  |  |
|----|----|
| **Description** | Pulls Census ACS 5-year county population and median home value files and upserts them safely |
| **Type** | Python command (extract, transform, load) |
| **Status** | In production |
| **Parameters** | `--team`, `--years`, `--dry-run`, `--skip-download` |
| **Output** | Prints rows staged, inserted, and updated for `acs_county`; adds a row to `ingestion_runs` |


**Pseudocode**


1.  **Fetch:** download `acsdt5y<year>-b01003.dat` (population) and `acsdt5y<year>-b25077.dat` (median home value) for each requested year (unless `--skip-download` is passed), filter for county rows (`0500000US`), convert negative Census suppression codes to `NULL`, and join estimates and margins of error by `(fips, acs_year)`[cite: 27].
2.  **Stage:** copy the rows into a temporary `stage_acs` table.
3.  **Validate:** count duplicate `(fips, acs_year)` keys, missing or negative population values, invalid 5-digit county FIPS codes, and years with fewer than 3,000 counties[cite: 27]. If any check fails, the transaction rolls back and nothing changes[cite: 27].
4.  **Merge:** insert new rows and update changed ones in `acs_county` matched on `(fips, acs_year)`. An identical rerun changes nothing[cite: 27].
5.  **Log:** record the refresh in `ingestion_runs` along with the numbers of rows staged, inserted, and updated[cite: 27].


## Program: `src/load_zillow.py`


|  |  |
|----|----|
| **Description** | Performs a full truncate-and-load of monthly Zillow All Homes by County data from 2021 onward |
| **Type** | Python script (extract, transform, load) |
| **Status** | Initial load (superseded by `src/refresh_zillow.py`) |
| **Parameters** | None (uses hardcoded `comet` schema and CSV path) |
| **Output** | Prints rows prepared and loaded into `zillow_county_monthly` |


**Pseudocode**


1.  **Fetch:** download and read the Zillow CSV, build 5-digit FIPS codes from state codes and municipal codes, convert the monthly columns into long-format rows, drop rows with missing Zillow values, round values to 2 decimal places, and filter for dates from `2021-01-01` onward.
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
2.  **Load Stations:** read data for `USW` and `USC` rows in `ghcnd-stations.txt` and bulk-copy them directly into `stations` first via `COPY FROM STDIN`. Bulk-copy into `ghcn_inventory` second, since `ghcn_inventory` has a foreign key on `station_id`.
3.  **Load Inventory:** read columns (`station_id`, `lat`, `lon`, `element`, `first_year`, `last_year`) for `USW` and `USC` rows in `ghcnd-inventory.txt` and bulk-copy them directly into `ghcn_inventory` via `COPY FROM STDIN`.


## Program: `src/report_q01.py`


|  |  |
|------------------------------------|------------------------------------|
| **Description** | Compares flood property damage, event frequency, and average severity by state between 2016–2020 and 2021–2025 using NOAA Storm Events data |
| **Type** | Python command for reporting and analytics |
| **Status** | In production |
| **Parameters** | `--team`, `--state`, `--limit` |
| **Output** | Prints a state-by-state breakdown of nominal property damage change in millions, event frequency percentage change, and average damage per event percentage change |


**Pseudocode**


1.  **Parse & Validate:** read CLI flags `--team`, `--state`, and `--limit`, verify `--limit` is a positive integer, and normalize `--state` to uppercase.
2.  **Connect & Filter:** connect to the database and select `Flood` and `Flash Flood` records from `comet.storm_details_10yr` for 2016–2025, excluding US territories and D.C., and filtering by state if provided.
3.  **Parse & Aggregate:** convert shorthand property damage strings `K`, `M`, and `B` into numeric USD values and aggregate event counts, total damage, and average damage per event across the 2016–2020 and 2021–2025 periods.
4.  **Calculate & Rank:** compute nominal damage differences in millions and percentage changes in frequency and severity for states active in both periods, sorting by largest damage increase.
5.  **Format & Print:** format null values as `N/A` and print the comparative metrics for each matching state.


---


## Program: `src/report_q02.py`


|  |  |
|------------------------------------|------------------------------------|
| **Description** | Evaluates seasonal severe weather exposure to people and property by state and calculates relative seasonal risk tiers for pricing guidance |
| **Type** | Python command for reporting and analytics |
| **Status** | In production |
| **Parameters** | `--team`, `--state`, `--year`, `--start-year`, `--end-year`, `--season`, `--weather`, `--limit` |
| **Output** | Prints a paginated state-by-season exposure table with risk indices and tiers alongside a population-weighted seasonal summary table |


**Pseudocode**


1.  **Parse & Validate:** read CLI arguments, verify `--year` is not combined with `--start-year` or `--end-year` and year ranges are valid, and normalize `--state` codes or names and `--season` aliases.
2.  **Query & Score:** query `comet.state_seasonal_weather_exposure` for the selected hazard metric—`total`, `hail`, `thunder`, `wind`, `rain`, or `snow`—and compute each season's risk index against the state's annual baseline.
3.  **Classify Risk:** map each seasonal risk index to a pricing risk tier—`No Exposure`, `Low Risk`, `Semi-Low Risk`, `Semi-High Risk`, or `High Risk`—with percentage deltas.
4.  **Print Detail Table:** output state, year, season, population, person-days, dollar-days, risk index, and risk tier, repeating headers every 25 rows.
5.  **Summarize:** aggregate results by season weighted by state population and print the summary risk table.


---


## Program: `src/report_q03.py`


|  |  |
|------------------------------------|------------------------------------|
| **Description** | Analyzes multi-billion-dollar storm events and episodes by decade using 60-year NOAA Storm Events data |
| **Type** | Python command for reporting and analytics |
| **Status** | In production |
| **Parameters** | `--team`, `--start-year`, `--end-year`, `--min-damage-billions`, `--limit` |
| **Output** | Prints a formatted table showing decade, years covered, qualifying event and episode counts, annual event rates, rate changes per decade, and total damage in billions |


**Pseudocode**


1.  **Parse & Validate:** read CLI flags `--team`, `--start-year`, `--end-year`, `--min-damage-billions`, and `--limit`, then validate year bounds and positive numeric thresholds.
2.  **Parse Damage:** query `comet.storm_details_60yr` within the optional year range and convert text property and crop damage suffixes `H`, `K`, `M`, and `B` into total USD per event.
3.  **Group by Decade:** group records into decades, counting distinct years covered, qualifying events and episodes meeting `--min-damage-billions`, and total qualifying damage.
4.  **Calculate Rates:** compute annual event rates as events divided by years covered and calculate the decade-over-decade change using a `LAG` window function.
5.  **Print Table:** output the aligned tabular report ordered chronologically by decade.


---


## Program: `src/report_q04.py`


|  |  |
|------------------------------------|------------------------------------|
| **Description** | Compares recorded property damage, fatalities, and population-normalized exposure rates across NOAA hazard types |
| **Type** | Python command for reporting and analytics |
| **Status** | In production |
| **Parameters** | `--team`, `--start-year`, `--end-year`, `--min-deaths`, `--limit` |
| **Output** | Prints a key-value breakdown per qualifying hazard type detailing structural classification, deaths, injuries, property damage in millions, fatality-to-damage ratios, and per-capita exposure rates |


**Pseudocode**


1.  **Parse & Validate:** read CLI flags `--team`, `--start-year`, `--end-year`, `--min-deaths`, and `--limit`, then validate that years fall within 2021–2025 and thresholds are positive.
2.  **Normalize Events:** query `comet.storm_details_10yr`, map NOAA territory FIPS codes to Census FIPS, parse property damage strings into USD, and sum direct and indirect deaths and injuries.
3.  **Map Counties & Population:** link county events with `cz_type` `C` directly and forecast-zone events with `cz_type` `Z` via date-bounded `comet.nws_zone_county` vintages, then join with `comet.acs_county` to compute exposed person-years.
4.  **Aggregate & Classify:** group metrics by `event_type`, flag structural hazards, compute shares of total deaths and damage, fatality-to-damage ratios, missing-damage percentages, and deaths and damage per exposed population.
5.  **Filter & Print:** filter hazard types meeting `--min-deaths`, sort by structural status and fatality-damage ratio, and print each hazard's metrics.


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
| `tmax`       | Daily maximum temperature   		 | `ghcn_daily_5yrs` |
| `tmin`       | Daily minimum temperature  		 | `ghcn_daily_5yrs` |
| `prcp`       | Daily precipitation       		 | `ghcn_daily_5yrs` |
| `snow`       | Daily snowfall             		 | `ghcn_daily_5yrs` |
| `wt03`       | Thunder indicator         		 | `ghcn_daily_5yrs` |
| `wt05`       | Hail indicator             		 | `ghcn_daily_5yrs` |
| `wsf5`       | Fastest 5-second wind speed		 | `ghcn_daily_5yrs` |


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
| `wind_person_days` | Population-weighted average high-wind days per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `rain_person_days` | Population-weighted average heavy rain days per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `snow_person_days` | Population-weighted average heavy snow days per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `total_person_days` | Population-weighted average unique severe weather days per person in the season | `ghcn_daily_wide`, `stations`, `county_population` |
| `hail_dollar_days` | Property-value-weighted average hail days in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `thunder_dollar_days` | Property-value-weighted average thunderstorm days in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `wind_dollar_days` | Property-value-weighted average high-wind days in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `rain_dollar_days` | Property-value-weighted average heavy rain days in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `snow_dollar_days` | Property-value-weighted average heavy snow days in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |
| `total_dollar_days` | Property-value-weighted average compound severe weather hazard events in the season | `ghcn_daily_wide`, `stations`, `county_population`, `zillow_county_monthly` |


## Query: `q01-flood-property-damage` (`REPORT_Q01_STATES`)


|  |  |
|----|----|
| **Client question** | Which states saw the biggest rise in flood property damage between 2016–2020 and 2021–2025, and is that rise driven by how often floods happen or how bad they are? |
| **Row unit** | One U.S. state (top 10 ranked by nominal `damage_increase_millions` descending, excluding territories and D.C.) |
| **Test** | `sql/tests/t01-q01-flood-property-damage.sql` |


| Field | Description | Source |
|-------|-------------|--------|
| `state` | U.S. state name (excluding Puerto Rico, Guam, American Samoa, Virgin Islands, and D.C.) | `storm_details_10yr` |
| `damage_increase_millions` | Change in total nominal flood property damage ($M) from 2016–2020 to 2021–2025 | `storm_details_10yr` |
| `earlier_events` | Count of `Flood` and `Flash Flood` event records in 2016–2020 (including $0 records) | `storm_details_10yr` |
| `later_events` | Count of `Flood` and `Flash Flood` event records in 2021–2025 (including $0 records) | `storm_details_10yr` |
| `frequency_change_pct` | Percentage change in flood event count from 2016–2020 to 2021–2025 | `storm_details_10yr` |
| `earlier_avg_damage` | Average nominal property damage ($) per flood event in 2016–2020 | `storm_details_10yr` |
| `later_avg_damage` | Average nominal property damage ($) per flood event in 2021–2025 | `storm_details_10yr` |
| `severity_change_pct` | Percentage change in average property damage per event from 2016–2020 to 2021–2025 | `storm_details_10yr` |


## Query: `q01-flood-property-damage` (`REPORT_Q01_EPISODES`)


|  |  |
|----|----|
| **Client question** | How much of 2016–2025 flood and hurricane-related property damage is concentrated in single multi-county or multi-state storm episodes rather than widespread baseline events? |
| **Row unit** | One NOAA storm episode (grouped by `episode_id`, or `event_id` when `episode_id` is NULL) |
| **Test** | `sql/tests/t01-q01-flood-property-damage.sql` |


| Field | Description | Source |
|-------|-------------|--------|
| `episode_key` | Episode identifier | `storm_details_10yr` |
| `first_year` | Earliest calendar year of event records within the episode | `storm_details_10yr` |
| `last_year` | Latest calendar year of event records within the episode | `storm_details_10yr` |
| `event_records` | Total number of county/zone event records belonging to the episode | `storm_details_10yr` |
| `state_count` | Number of distinct U.S. states affected by the episode | `storm_details_10yr` |
| `states` | Alphabetical comma-separated list of affected U.S. states | `storm_details_10yr` |
| `has_tropical_record` | `TRUE` if the episode includes at least one `Hurricane (Typhoon)`, `Tropical Storm`, or `Storm Surge/Tide` record | `storm_details_10yr` |
| `events_without_damage_estimate` | Count of event records in the episode with missing or unparseable `damage_property` | `storm_details_10yr` |
| `damage_usd` | Total nominal property damage across all event records in the episode | `storm_details_10yr` |


## Query: `q03-billion-dollar-events-by-decade`


|  |  |
|----|----|
| **Client question** | Is there a detectable trend in billion-dollar storm events per decade across the 60-year NOAA Storm Events record (1965–2025)? |
| **Row unit** | One decade (`1960` through `2020`, normalized by `years_covered` for partial decades) |
| **Test** | `sql/tests/t03-billion-dollar-events-match.sql` |


| Field | Description | Source |
|-------|-------------|--------|
| `decade` | Ten-year period start year | `storm_details_60yr` |
| `years_covered` | Number of distinct calendar years present in the decade | `storm_details_60yr` |
| `billion_dollar_events` | Count of storm event records with combined nominal property and crop damage ≥ $1B | `storm_details_60yr` |
| `billion_dollar_episodes` | Count of distinct episodes with ≥ $1B event damage | `storm_details_60yr` |
| `events_per_year` | Annualized rate of billion-dollar event records | `storm_details_60yr` |
| `change_in_events_per_year` | Decade-over-decade change in annualized billion-dollar event rate | `storm_details_60yr` |
| `total_damage_billions` | Total combined nominal property and crop damage across all billion-dollar events in the decade | `storm_details_60yr` |


## Query: `q04-damage-vs-fatalities-by-hazard`


|  |  |
|----|----|
| **Client question** | Which storm types are systematically under-counted in physical property damage relative to human fatalities (2021–2025)? |
| **Row unit** | One NOAA Storm Events `event_type` (2021–2025) with at least 10 total deaths |
| **Test** | `sql/tests/t04-q04-hazard-inputs.sql` |


| Field | Description | Source |
|-------|-------------|--------|
| `event_type` | NOAA Storm Events hazard classification | `storm_details_10yr` |
| `structural_hazard` | `TRUE` if hazard type normally damages buildings/physical structures | `storm_details_10yr` |
| `events` | Total number of recorded events of this hazard type in 2021–2025 | `storm_details_10yr` |
| `fatal_events` | Number of events with at least one direct or indirect death | `storm_details_10yr` |
| `deaths` | Total direct + indirect fatalities across 2021–2025 | `storm_details_10yr` |
| `injuries` | Total direct + indirect injuries across 2021–2025 | `storm_details_10yr` |
| `property_damage_musd` | Total recorded nominal property damage ($M) | `storm_details_10yr` |
| `pct_of_all_deaths` | Hazard type share (%) of total storm fatalities across all 2021–2025 events | `storm_details_10yr` |
| `pct_of_all_damage` | Hazard type share (%) of total recorded property damage across all 2021–2025 events | `storm_details_10yr` |
| `fatality_damage_ratio` | Ratio of death share to property damage share | `storm_details_10yr` |
| `damage_musd_per_death` | Recorded property damage per fatality | `storm_details_10yr` |
| `fatal_events_damage_blank` | Count of fatal events where `damage_property` is blank/NULL (no NOAA estimate) | `storm_details_10yr` |
| `fatal_events_damage_zero` | Count of fatal events where `damage_property` is explicitly recorded as `$0` | `storm_details_10yr` |
| `pct_fatal_events_no_damage` | Percentage of fatal events with either blank or `$0` recorded property damage | `storm_details_10yr` |
| `pct_deaths_with_county` | Percentage of fatalities mapped to a U.S. county | `storm_details_10yr`, `nws_zone_county`, `acs_county` |
| `avg_exposed_population` | Average annual ACS population across counties exposed to this hazard type (`exposed_person_years / 5`) | `acs_county`, `nws_zone_county` |
| `deaths_per_100k_exposed_person_years` | County-mapped fatalities per 100,000 exposed person-years | `storm_details_10yr`, `acs_county`, `nws_zone_county` |
| `damage_usd_per_exposed_person_year` | County-mapped nominal property damage ($) per exposed person-year | `storm_details_10yr`, `acs_county`, `nws_zone_county` |