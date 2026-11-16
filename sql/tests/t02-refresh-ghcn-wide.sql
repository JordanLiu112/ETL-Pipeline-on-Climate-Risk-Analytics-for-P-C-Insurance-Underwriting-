SET ROLE comet_write;
SET search_path = comet, course, public;

-- Confirm the run was logged in ingestion_runs with the right number of rows staged, inserted, updated
SELECT *
FROM ingestion_runs
ORDER BY run_id DESC
LIMIT 10;

SELECT *
FROM ingestion_runs
WHERE source = 'GHCN Daily Meteorological Data';

-- Count 2026 rows for plausibility. There should be ~1.9M rows
SELECT reltuples::bigint AS estimated_row_count
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'comet'
  AND c.relname = 'ghcn_daily_wide_2026';


-- Check latest inserted rows. They should have recent dates.
SELECT * 
FROM comet.ghcn_daily_wide_2026
ORDER BY ctid DESC
LIMIT 10;

-- Check data from last month's observations for plausibility
SELECT
    obs_date,
    count(*)                  AS total_rows,
    count(DISTINCT station_id) AS unique_stations,
    min(tmin)                 AS min_temp,
    round(avg(prcp), 2)       AS avg_prcp,
    max(tmax)                 AS max_temp
FROM ghcn_daily_wide
WHERE obs_date >= CURRENT_DATE - 30 AND obs_date < CURRENT_DATE + 1
GROUP BY obs_date
ORDER BY obs_date;
-- Result: on most dates, ~4.6K total rows, same number of unique stations, around -200 (-20.0 C) minimum temperature, ~400 max temp
-- Recent dates have fewer rows/stations reporting meteorological observations
-- All plausible values

-- Follow a single station example (USC00452157) over last month
SELECT obs_date, tmax, tmin, prcp, snow, wt03, wt05, wsf5
FROM ghcn_daily_wide
WHERE station_id = 'USC00452157'
ORDER BY obs_date DESC
LIMIT 30;


