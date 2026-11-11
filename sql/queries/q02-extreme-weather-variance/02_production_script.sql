SET ROLE comet_write;
SET search_path = comet, course, public;

-- Increase working memory (it'll take a few minutes to run)
SET work_mem = '256MB';
-- Enable parallel query workers to scan 10M rows across multiple CPU cores
SET max_parallel_workers_per_gather = 4;

SET search_path TO comet, public;

-- How does severe weather exposure (e.g., hail) vary by season across targeted regions, and what are the implications for seasonal asset pricing?
-- Better to count discrete hazard days than averaging raw values over season to model risk
-- Need to adjust for station density, station coverage, and population density
-- Let property value exposure be population x avg Zillow home value ()

-- Steps: 
-- What if 10 weather stations in a county record hail on the same day?
-- Step 1: Need to deduplicate severe weather events by day and county

-- Row unit: one county on one day with weather extremes and severe weather indicators (4M rows)
CREATE TEMP TABLE IF NOT EXISTS temp_county_daily_hazards AS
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
    
    -- Discrete Hazard Days (take MAX across stations in each county per day)
    MAX(CASE WHEN w.wt05 = 1 THEN 1 ELSE 0 END) AS is_hail_day,
    MAX(CASE WHEN w.wt03 = 1 THEN 1 ELSE 0 END) AS is_thunder_day,
    MAX(CASE WHEN w.wsf5 >= 200 THEN 1 ELSE 0 END) AS is_high_wind_day, -- Threshold >= 20.0 m/s ~ 44.7 miles/h
    MAX(CASE WHEN w.prcp >= 254 THEN 1 ELSE 0 END) AS is_heavy_prcp_day, -- Threshold >= 1 inch / 25.4mm
    MAX(CASE WHEN w.snow >= 100 THEN 1 ELSE 0 END) AS is_heavy_snow_day, -- Threshold >= 100mm snow
    
    -- Continuous Weather Extremes per County-Day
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

CREATE INDEX IF NOT EXISTS idx_temp_cdh ON temp_county_daily_hazards (fips, obs_year, season);

-- Row unit: one county in one season in one year and its totals for extreme weather events
SELECT 
    fips,
    obs_year,
    season,
    -- Hazard Day Counts
    SUM(is_hail_day)       AS total_hail_days,
    SUM(is_thunder_day)    AS total_thunder_days,
    SUM(is_high_wind_day)  AS total_high_wind_days,
    SUM(is_heavy_prcp_day) AS total_heavy_prcp_days,
    SUM(is_heavy_snow_day) AS total_heavy_snow_days,
    
    -- Seasonal Continuous Summaries
    MAX(max_temp)        AS seasonal_max_temp,
    MIN(min_temp)        AS seasonal_min_temp,
    MAX(peak_wind_gust)  AS seasonal_peak_wind_gust,
    SUM(max_daily_prcp)  AS seasonal_est_prcp,
    SUM(max_daily_snow)  AS seasonal_est_snow
FROM temp_county_daily_hazards
GROUP BY fips, obs_year, season
ORDER BY fips, obs_year, season;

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
    (SUM(is_hail_day) + SUM(is_thunder_day) + SUM(is_high_wind_day) 
     + SUM(is_heavy_prcp_day) + SUM(is_heavy_snow_day)) AS total_hazard_days
FROM temp_county_daily_hazards
GROUP BY fips, obs_year, season;

-- There are 32/24,730 stations where FIPS code is NULL. These stations are probably over water or on an island
-- See all NULL FIPS stations:
--SELECT station_id, name, state, lat, lon
--FROM stations
--WHERE fips IS NULL;

-- Step 2: Need to evaluate severe weather *exposure* to population or real estate value
-- First temp table evaluates risk of encountering severe weather event among 100k people, joining on county and year
-- Second temp table ... among $100k of real estate, joining on 

DROP TABLE IF EXISTS temp_state_pop_exposure;

CREATE TEMP TABLE temp_state_pop_exposure AS
SELECT 
    p.state_name,
    c.obs_year,
    c.season,
    SUM(p.population) AS total_state_population,
    
    -- Individual Hazards (Person-Days per 100k People)
    ROUND((SUM(c.total_hail_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0)) * 100000, 2) AS hail_person_days_per_100k_people,
    ROUND((SUM(c.total_thunder_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0)) * 100000, 2) AS thunder_person_days_per_100k_people,
    ROUND((SUM(c.total_high_wind_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0)) * 100000, 2) AS wind_person_days_per_100k_people,
    ROUND((SUM(c.total_heavy_prcp_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0)) * 100000, 2) AS rain_person_days_per_100k_people,
    ROUND((SUM(c.total_heavy_snow_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0)) * 100000, 2) AS snow_person_days_per_100k_people,
    
    -- Composite Total Hazards
    ROUND((SUM(c.total_hazard_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0)) * 100000, 2) AS total_person_days_per_100k_people

FROM temp_seasonal_hazards c
INNER JOIN comet.county_population p 
    ON c.fips = p.fips AND c.obs_year = p.obs_year
WHERE p.population > 0
GROUP BY p.state_name, c.obs_year, c.season;

CREATE INDEX idx_temp_pop_exp ON temp_state_pop_exposure (state_name, obs_year, season);


-- Temp table 2 matches on county, season, and year.
-- Intepretation: the total hazard-days experienced per $100,000 tier of single-family housing value across the state.
-- County hazard days weighted by county population x ZHVI (seasonal average)
-- Value weighted exposure at state level per $100k = Sum of (hazard days x county population x ZHVI) / Sum of (county population x ZHVI)

DROP TABLE IF EXISTS temp_state_value_exposure;

CREATE TEMP TABLE temp_state_value_exposure AS
WITH county_seasonal_zhvi AS (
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
        END
)
SELECT 
    p.state_name,
    c.obs_year,
    c.season,
    
    -- Individual Hazards (Dollar-Days per $100k Value)
    ROUND((SUM(c.total_hail_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0)) * 100000, 2) AS hail_dollar_days_per_100k_value,
    ROUND((SUM(c.total_thunder_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0)) * 100000, 2) AS thunder_dollar_days_per_100k_value,
    ROUND((SUM(c.total_high_wind_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0)) * 100000, 2) AS wind_dollar_days_per_100k_value,
    ROUND((SUM(c.total_heavy_prcp_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0)) * 100000, 2) AS rain_dollar_days_per_100k_value,
    ROUND((SUM(c.total_heavy_snow_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0)) * 100000, 2) AS snow_dollar_days_per_100k_value,
    
    -- Composite Total Hazards
    ROUND((SUM(c.total_hazard_days * (p.population * z.avg_seasonal_zhvi))::NUMERIC / NULLIF(SUM(p.population * z.avg_seasonal_zhvi), 0)) * 100000, 2) AS total_dollar_days_per_100k_value

FROM temp_seasonal_hazards c
INNER JOIN comet.county_population p 
    ON c.fips = p.fips AND c.obs_year = p.obs_year
INNER JOIN county_seasonal_zhvi z 
    ON c.fips = z.fips 
   AND c.obs_year = z.obs_year 
   AND c.season = z.season
WHERE z.avg_seasonal_zhvi > 0 AND p.population > 0
GROUP BY p.state_name, c.obs_year, c.season;

CREATE INDEX idx_temp_val_exp ON temp_state_value_exposure (state_name, obs_year, season);

-- Final query: join both temp tables to get population-weighted and value-weighted exposure to severe weather across states

SELECT 
    pop.state_name,
    pop.obs_year,
    pop.season,
    pop.total_state_population,
    
    -- 1. Demographically Weighted (Person-Days per 100k Residents)
    pop.hail_person_days_per_100k_people,
    pop.thunder_person_days_per_100k_people,
    pop.wind_person_days_per_100k_people,
    pop.rain_person_days_per_100k_people,
    pop.snow_person_days_per_100k_people,
    pop.total_person_days_per_100k_people,
    
    -- 2. Wealth-Weighted (Dollar-Days per $100k Value)
    val.hail_dollar_days_per_100k_value,
    val.thunder_dollar_days_per_100k_value,
    val.wind_dollar_days_per_100k_value,
    val.rain_dollar_days_per_100k_value,
    val.snow_dollar_days_per_100k_value,
    val.total_dollar_days_per_100k_value

FROM temp_state_pop_exposure pop
INNER JOIN temp_state_value_exposure val
    ON pop.state_name = val.state_name
   AND pop.obs_year   = val.obs_year
   AND pop.season     = val.season
ORDER BY pop.state_name, pop.obs_year, pop.season;