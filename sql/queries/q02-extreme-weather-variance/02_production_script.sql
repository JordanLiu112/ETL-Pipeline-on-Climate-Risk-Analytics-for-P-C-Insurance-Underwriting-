-- Question:   How does severe weather exposure (e.g., hail) vary by season across targeted regions, 
--             and what are the implications for seasonal asset pricing?
-- Client use: for property claims workforce planning and seasonal rates adjustment
-- Row unit:   one state in one season of one year (2021–2025) with all types of severe weather exposure
-- Excludes:   precise duration of severe weather event and the exact neighborhoods or buildings affected by the event;
--             stations with NULL FIPS codes (32 stations), counties missing Zillow ZHVI or population data, and 2026 data.
-- Test:       sql/tests/t02-refresh-ghcn-wide.sql
--
-- Reading the result:
--   * This script creates comet.state_seasonal_weather_exposure.
--   * *_person_days measures unique hazard days weighted by county population (an upper-bound estimate of
--     days an average resident experiences at least one severe weather event in their county).
--   * *_dollar_days measures compound hazard days weighted by county property value (population * avg_seasonal_zhvi),
--     meaning multiple simultaneous hazards on the same day add together in total_dollar_days.
--   * Seasons follow meteorological definitions (1_Winter = Dec–Feb, 2_Spring = Mar–May, 3_Summer = Jun–Aug, 4_Fall = Sep–Nov),
--     with December grouped under its calendar year rather than the following winter's year.

-- Note: The state_seasonal_weather_exposure table answers client query 2. Rerun this script to
-- update it after running these 4 refresh scripts: refresh_census, refresh_stations_and_inventory,
-- refresh_ghcn_daily, and refresh_zillow

SET ROLE comet_write;
SET search_path = comet, course, public;

-- Time to run: 1-2 minutes

-- Increase working memory
SET work_mem = '256MB';
-- Enable parallel query workers to scan 10M rows across multiple CPU cores
SET max_parallel_workers_per_gather = 4;

-- How does severe weather exposure (e.g., hail) vary by season across targeted regions, and what are the implications for seasonal asset pricing?
-- Better to count discrete hazard days than averaging raw values over season to model risk
-- Need to adjust for station density, station coverage, and population density
-- Let property value exposure be population x avg Zillow home value 

-- Steps: 
-- What if 10 weather stations in a county record hail on the same day?
-- Step 1: Need to deduplicate severe weather events by day and county

-- Row unit: one county on one day with weather extremes and severe weather indicators (4M rows)
CREATE TEMP TABLE IF NOT EXISTS raw_daily_weather AS
SELECT 
    s.fips,
    w.obs_date,
    EXTRACT(YEAR FROM w.obs_date)::INT AS obs_year,
    CASE 
        WHEN EXTRACT(MONTH FROM w.obs_date) IN (12, 1, 2) THEN '1_Winter'
        WHEN EXTRACT(MONTH FROM w.obs_date) IN (3, 4, 5)  THEN '2_Spring'
        WHEN EXTRACT(MONTH FROM w.obs_date) IN (6, 7, 8)  THEN '3_Summer'
        ELSE '4_Fall'
    END AS season,
    
    -- Discrete hazard days (take MAX across stations in each county per day)
    MAX(CASE WHEN w.wt05 = 1 THEN 1 ELSE 0 END) AS is_hail_day,
    MAX(CASE WHEN w.wt03 = 1 THEN 1 ELSE 0 END) AS is_thunder_day,
    MAX(CASE WHEN w.wsf5 >= 200 THEN 1 ELSE 0 END) AS is_high_wind_day, -- Threshold >= 20.0 m/s ~ 44.7 miles/h
    MAX(CASE WHEN w.prcp >= 254 THEN 1 ELSE 0 END) AS is_heavy_prcp_day, -- Threshold >= 1 inch / 25.4mm
    MAX(CASE WHEN w.snow >= 100 THEN 1 ELSE 0 END) AS is_heavy_snow_day, -- Threshold >= 100mm snow

    -- Weather extremes (ended up not using them but could be useful)
    MAX(w.tmax) AS max_temp,
    MIN(w.tmin) AS min_temp,
    MAX(w.prcp) AS max_daily_prcp,
    MAX(w.snow) AS max_daily_snow,
    MAX(w.wsf5) AS peak_wind_gust
