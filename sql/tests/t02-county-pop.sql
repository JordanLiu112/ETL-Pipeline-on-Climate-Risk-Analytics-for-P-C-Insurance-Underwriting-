-- Test for comet.county_population: verify the table is populated and all rows have
-- valid 5-digit FIPS codes, observation years, names, and positive populations.
-- Passes when it returns zero rows. Any row returned is a bad or missing record.

SET ROLE comet_write;
SET search_path = comet, course, public;

SELECT
    fips,
    obs_year,
    state_name,
    county_name,
    population
FROM comet.county_population
WHERE fips !~ '^[0-9]{5}$'
   OR fips LIKE '%000'
   OR obs_year < 2021
   OR trim(state_name) = ''
   OR trim(county_name) = ''
   OR population <= 0

UNION ALL

-- Fail if the table is empty
SELECT NULL, NULL, NULL, NULL, NULL
WHERE NOT EXISTS (SELECT 1 FROM comet.county_population);