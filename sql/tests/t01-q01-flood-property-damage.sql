-- Test for q01-flood-property-damage.sql (main five-year state comparison).
-- Checks the calculations on sample data and the NOAA inputs used by Q01.
-- Passes when it returns zero rows. Any returned row describes a failed check.

WITH sample(event_id, state, year, event_type, damage_property) AS (
    VALUES
        (1, 'AA', 2016, 'Flood',       '1.00K'),
        (2, 'AA', 2019, 'Flash Flood', '2.00M'),
        (3, 'AA', 2021, 'Flood',       '0.00K'),
        (4, 'AA', 2025, 'Flood',       '3.00K'),
        (5, 'AA', 2025, 'Hail',        '900.00B'), -- excluded event type
        (6, 'AA', 2015, 'Flood',       '7.00B'),   -- excluded year
        (7, 'BB', 2022, 'Flash Flood', '0.50M'),
        (8, 'CC', 2024, 'Flood',       NULL),      -- missing damage estimate
        (9, 'PUERTO RICO', 2024, 'Flood', '5.00B'), -- excluded jurisdiction
        (10, 'DD', 2017, 'Flood',       '1.00M'),
        (11, 'DD', 2022, 'Flood',       '2.00M'),
        (12, 'DD', 2023, 'Flash Flood', '4.00M')
),

-- Use the same event and year filters as the main Q01 comparison.
sample_floods AS (
    SELECT
        state,
        year,
        CASE WHEN damage_property ~ '^[0-9]+(\.[0-9]+)?[KMB]$'
             THEN LEFT(damage_property, LENGTH(damage_property) - 1)::numeric *
                  CASE RIGHT(damage_property, 1)
                      WHEN 'K' THEN 1000
                      WHEN 'M' THEN 1000000
                      WHEN 'B' THEN 1000000000
                  END
        END AS damage_usd
    FROM sample
    WHERE event_type IN ('Flood', 'Flash Flood')
      AND year BETWEEN 2016 AND 2025
      AND state NOT IN (
          'PUERTO RICO', 'GUAM', 'AMERICAN SAMOA',
          'VIRGIN ISLANDS', 'DISTRICT OF COLUMBIA'
      )
),

sample_periods AS (
    SELECT
        state,
        COUNT(*) FILTER (WHERE year <= 2020) AS earlier_events,
        COUNT(*) FILTER (WHERE year >= 2021) AS later_events,
        SUM(damage_usd) FILTER (WHERE year <= 2020) AS earlier_damage,
        SUM(damage_usd) FILTER (WHERE year >= 2021) AS later_damage,
        AVG(damage_usd) FILTER (WHERE year <= 2020) AS earlier_avg,
        AVG(damage_usd) FILTER (WHERE year >= 2021) AS later_avg,
        COUNT(*) FILTER (WHERE damage_usd IS NULL) AS missing_damage
    FROM sample_floods
    GROUP BY state
),

real_floods AS (
    SELECT event_id, year, damage_property
    FROM comet.storm_details_10yr
    WHERE event_type IN ('Flood', 'Flash Flood')
      AND year BETWEEN 2016 AND 2025
      AND state NOT IN (
          'PUERTO RICO', 'GUAM', 'AMERICAN SAMOA',
          'VIRGIN ISLANDS', 'DISTRICT OF COLUMBIA'
      )
),

