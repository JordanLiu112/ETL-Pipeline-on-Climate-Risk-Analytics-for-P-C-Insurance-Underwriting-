-- Test for comet.ghcn_daily_wide and comet.ingestion_runs: verify ingestion logging,
-- 2026 partition row count, daily station counts, and plausible temperature/precipitation values.
-- Passes when it returns zero rows. Any row returned indicates a failed check.

SET ROLE comet_write;
SET search_path = comet, course, public;

-- 1. Confirm the run was logged in ingestion_runs
SELECT 'missing_ingestion_log' AS failed_check, '0 runs logged' AS detail
WHERE NOT EXISTS (
    SELECT 1
    FROM ingestion_runs
    WHERE source = 'GHCN Daily Meteorological Data'
)

UNION ALL

-- 2. Count 2026 rows for plausibility (should be ~1.9M rows)
SELECT 'low_2026_row_count' AS failed_check, reltuples::bigint::text AS detail
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'comet'
  AND c.relname = 'ghcn_daily_wide_2026'
  AND c.reltuples::bigint < 1500000

UNION ALL

-- 3. Check data from last month's observations for plausibility
SELECT 'implausible_daily_weather' AS failed_check,
       obs_date::text || ': rows=' || count(*) || ', min_temp=' || coalesce(min(tmin)::text, 'NULL')
       || ', max_temp=' || coalesce(max(tmax)::text, 'NULL') || ', avg_prcp=' || coalesce(round(avg(prcp), 2)::text, 'NULL') AS detail
FROM ghcn_daily_wide
WHERE obs_date >= CURRENT_DATE - 30 AND obs_date < CURRENT_DATE + 1
GROUP BY obs_date
HAVING count(*) <> count(DISTINCT station_id)
    OR min(tmin) < -700
    OR max(tmax) > 600
    OR min(prcp) < 0

UNION ALL

-- 4. Follow a single station example (USC00452157) over last month for valid temperature bounds
SELECT 'implausible_station_example' AS failed_check,
       obs_date::text || ': tmax=' || coalesce(tmax::text, 'NULL') || ', tmin=' || coalesce(tmin::text, 'NULL') AS detail
FROM (
    SELECT obs_date, tmax, tmin
    FROM ghcn_daily_wide
    WHERE station_id = 'USC00452157'
    ORDER BY obs_date DESC
    LIMIT 30
) AS st
WHERE (tmax IS NOT NULL AND tmin IS NOT NULL AND tmax < tmin)
   OR tmax > 600
   OR tmin < -700;