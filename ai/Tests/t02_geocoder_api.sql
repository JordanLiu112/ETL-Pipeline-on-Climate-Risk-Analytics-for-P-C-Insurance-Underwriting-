-- AI Check 7: my own tests on using the geocoder API loader on a NULL case and an empty input case
-- Also double-checks one example to make sure the latitude and longitude correspond to the right FIPS code
-- WARNING: The NULL test modifies the actual stations table, so run this script from top to bottom
-- There are checks after the rollback to double confirm that no test rows with wrong data remain in stations.

SET search_path TO comet, public;

BEGIN;

-- NULL elevation and state
-- Latitude and longitude are already protected against NULL values in the schema
INSERT INTO comet.stations (station_id, name, state, lat, lon, elevation, fips)
VALUES ('TEST_NO_MATCH', 'Test Ocean Station', NULL, 0.0, 0.0, NULL, NULL);

-- Make sure this SELECT statement in load_geocoder_api.py accepts it despite NULL elevation and state
SELECT station_id, lat, lon
FROM comet.stations
WHERE station_id = 'TEST_NO_MATCH'
  AND fips IS NULL
  AND lat IS NOT NULL
  AND lon IS NOT NULL;
-- Expected result: 1 row returned ('TEST_NO_MATCH', 0, 0)

-- Empty input
-- UPDATE statement in load_geocoder_api.py should update nothing given a station_id that doesn't exist
UPDATE comet.stations
SET fips = '11001'
WHERE station_id = 'TEST_DOES_NOT_EXIST';
-- Expected result: UPDATE 0

-- Roll back all changes so stations table is left untouched
ROLLBACK;

-- Check that the test rows are no longer in stations
SELECT COUNT(*) AS leftover_test_rows
FROM comet.stations
WHERE station_id LIKE 'TEST_%';
-- Expected result: 0

-- Run this if there are remaining test rows. It's redundant if there are not.
DELETE FROM comet.stations
WHERE station_id LIKE 'TEST\_%';
-- Expected result: DELETE 0

-- Verify that the longitude and latitude actually corresponds to the FIPS code for one example
SELECT * FROM comet.stations
ORDER BY station_id DESC
LIMIT 1;
-- Expected result: fips = 02185, latitude = 68.65, longitude = -149.39
-- A quick check using Open Map Lab finds that the latitude and longitude corresponds to Dalton Highway, Alaska
-- Dalton Highway, Alaska is part of the North Slope Borough which has a FIPS code of 02185
-- https://openmaplab.com/tools/latitude-longitude-finder