failures AS (
    -- 1. Damage totals, event counts, averages, and percentage changes.
    SELECT 'AA: five-year comparison calculations' AS failed_check,
           'Expected 2 events in each period, -$2.00M damage change, '
           || '0% frequency change, and -99.85% severity change' AS detail
    WHERE NOT EXISTS (
        SELECT 1 FROM sample_periods
        WHERE state = 'AA'
          AND earlier_events = 2 AND later_events = 2
          AND earlier_damage = 2001000 AND later_damage = 3000
          AND earlier_avg = 1000500 AND later_avg = 1500
          AND ROUND((later_damage - earlier_damage) / 1000000, 2) = -2.00
          AND ROUND(100.0 * (later_events - earlier_events)
                    / NULLIF(earlier_events, 0), 2) = 0
          AND ROUND(100.0 * (later_avg - earlier_avg)
                    / NULLIF(earlier_avg, 0), 2) = -99.85
    )

    UNION ALL
    -- 2. A state with only later-period events has no earlier-period average.
    SELECT 'BB: only later-period records',
           'Expected 1 later event, $500,000 damage, and no earlier-period average'
    WHERE NOT EXISTS (
        SELECT 1 FROM sample_periods
        WHERE state = 'BB'
          AND earlier_events = 0 AND later_events = 1
          AND earlier_damage IS NULL AND earlier_avg IS NULL
          AND later_damage = 500000
    )

    UNION ALL
    -- 3. Missing damage is not the same as a recorded zero.
    SELECT 'CC: missing property damage',
           'Expected 1 event with a NULL damage estimate and NULL average'
    WHERE NOT EXISTS (
        SELECT 1 FROM sample_periods
        WHERE state = 'CC'
          AND later_events = 1 AND missing_damage = 1
          AND later_damage IS NULL AND later_avg IS NULL
    )

    UNION ALL
    -- 4. Check increases in both event frequency and average damage.
    SELECT 'DD: positive frequency and severity changes',
           'Expected +$5.00M damage, +100% frequency, and +200% severity'
    WHERE NOT EXISTS (
        SELECT 1 FROM sample_periods
        WHERE state = 'DD'
          AND earlier_events = 1 AND later_events = 2
          AND earlier_damage = 1000000 AND later_damage = 6000000
          AND earlier_avg = 1000000 AND later_avg = 3000000
          AND ROUND((later_damage - earlier_damage) / 1000000, 2) = 5.00
          AND ROUND(100.0 * (later_events - earlier_events)
                    / NULLIF(earlier_events, 0), 2) = 100.00
          AND ROUND(100.0 * (later_avg - earlier_avg)
                    / NULLIF(earlier_avg, 0), 2) = 200.00
    )

    UNION ALL
    -- 5. Exclude other hazards, years outside 2016-2025, and territories.
    SELECT 'Sample filters',
           'Expected 9 qualifying records: 4 AA, 1 BB, 1 CC, 3 DD'
    WHERE (SELECT COUNT(*) FROM sample_floods) <> 9
       OR (SELECT COUNT(*) FROM sample_floods WHERE state = 'AA') <> 4
       OR (SELECT COUNT(*) FROM sample_floods WHERE state = 'DD') <> 3

    UNION ALL
    -- 6. Each year in the comparison should have NOAA flood records.
    SELECT 'Missing NOAA year', y.year_checked::text
    FROM generate_series(2016, 2025) AS y(year_checked)
    WHERE NOT EXISTS (
        SELECT 1 FROM real_floods AS f WHERE f.year = y.year_checked
    )

    UNION ALL
    -- 7. Q01 parses K/M/B damage strings; other non-NULL formats need review.
    SELECT 'Unsupported NOAA damage format',
           COUNT(*)::text || ' records; example: ' || MIN(damage_property)
    FROM real_floods
    WHERE damage_property IS NOT NULL
      AND damage_property !~ '^[0-9]+(\.[0-9]+)?[KMB]$'
    HAVING COUNT(*) > 0

    UNION ALL
    -- 8. An event must have one non-NULL event_id.
    SELECT 'Missing or duplicate NOAA event_id',
           'Missing: ' || COUNT(*) FILTER (WHERE event_id IS NULL)
           || '; duplicates: ' || (COUNT(event_id) - COUNT(DISTINCT event_id))
    FROM real_floods
    HAVING COUNT(*) FILTER (WHERE event_id IS NULL) > 0
        OR COUNT(event_id) > COUNT(DISTINCT event_id)
)

SELECT failed_check, detail
FROM failures
ORDER BY failed_check;
