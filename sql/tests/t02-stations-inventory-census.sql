SET ROLE comet_write;
SET search_path = comet, course, public;

-- View latest ingestion runs
SELECT * FROM comet.ingestion_runs ORDER BY ctid DESC LIMIT 10;

-- Count rows in stations, inventory, and census tables after refresh
SELECT COUNT(*) AS total_rows
FROM comet.stations;
-- Should be close to 24730

SELECT COUNT(*) AS total_rows
FROM comet.ghcn_inventory;
-- Should be close to 327629

SELECT COUNT(*) AS total_rows
FROM comet.county_population;
-- Should be close to 15720

SELECT COUNT(*) AS null_fips
FROM comet.stations
WHERE fips IS NULL;

-- See latest rows
SELECT * FROM comet.stations ORDER BY ctid DESC LIMIT 5;
SELECT * FROM comet.ghcn_inventory ORDER BY ctid DESC LIMIT 5;
SELECT * FROM comet.county_population ORDER BY ctid DESC LIMIT 5;
-- They should be dated to 2026 or 2025 for county_population

-- Check that census data is between 2021 and 2025
SELECT min(obs_year) AS min_year, max(obs_year) AS max_year
FROM comet.county_population;


-- Check total size of all tables
SELECT
    pg_size_pretty(sum(pg_total_relation_size(format('%I.%I', schemaname, tablename)))::bigint) AS total_size,
    round(
        sum(pg_total_relation_size(format('%I.%I', schemaname, tablename))) / (2.0 * 1024 * 1024 * 1024) * 100,
        2
    ) AS pct_of_2gb_budget
FROM pg_tables
WHERE schemaname = 'comet';

-- Check individual size of each table
SELECT
    tablename,
    pg_size_pretty(pg_total_relation_size(format('%I.%I', schemaname, tablename))) AS total_size,
    pg_size_pretty(pg_relation_size(format('%I.%I', schemaname, tablename))) AS table_only_size,
    pg_size_pretty(pg_indexes_size(format('%I.%I', schemaname, tablename))) AS indexes_size,
    round(
        pg_total_relation_size(format('%I.%I', schemaname, tablename)) / (2.0 * 1024 * 1024 * 1024) * 100,
        1
    ) AS pct_of_2gb_budget
FROM pg_tables
WHERE schemaname = 'comet'
ORDER BY pg_total_relation_size(format('%I.%I', schemaname, tablename)) DESC;
--ghcn_daily_wide, storm_details_60yr, and storm_details_10yr are taking up a lot of space
--the primary keys for ghcn_daily_wide are using ~600 mb 

