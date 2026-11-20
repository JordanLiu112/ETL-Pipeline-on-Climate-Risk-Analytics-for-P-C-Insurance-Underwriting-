-- Test for the NOAA refresh process.
-- Checks for duplicate or missing event IDs, missing or incorrect
-- fatality event dates, and fatalities without matching Details records.
-- Each check returns PASS or FAIL. Additional queries show data coverage
-- and recent ingestion logs.

SET ROLE comet_write;
SET search_path = comet, course, public;

WITH checks AS (
    SELECT
        'Details: unique non-null event_id (2016-2025)' AS test_name,
        COUNT(*) - COUNT(DISTINCT event_id) AS observed,
        0::bigint AS expected
    FROM comet.storm_details_10yr
    WHERE year BETWEEN 2016 AND 2025

    UNION ALL

    SELECT
        'Fatalities: missing event_yearmonth for 2016-2025 Details',
        COUNT(*) FILTER (WHERE f.event_yearmonth IS NULL),
        0::bigint
    FROM comet.storm_fatalities_10yr f
    JOIN comet.storm_details_10yr d ON d.event_id = f.event_id
    WHERE d.year BETWEEN 2016 AND 2025

    UNION ALL

    SELECT
        'Fatalities: event_yearmonth agrees with parent Details',
        COUNT(*) FILTER (WHERE f.event_yearmonth IS DISTINCT FROM d.begin_yearmonth),
        0::bigint
    FROM comet.storm_fatalities_10yr f
    JOIN comet.storm_details_10yr d ON d.event_id = f.event_id
    WHERE d.year BETWEEN 2016 AND 2025

    UNION ALL

    SELECT
        'Fatalities: no unmatched parent event_id',
        COUNT(*),
        0::bigint
    FROM comet.storm_fatalities_10yr f
    LEFT JOIN comet.storm_details_10yr d ON f.event_id = d.event_id
    WHERE d.event_id IS NULL

)
SELECT test_name, expected, observed,
       CASE WHEN expected = observed THEN 'PASS' ELSE 'FAIL' END AS result
FROM checks
ORDER BY test_name;

-- Coverage is inspected, not asserted: earlier development included 2015 rows.
SELECT year, COUNT(*) AS details_rows
FROM comet.storm_details_10yr
GROUP BY year
ORDER BY year;

-- Inspect past ingestion log evidence; this is NOT an assertive test:
SELECT source, started_at, rows_staged, rows_inserted, rows_updated
FROM comet.ingestion_runs
WHERE source ILIKE '%noaa%' OR source ILIKE '%storm%'
ORDER BY started_at DESC
LIMIT 20;