-- Test for the historical NOAA Storm Events Details table.
-- Checks for duplicate or missing event IDs, valid year ranges, and
-- whether 2016-2025 Details records are included in the historical table.
-- Each check returns PASS or FAIL. Additional queries show year coverage.

SET ROLE comet_write;
SET search_path = comet, course, public;

WITH checks AS (
    SELECT 'Historical Details: duplicate/null event_id' AS test_name,
           COUNT(*) - COUNT(DISTINCT event_id) AS observed, 0::bigint AS expected
    FROM comet.storm_details_60yr
    UNION ALL
    SELECT 'Historical Details: years outside schema scope 1950-2026',
           COUNT(*), 0::bigint
    FROM comet.storm_details_60yr
    WHERE year IS NULL OR year NOT BETWEEN 1950 AND 2026
    UNION ALL
    SELECT '2016-2025 Details events not represented in historical table',
           COUNT(*), 0::bigint
    FROM comet.storm_details_10yr d
    LEFT JOIN comet.storm_details_60yr h ON h.event_id = d.event_id
    WHERE d.year BETWEEN 2016 AND 2025 AND h.event_id IS NULL
)
SELECT test_name, expected, observed,
       CASE WHEN observed = expected THEN 'PASS' ELSE 'FAIL' END AS result
FROM checks
ORDER BY test_name;

-- Scope investigation, not a pass/fail requirement: verify what years were loaded.
SELECT MIN(year) AS first_year, MAX(year) AS last_year,
       COUNT(*) AS historical_event_records
FROM comet.storm_details_60yr;

-- Year-boundary investigation: rows at 1965/1966 and 2025/2026.
SELECT year, COUNT(*) AS event_records
FROM comet.storm_details_60yr
WHERE year IN (1965, 1966, 2025, 2026)
GROUP BY year
ORDER BY year;

