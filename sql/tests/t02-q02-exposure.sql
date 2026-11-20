-- Test for q02 (comet.state_seasonal_weather_exposure): calculate severe weather exposure
-- to people and property value a second, independent way for Summer 2024 and compare against
-- the production table, plus check that totals across all rows make sense.
-- Passes when it returns zero rows. Any row returned is a state, year, and season where the
-- two calculations disagree or the totals do not add up.

SET ROLE comet_write;
SET search_path = comet, course, public;

WITH independent_summer_2024 AS (
  SELECT
    p.state_name,
    2024 AS obs_year,
    '3_Summer'::TEXT AS season,
    SUM(c.hail_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0) AS hail_person_days,
    SUM(c.any_hazard_days * p.population)::NUMERIC / NULLIF(SUM(p.population), 0) AS total_person_days,
    SUM(c.compound_days * (p.population * z.avg_zhvi))::NUMERIC
      / NULLIF(SUM(p.population * z.avg_zhvi), 0) AS total_dollar_days
  FROM (
    SELECT
      s.fips,
      COUNT(DISTINCT w.obs_date) FILTER (WHERE w.wt05 = 1) AS hail_days,
      COUNT(DISTINCT w.obs_date) FILTER (
        WHERE w.wt05 = 1
           OR w.wt03 = 1
           OR w.wsf5 >= 200
           OR w.prcp >= 254
           OR w.snow >= 100
      ) AS any_hazard_days,
      (
        COUNT(DISTINCT w.obs_date) FILTER (WHERE w.wt05 = 1)
        + COUNT(DISTINCT w.obs_date) FILTER (WHERE w.wt03 = 1)
        + COUNT(DISTINCT w.obs_date) FILTER (WHERE w.wsf5 >= 200)
        + COUNT(DISTINCT w.obs_date) FILTER (WHERE w.prcp >= 254)
        + COUNT(DISTINCT w.obs_date) FILTER (WHERE w.snow >= 100)
      ) AS compound_days
    FROM comet.ghcn_daily_wide AS w
    JOIN comet.stations AS s USING (station_id)
    WHERE s.fips IS NOT NULL
      AND w.obs_date >= DATE '2024-06-01'
      AND w.obs_date <  DATE '2024-09-01'
    GROUP BY s.fips
  ) AS c
  JOIN comet.county_population AS p
    ON c.fips = p.fips AND p.obs_year = 2024
  JOIN (
    SELECT fips, AVG(zhvi) AS avg_zhvi
    FROM comet.zillow_county_monthly
    WHERE obs_date >= DATE '2024-06-01'
      AND obs_date <  DATE '2024-09-01'
    GROUP BY fips
  ) AS z
    ON c.fips = z.fips
  WHERE p.population > 0 AND z.avg_zhvi > 0
  GROUP BY p.state_name
),
calculation_mismatches AS (
  SELECT
    COALESCE(prod.state_name, ind.state_name) AS state_name,
    2024 AS obs_year,
    '3_Summer'::TEXT AS season,
    'calculation_mismatch'::TEXT AS failure_reason,
    prod.total_person_days AS prod_total_person_days,
    ind.total_person_days  AS ind_total_person_days,
    prod.total_dollar_days AS prod_total_dollar_days,
    ind.total_dollar_days  AS ind_total_dollar_days
  FROM (
    SELECT *
    FROM comet.state_seasonal_weather_exposure
    WHERE obs_year = 2024 AND season = '3_Summer'
  ) AS prod
  FULL JOIN independent_summer_2024 AS ind
    USING (state_name, obs_year, season)
  WHERE prod.state_name IS NULL
     OR ind.state_name IS NULL
     OR ABS(prod.hail_person_days  - ind.hail_person_days)  > 1e-6
     OR ABS(prod.total_person_days - ind.total_person_days) > 1e-6
     OR ABS(prod.total_dollar_days - ind.total_dollar_days) > 1e-6
),
total_checks AS (
  SELECT
    state_name,
    obs_year,
    season,
    'invalid_totals'::TEXT AS failure_reason,
    total_person_days AS prod_total_person_days,
    (hail_person_days + thunder_person_days + wind_person_days + rain_person_days + snow_person_days) AS ind_total_person_days,
    total_dollar_days AS prod_total_dollar_days,
    (hail_dollar_days + thunder_dollar_days + wind_dollar_days + rain_dollar_days + snow_dollar_days) AS ind_total_dollar_days
  FROM comet.state_seasonal_weather_exposure
  WHERE total_state_population IS NULL OR total_state_population <= 0
     OR total_person_days IS NULL OR total_person_days < 0 OR total_person_days > 92
     OR total_dollar_days IS NULL OR total_dollar_days < 0
     -- Unique severe weather days per person cannot exceed the sum of individual severe weather days
     OR total_person_days > (hail_person_days + thunder_person_days + wind_person_days + rain_person_days + snow_person_days) + 1e-6
     -- Total severe weather events on property value must equal the sum of individual severe weather events
     OR ABS(total_dollar_days - (hail_dollar_days + thunder_dollar_days + wind_dollar_days + rain_dollar_days + snow_dollar_days)) > 1e-6
)
SELECT * FROM calculation_mismatches
UNION ALL
SELECT * FROM total_checks;