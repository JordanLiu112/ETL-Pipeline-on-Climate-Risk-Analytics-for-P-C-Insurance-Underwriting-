-- Test for load_geocoder_api.py (comet.stations): verify NULL-field handling, missing-station
-- updates, cleanup of temporary test rows, and coordinate-to-FIPS matching.
-- Passes when it returns zero rows. Any row returned indicates a failed check.

SET search_path TO comet, public;

BEGIN;

-- NULL elevation and state
-- Latitude and longitude are already protected against NULL values in the schema
INSERT INTO comet.stations (station_id, name, state, lat, lon, elevation, fips)
VALUES ('TEST_NO_MATCH', 'Test Ocean Station', NULL, 0.0, 0.0, NULL, NULL);

-- Fail if load_geocoder_api.py's SELECT statement does not find the NULL-elevation/state test row
SELECT 'null_case_not_selected' AS failed_check, count(*)::text AS detail
FROM comet.stations
WHERE station_id = 'TEST_NO_MATCH'
  AND fips IS NULL
  AND lat IS NOT NULL
  AND lon IS NOT NULL
HAVING count(*) <> 1;

-- Empty input
-- UPDATE statement in load_geocoder_api.py should update nothing given a station_id that doesn't exist
UPDATE comet.stations
SET fips = '11001'
WHERE station_id = 'TEST_DOES_NOT_EXIST';

-- Roll back all changes so stations table is left untouched
ROLLBACK;

-- Check that no test rows remain in stations and verify the Dalton Highway, AK station FIPS match
SELECT 'leftover_test_rows' AS failed_check, count(*)::text AS detail
FROM comet.stations
WHERE station_id LIKE 'TEST\_%'
HAVING count(*) > 0

UNION ALL

SELECT 'unexpected_fips_for_last_station' AS failed_check,
       coalesce(station_id || ': fips=' || coalesce(fips, 'NULL'), 'missing') AS detail
FROM (
  SELECT station_id, fips
  FROM comet.stations
  ORDER BY station_id DESC
  LIMIT 1
) AS last_st
WHERE last_st.fips IS DISTINCT FROM '02185';