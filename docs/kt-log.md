# Knowledge transfer log: Severe Weather Exposure and Damage

| | |
|---|---|
| **Builders** | Team Comet: Gaku Aihara, Jeremy Li, Jordan Liu |
| **Receivers** | [team, names] |
| **System** | Severe Weather Exposure and Damage (schema `comet`) |
| **Technical specification** | [`docs/technical-spec.md`](technical-spec.md) |
| **Runbooks** | [`docs/runbook.md`](runbook.md), [`docs/runbook-noaa.md`](runbook-noaa.md) |
| **Last updated, and by whom** | 2026-11-16, Jeremy Li (plan drafted before the handoff) |

## Sign-offs

| | Name | Date |
|---|---|---|
| Builders: knowledge transferred | | |
| Receivers: knowledge received, taking ownership | | |

## Topics

**Required:** Y or N. **Status:** complete, in progress, or not started. **Priority**
and **complexity:** high, moderate, or low. **Prerequisite:** the topic that has to come
first. **Times** are in minutes.

| Topic | Required | Status | Priority | Complexity | Prerequisite | Est. time | Actual time | KT date |
|---|---|---|---|---|---|---:|---:|---|
| **A. System overview** | | | | | | | | |
| A1. The client, the decision, and what the system is for: severe-weather exposure of people and property, and how storm damage and deaths are recorded | Y | not started | high | low | none | 10 | | |
| A2. Scope: U.S. counties; USW and USC stations only; 7 weather elements; weather, home values, and population from 2021; Storm Events 2015–2025 (10-year) and 1965–2025 (60-year); what's out (forecasting, inflation except q01, xBD) and why | Y | not started | high | low | A1 | 10 | | |
| A3. Process flow: sources → `data/raw/` → initial loads or refreshes (stage, validate, merge) → trusted tables → q02 transform → queries → `data/clean/` and the report | Y | not started | high | moderate | A1 | 10 | | |
| **B. Sources** | | | | | | | | |
| B1. GHCN-Daily station list and inventory: NOAA NCEI fixed-width text files; public; station list rarely changes | Y | not started | high | low | A3 | 5 | | |
| B2. GHCN-Daily observations: yearly `YYYY.csv.gz` files; public; updated daily, with late corrections; 7 elements and their units (tenths of °C, tenths of mm, tenths of m/s) | Y | not started | high | moderate | A3 | 10 | | |
| B3. NOAA Storm Events: yearly details, fatalities, and locations files; a revised year gets a new `_cYYYYMMDD` file name; damage is text (`25.00K`); NOAA's own state codes for territories and water | Y | not started | high | moderate | A3 | 15 | | |
| B4. Zillow ZHVI: county, all homes, middle tier, monthly; downloaded by hand from Zillow Research; credit Zillow when publishing | Y | not started | moderate | low | A3 | 5 | | |
| B5. Census county population estimates (vintage 2025): one CSV, updated each March | Y | not started | moderate | low | A3 | 5 | | |
| B6. Census Geocoder API: places each station in a county; no key; at most 20 requests at a time | Y | not started | moderate | low | A3 | 5 | | |
| B7. ACS 5-year bulk files (no key) and NWS zone-county files (7 versions): only used by q04 | N | not started | low | moderate | A3 | 10 | | |
| **C. Schema** | | | | | | | | |
| C1. ER diagram and relationships: the 2 real foreign keys (from `ghcn_inventory` and `ghcn_daily_wide` to `stations`) and the joins with no foreign key (FIPS codes, `event_id`) | Y | not started | high | moderate | A3 | 10 | | |
| C2. `stations` and `ghcn_inventory`: row units, keys; `stations.fips` is added by the geocoder, not by `schema.sql` | Y | not started | high | low | C1 | 5 | | |
| C3. `ghcn_daily_wide`: one row per station per day, partitioned by year; built from `ghcn_daily_5yrs` by the q02 transform | Y | not started | high | moderate | C1 | 10 | | |
| C4. `storm_details_10yr`, `storm_details_60yr`, `storm_fatalities_10yr`, `storm_locations_10yr`: row units, keys, the two time windows | Y | not started | high | moderate | C1 | 10 | | |
| C5. `zillow_county_monthly`, `county_population`, `acs_county`: long format, keys | Y | not started | moderate | low | C1 | 5 | | |
| C6. Spatial join keys: county FIPS from the geocoder; zone events to counties through `nws_zone_county` by version | Y | not started | high | high | C2, C4 | 10 | | |
| C7. Leftover tables (`ghcn_daily_5yrs`, `ghcn_daily_10`, `ghcn_stations`, `observations`, `pittsburgh_oct`, `state_seasonal_weather_exposure`) and the 2 GB storage budget the schema is over | Y | not started | high | low | C1 | 5 | | |
| **D. Pipeline** | | | | | | | | |
| D1. Connecting: CMU sign-in, `PGUSER`, `comet_write` and `comet_read`, `course_db.connect(team="comet")` | Y | not started | high | low | none | 10 | | |
| D2. Refresh commands for each source: `refresh_stations_and_inventory.py`, `refresh_ghcn_daily.py`, `refresh_NOAA.py`, `refresh_zillow.py`, `refresh_census.py`; how often, how long, and what success prints | Y | not started | high | moderate | D1, B | 20 | | |
| D3. Staging and validation checks in each refresh | Y | not started | high | moderate | D2 | 10 | | |
| D4. Merge and rerun safety: upserts on each table's key; an identical rerun reports 0 inserted, 0 updated; `--dry-run` | Y | not started | high | moderate | D3 | 10 | | |
| D5. Run log (`ingestion_runs`): what each refresh writes, how to read it | Y | not started | moderate | low | D2 | 5 | | |
| D6. Initial loads (`src/load_*.py`) and the q02 transform: only for rebuilding an empty schema; the order to run them; the transform takes about 10 minutes | N | not started | moderate | moderate | D2 | 15 | | |
| **E. Queries and reports** | | | | | | | | |
| E1. Client query library: q01 (flood damage by state), q02 (seasonal exposure), q03 (billion-dollar events by decade), q04 (deaths against damage by storm type); how damage text is parsed | Y | not started | high | high | C | 25 | | |
| E2. The Python report command (`src/report.py`): still the starter template; what it should become | N | not started | moderate | low | D1 | 5 | | |
| E3. Part II report (`reports/report.qmd`) and the q02 outputs in `data/clean/`: how to regenerate them | N | not started | moderate | moderate | E1 | 10 | | |
| **F. What if?** | | | | | | | | |
| F1. A refresh fails partway: everything runs in one transaction, so nothing changes; read the error, fix, rerun | Y | not started | high | low | D | 5 | | |
| F2. A source is down or changes its format: NOAA file names, Zillow column names, NWS zone files; `refresh_NOAA.py --offline` | Y | not started | moderate | moderate | B, D | 10 | | |
| F3. Validation rejects rows: what each check means, and where to record a decision to drop or fix them (Known issues in the specification) | Y | not started | high | moderate | D3 | 5 | | |
| F4. The source revises data already loaded: refreshes update changed rows; `refresh_NOAA.py` does not delete rows NOAA removes | Y | not started | moderate | moderate | D4 | 5 | | |
| **G. Quality checks** | | | | | | | | |
| G1. Run the tests in `sql/tests/`: `t04` must return zero rows; `t02` is a set of row-count checks to read | Y | not started | high | low | E1 | 5 | | |
| G2. Check row counts and date coverage after a refresh, against the counts in the specification's table sections | Y | not started | high | low | D2 | 5 | | |
| G3. Reproduce one documented result: run q04 and match the specification (e.g. Tornado: 339 deaths, $5,929.7M damage, 2021–2025) | Y | not started | moderate | low | E1 | 10 | | |

## Questions and open items

Every question the receivers ask, its answer, and anything left unresolved. 

| Date | Question or open item | Answer or status |
|---|---|---|
| | | |
