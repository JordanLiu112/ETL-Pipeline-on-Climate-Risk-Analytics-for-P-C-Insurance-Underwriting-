-- Test for comet.stations, comet.ghcn_inventory, and comet.county_population:
-- verify ingestion logging, expected row counts, NULL FIPS count, Census year range (2021-2025),
-- and total schema size within the 8 GB budget.
-- Passes when it returns zero rows. Any row returned indicates a failed check.

SET ROLE comet_write;
SET search_path = comet, course, public;

-- 1. Verify ingestion_runs has entries
SELECT 'empty_ingestion_runs' AS failed_check, '0 rows' AS detail
WHERE NOT EXISTS (SELECT 1 FROM comet.ingestion_runs)

UNION ALL

-- 2. Check row counts in stations (~24,730), inventory (~327,629), and census (~15,720)
SELECT 'unexpected_stations_count' AS failed_check, count(*)::text AS detail
FROM comet.stations
HAVING count(*) < 24000

UNION ALL

SELECT 'unexpected_inventory_count' AS failed_check, count(*)::text AS detail
FROM comet.ghcn_inventory
HAVING count(*) < 320000

UNION ALL

SELECT 'unexpected_census_count' AS failed_check, count(*)::text AS detail
FROM comet.county_population
HAVING count(*) < 15000

UNION ALL

-- 3. Check that stations with NULL FIPS stay small (expected ~32 island/over-water stations)
SELECT 'too_many_null_fips' AS failed_check, count(*)::text AS detail
FROM comet.stations
WHERE fips IS NULL
HAVING count(*) > 100

UNION ALL

-- 4. Check that census data covers 2021 through 2025
SELECT 'unexpected_census_year_range' AS failed_check,
       coalesce(min(obs_year)::text, 'NULL') || ' to ' || coalesce(max(obs_year)::text, 'NULL') AS detail
FROM comet.county_population
HAVING min(obs_year) IS DISTINCT FROM 2021 OR max(obs_year) < 2025

UNION ALL

-- 5. Check total size of all tables is within the 8 GB budget
SELECT 'schema_exceeds_8gb_budget' AS failed_check,
       pg_size_pretty(sum(pg_total_relation_size(format('%I.%I', schemaname, tablename)))::bigint) AS detail
FROM pg_tables
WHERE schemaname = 'comet'
HAVING sum(pg_total_relation_size(format('%I.%I', schemaname, tablename))) > 8.0 * 1024 * 1024 * 1024;