FROM comet.ghcn_daily_wide w
INNER JOIN comet.stations s ON w.station_id = s.station_id
WHERE s.fips IS NOT NULL
  AND w.obs_date >= '2021-01-01' AND w.obs_date < '2026-01-01'
GROUP BY s.fips, w.obs_date;

CREATE INDEX IF NOT EXISTS idx_temp_cdh ON raw_daily_weather (fips, obs_year, season);

CREATE TEMP TABLE IF NOT EXISTS temp_county_daily_hazards AS
SELECT 
    fips,
    obs_date,
    obs_year,
    season,
    is_hail_day,
    is_thunder_day,
    is_high_wind_day,
    is_heavy_prcp_day,
    is_heavy_snow_day,
    
    -- Total number of severe weather events (multiple events can occur on one day)
    (is_hail_day + is_thunder_day + is_high_wind_day + is_heavy_prcp_day + is_heavy_snow_day) AS compound_hazard_count,
    
    -- Total number of severe weather days
    CASE 
        WHEN (is_hail_day + is_thunder_day + is_high_wind_day + is_heavy_prcp_day + is_heavy_snow_day) > 0 THEN 1 
        ELSE 0 
    END AS is_any_hazard_day
FROM raw_daily_weather;

--Calculate totals for severe weather days and compound hazard days and unique hazard days
--For population exposure, it's better to account for unique hazard days
--For property value exposure, better to use compound hazard days
CREATE TEMP TABLE IF NOT EXISTS temp_seasonal_hazards AS
SELECT 
    fips,
    obs_year,
    season,
    SUM(is_hail_day) AS total_hail_days,
    SUM(is_thunder_day) AS total_thunder_days,
    SUM(is_high_wind_day) AS total_high_wind_days,
    SUM(is_heavy_prcp_day) AS total_heavy_prcp_days,
    SUM(is_heavy_snow_day) AS total_heavy_snow_days,
    SUM(compound_hazard_count) AS total_compound_hazard_days,
    SUM(is_any_hazard_day) AS total_unique_hazard_days
FROM temp_county_daily_hazards
GROUP BY fips, obs_year, season;

-- There are 32/24,730 stations where FIPS code is NULL. These stations are probably over water or on an island
-- See all NULL FIPS stations:
--SELECT station_id, name, state, lat, lon
--FROM stations
--WHERE fips IS NULL;

-- Precompute seasonal Zillow ZHVI so both population and property exposure filter on the exact same counties
DROP TABLE IF EXISTS temp_county_seasonal_zhvi;

CREATE TEMP TABLE IF NOT EXISTS temp_county_seasonal_zhvi AS
SELECT 
    fips,
    EXTRACT(YEAR FROM obs_date)::INT AS obs_year,
    CASE 
        WHEN EXTRACT(MONTH FROM obs_date) IN (12, 1, 2) THEN '1_Winter'
        WHEN EXTRACT(MONTH FROM obs_date) IN (3, 4, 5)  THEN '2_Spring'
        WHEN EXTRACT(MONTH FROM obs_date) IN (6, 7, 8)  THEN '3_Summer'
        ELSE '4_Fall'
    END AS season,
    AVG(zhvi) AS avg_seasonal_zhvi
FROM comet.zillow_county_monthly
GROUP BY 
    fips, 
    EXTRACT(YEAR FROM obs_date),
    CASE 
        WHEN EXTRACT(MONTH FROM obs_date) IN (12, 1, 2) THEN '1_Winter'
        WHEN EXTRACT(MONTH FROM obs_date) IN (3, 4, 5)  THEN '2_Spring'
        WHEN EXTRACT(MONTH FROM obs_date) IN (6, 7, 8)  THEN '3_Summer'
        ELSE '4_Fall'
    END;

CREATE INDEX IF NOT EXISTS idx_temp_zhvi ON temp_county_seasonal_zhvi (fips, obs_year, season);

-- Step 2: Need to evaluate severe weather *exposure* to population or real estate value
-- First temp table evaluates risk of a person encountering a severe weather day, joining on county and year
-- To be precise it is the an upper-bound estimate of exposure that measures how many days of severe weather are expected to occur in the same county that a person from this state is in
-- Second temp table ... among $100k of real estate, joining on 

DROP TABLE IF EXISTS temp_state_pop_exposure;

