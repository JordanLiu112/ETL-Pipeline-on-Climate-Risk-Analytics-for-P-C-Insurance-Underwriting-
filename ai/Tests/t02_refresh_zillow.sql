SET ROLE comet_write;
SET search_path = comet, course, public;

-- Confirm the run was logged in ingestion_runs with the right number of rows staged, inserted, updated
SELECT *
FROM ingestion_runs
WHERE source = 'zillow.county_zhvi_monthly';
-- Result: I ran a refresh on 2026-11-12 on Oct 2026 data with 9212 rows staged, 0 inserted, 0 updated. This was successfully logged.

-- Check county count, uniqueness, and price range for plausibility
-- Total rows and unique counties should be the same, and the min, avg, and max ZHVI values should be plausible home values
SELECT
    obs_date,
    count(*)                  AS total_rows,
    count(DISTINCT region_id) AS unique_counties,
    min(zhvi)                 AS min_zhvi,
    round(avg(zhvi), 2)       AS avg_zhvi,
    max(zhvi)                 AS max_zhvi
FROM zillow_county_monthly
WHERE obs_date >= '2025-09-01' AND obs_date < '2025-10-01'
GROUP BY obs_date
ORDER BY obs_date;
-- Result: 3070 total rows, 3070 unique counties, min ZHVI ~45k, avg ZHVI ~264k, max ZHVI ~2.9m
-- All plausible values. The reason why 9070 rows are staged but there are only 3070 counties is due to the wide-to-long table conversion.

-- Follow a single county example (Los Angeles County) over last 10 months
SELECT region_id, fips, region_name, state, obs_date, zhvi
FROM zillow_county_monthly
WHERE fips = '06037'
ORDER BY obs_date DESC
LIMIT 10;
-- Result: ZHVI values in the last ten months for Los Angeles County, which are all around ~870k