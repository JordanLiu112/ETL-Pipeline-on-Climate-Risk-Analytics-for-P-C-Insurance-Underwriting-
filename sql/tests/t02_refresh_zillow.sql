-- Test for refresh_zillow.py (comet.zillow_county_monthly and comet.ingestion_runs):
-- verify ingestion logging, monthly county uniqueness, plausible ZHVI ranges, and Los Angeles
-- County (06037) continuity.
-- Passes when it returns zero rows. Any row returned indicates a failed check.

SET ROLE comet_write;
SET search_path = comet, course, public;

-- 1. Confirm at least one Zillow refresh was logged in ingestion_runs
SELECT 'missing_ingestion_log' AS failed_check, '0 runs logged' AS detail
WHERE NOT EXISTS (
    SELECT 1
    FROM ingestion_runs
    WHERE source = 'Zillow County Home Value Estimates'
)

UNION ALL

-- 2. Check county count, uniqueness, and price range from recent month data for plausibility
SELECT 'implausible_monthly_summary' AS failed_check,
       obs_date::text || ': rows=' || count(*) || ', distinct=' || count(DISTINCT region_id)
       || ', min=' || min(zhvi) || ', avg=' || round(avg(zhvi), 2) || ', max=' || max(zhvi) AS detail
FROM zillow_county_monthly
WHERE obs_date >= '2026-09-01' AND obs_date < '2026-10-01'
GROUP BY obs_date
HAVING count(*) <> count(DISTINCT region_id)
    OR count(*) < 3000
    OR min(zhvi) <= 10000
    OR avg(zhvi) NOT BETWEEN 100000 AND 1000000
    OR max(zhvi) <= 1000000

UNION ALL

-- 3. Follow a single county example (Los Angeles County) over last 10 months
SELECT 'implausible_la_county_zhvi' AS failed_check,
       obs_date::text || ': zhvi=' || coalesce(zhvi::text, 'NULL') AS detail
FROM (
    SELECT obs_date, zhvi
    FROM zillow_county_monthly
    WHERE fips = '06037'
    ORDER BY obs_date DESC
    LIMIT 10
) AS la
WHERE zhvi IS NULL OR zhvi NOT BETWEEN 500000 AND 2000000;