CREATE TEMP TABLE IF NOT EXISTS temp_state_pop_exposure AS
SELECT 
    p.state_name,
    c.obs_year,
    c.season,
    SUM(p.population) AS total_state_population,
    
    -- Individual Hazards
    SUM(c.total_hail_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0) AS hail_person_days,
    SUM(c.total_thunder_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0) AS thunder_person_days,
    SUM(c.total_high_wind_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0) AS wind_person_days,
    SUM(c.total_heavy_prcp_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0) AS rain_person_days,
    SUM(c.total_heavy_snow_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0) AS snow_person_days,
    
    -- How many severe weather days does an average person in this state experience in a season in a year?
    -- Key word: days, not events
    SUM(c.total_unique_hazard_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0) AS total_person_days

FROM temp_seasonal_hazards c
INNER JOIN comet.county_population p 
    ON c.fips = p.fips AND c.obs_year = p.obs_year
INNER JOIN temp_county_seasonal_zhvi z 
    ON c.fips = z.fips 
   AND c.obs_year = z.obs_year 
   AND c.season = z.season
WHERE z.avg_seasonal_zhvi > 0 AND p.population > 0
GROUP BY p.state_name, c.obs_year, c.season;

CREATE INDEX IF NOT EXISTS idx_temp_pop_exp ON temp_state_pop_exposure (state_name, obs_year, season);


-- Temp table 2 matches on county, season, and year.
-- Intepretation: how many severe weather events does $100k of property value in this state experience in a season in a year?
-- To be precise, it is the an upper-bound estimate of exposure that measures how many severe weather events are expected to occur in the same county that $100k of property value from this state is in


DROP TABLE IF EXISTS temp_state_value_exposure;

CREATE TEMP TABLE IF NOT EXISTS temp_state_value_exposure AS
SELECT 
    p.state_name,
    c.obs_year,
    c.season,
    
    -- Individual Hazards 
    SUM(c.total_hail_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0) AS hail_dollar_days,
    SUM(c.total_thunder_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0) AS thunder_dollar_days,
    SUM(c.total_high_wind_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0) AS wind_dollar_days,
    SUM(c.total_heavy_prcp_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0) AS rain_dollar_days,
    SUM(c.total_heavy_snow_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0) AS snow_dollar_days,
    
    -- Composite Total Hazards
    SUM(c.total_compound_hazard_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0) AS total_dollar_days

FROM temp_seasonal_hazards c
INNER JOIN comet.county_population p 
    ON c.fips = p.fips AND c.obs_year = p.obs_year
INNER JOIN temp_county_seasonal_zhvi z 
    ON c.fips = z.fips 
   AND c.obs_year = z.obs_year 
   AND c.season = z.season
WHERE z.avg_seasonal_zhvi > 0 AND p.population > 0
GROUP BY p.state_name, c.obs_year, c.season;

CREATE INDEX IF NOT EXISTS idx_temp_val_exp ON temp_state_value_exposure (state_name, obs_year, season);


-- Join both temp tables and save as a permanent table for r02_report.py
-- One row unit: all types of severe weather exposure to people and property in a state in one season in one year
DROP TABLE IF EXISTS comet.state_seasonal_weather_exposure;

CREATE TABLE comet.state_seasonal_weather_exposure AS
SELECT 
    pop.state_name,
    pop.obs_year,
    pop.season,
    pop.total_state_population,
    
    -- How many severe weather days does a typical person in the state experience in a season?
    pop.hail_person_days,
    pop.thunder_person_days,
    pop.wind_person_days,
    pop.rain_person_days,
    pop.snow_person_days,
    pop.total_person_days,
    
    -- How many severe weather events does $100k of property value in the state experience in a season?
    val.hail_dollar_days,
    val.thunder_dollar_days,
    val.wind_dollar_days,
    val.rain_dollar_days,
    val.snow_dollar_days,
    val.total_dollar_days

FROM temp_state_pop_exposure pop
INNER JOIN temp_state_value_exposure val
    ON pop.state_name = val.state_name
   AND pop.obs_year   = val.obs_year
   AND pop.season     = val.season
ORDER BY pop.state_name, pop.obs_year, pop.season;

ALTER TABLE comet.state_seasonal_weather_exposure
    ADD PRIMARY KEY (state_name, obs_year, season);