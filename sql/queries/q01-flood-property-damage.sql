-- Question:   Which states saw the biggest rise in flood property damage, and is that rise driven by how
--             often floods happen or how bad they are?
-- Client use: A P&C insurance firm can use this to adjust flood risk pricing while distinguishing between the general flood risk and one-off catastrophic events
-- Row unit:   Main state report (REPORT_Q01_STATES): one U.S. state
--             Episode concentration report (REPORT_Q01_EPISODES): one storm episode
-- Excludes:   * Events outside 2016–2025.
--             * U.S. territories and D.C. (Puerto Rico, Guam, American Samoa, Virgin Islands, District of Columbia).
--             * State report excludes non-flood events (restricted to 'Flood' and 'Flash Flood').
--             * Episode report excludes events outside Flood, Flash Flood, Hurricane (Typhoon), Tropical Storm, and Storm Surge/Tide.
--             * Blank or unparseable damage values count as $0 in totals, though zero-damage records are retained in event counts and average severity
-- Test:       sql\tests\t01-q01-flood-property-damage.sql
--
-- Reading the result:
--   * Compare adjusted_increase_millions (2025 CPI-adjusted dollars) alongside nominal figures, as inflation accounts for part of the raw dollar growth.
--   * Check the sensitivity output before assuming a permanent trend: removing the single most expensive year in each 5-year window reverses the upward trend for states like North Carolina, New York, and New Mexico.
--   * High damage increases do not always mean more frequent storms—for example, Illinois saw fewer flood events in 2021–2025, but higher average severity per event drove a ~$988M increase.
--   * One large weather system can span multiple counties and states. Use REPORT_Q01_EPISODES (grouped by episode_id) to see how much total damage is concentrated in single catastrophic events rather than widespread baseline increases.
--   * Roughly 63% to 75% of flood records report $0 property damage (rising over time), which pulls down avg_damage_per_event metrics.

select * from comet.storm_details_10yr
/*
711,827 events total in storm details of the last 10 yrs
*/



-- Different types of storm events and their counts
SELECT event_type, COUNT(*) AS event_count
FROM comet.storm_details_10yr
GROUP BY event_type
/*
Flood has 30,810 records and Flash Flood has 45,915 records. Is there anything else we should consider?
*/

-- How many events are recorded each year
SELECT
    year,
    COUNT(*) AS event_count
FROM comet.storm_details_10yr
GROUP BY year
ORDER BY year


-- property damage record
SELECT
    damage_property,
    COUNT(*) AS event_count
FROM comet.storm_details_10yr
WHERE event_type IN ('Flood', 'Flash Flood')
GROUP BY damage_property
ORDER BY event_count DESC
LIMIT 30;
/*
54,759 records have no property damage recorded,that's approximately 71.4% of all 76,725 records.
We kept zero-damage records in our event-frequency counts and in our average damage per event calculations.
*/


--chat checks
-- whether event ids are unique 
SELECT
    COUNT(*) AS total_records,
    COUNT(DISTINCT event_id) AS unique_events,
    COUNT(DISTINCT episode_id) AS unique_episodes,
    COUNT(*) FILTER (
        WHERE event_id IS NULL
    ) AS missing_event_ids
FROM comet.storm_details_10yr
WHERE event_type IN ('Flood', 'Flash Flood');

-- whether any individual events are duplicated
SELECT
    event_id,
    COUNT(*) AS occurrences,
    COUNT(DISTINCT state) AS states,
    COUNT(DISTINCT episode_id) AS episodes
FROM comet.storm_details_10yr
WHERE event_type IN ('Flood', 'Flash Flood')
GROUP BY event_id
HAVING COUNT(*) > 1
ORDER BY occurrences DESC
LIMIT 20;
/*
no duplicate event ids found
*/

-- how many events belong to each episode
SELECT
    state,
    year,
    episode_id,
    COUNT(*) AS event_records,
    COUNT(DISTINCT event_id) AS unique_events
FROM comet.storm_details_10yr
WHERE event_type IN ('Flood', 'Flash Flood')
  AND episode_id IS NOT NULL
GROUP BY state, year, episode_id
HAVING COUNT(*) > 1
ORDER BY event_records DESC
LIMIT 20;
/*
18,697 unique episodes
A single larger weather episode can generate multiple event records in different places
*/


-- examine damage reporting by year
SELECT
    year,
    COUNT(*) AS total_events,

    COUNT(*) FILTER (
        WHERE damage_property = '0.00K'
    ) AS zero_damage_events,

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE damage_property = '0.00K'
        ) / COUNT(*), 2
    ) AS zero_damage_pct

FROM comet.storm_details_10yr
WHERE event_type IN ('Flood', 'Flash Flood')
GROUP BY year
ORDER BY year;
/*
results showed the zero-damage percentage increasing from approximately 63.4% in 2015 to 75.0% in 2025.
A state could have more reported floods but a higher proportion of zero-damage reports, producing a lower average financial loss per event.
*/

-- convert damage_property to numeric dollars for analysis
WITH flood_data AS (
    SELECT
        state,
        year,
        event_id,
        LEFT(damage_property, LENGTH(damage_property) - 1)::NUMERIC *
            CASE RIGHT(damage_property, 1)
                WHEN 'K' THEN 1000
                WHEN 'M' THEN 1000000
                WHEN 'B' THEN 1000000000
            END AS damage_usd
    FROM comet.storm_details_10yr
    WHERE event_type IN ('Flood', 'Flash Flood')
      AND year BETWEEN 2016 AND 2025
)
SELECT
    state,
    year,
    COUNT(*) AS flood_events,
    ROUND(SUM(damage_usd) / 1000000, 2) AS total_damage_millions,
    ROUND(AVG(damage_usd), 2) AS avg_damage_per_event,
    COUNT(*) FILTER (
        WHERE damage_usd > 0
    ) AS damaging_events
FROM flood_data
GROUP BY state, year
ORDER BY state, year;
/*
The values fluctuated dramatically from year to year. This was our first clear sign that having more reported floods doesn't necessarily mean having more financial damage.
*/


-- most damaging individual flood records
WITH flood_data AS (
    SELECT
        event_id,
        episode_id,
        state,
        year,
        event_type,
        damage_property,
        LEFT(
            damage_property,
            LENGTH(damage_property) - 1
        )::NUMERIC *
        CASE RIGHT(damage_property, 1)
            WHEN 'K' THEN 1000
            WHEN 'M' THEN 1000000
            WHEN 'B' THEN 1000000000
        END AS damage_usd
    FROM comet.storm_details_10yr
    WHERE event_type IN ('Flood', 'Flash Flood')
      AND year BETWEEN 2016 AND 2025
)
SELECT
    event_id,
    episode_id,
    state,
    year,
    event_type,
    damage_property,
    ROUND(damage_usd / 1000000, 2) AS damage_millions
FROM flood_data
ORDER BY damage_usd DESC
LIMIT 20;
/*
Some individual records reported billions of dollars in damage. The most expensive records included events in Texas in 2017 and Louisiana in 2016.
*/



-- five year comparison
WITH flood_data AS (
    SELECT
        state,
        year,
        LEFT(damage_property, LENGTH(damage_property) - 1)::NUMERIC *
            CASE RIGHT(damage_property, 1)
                WHEN 'K' THEN 1000
                WHEN 'M' THEN 1000000
                WHEN 'B' THEN 1000000000
            END AS damage_usd
    FROM comet.storm_details_10yr
    WHERE event_type IN ('Flood', 'Flash Flood')
      AND year BETWEEN 2016 AND 2025
      AND state NOT IN (
          'PUERTO RICO', 'GUAM', 'AMERICAN SAMOA',
          'VIRGIN ISLANDS', 'DISTRICT OF COLUMBIA'
      )
),
period_totals AS (
    SELECT
        state,
        SUM(damage_usd) FILTER (
            WHERE year BETWEEN 2016 AND 2020
        ) AS earlier_damage,
        SUM(damage_usd) FILTER (
            WHERE year BETWEEN 2021 AND 2025
        ) AS later_damage
    FROM flood_data
    GROUP BY state
)
SELECT
    state,
    ROUND(COALESCE(earlier_damage, 0) / 1000000, 2)
        AS damage_2016_2020_millions,
    ROUND(COALESCE(later_damage, 0) / 1000000, 2)
        AS damage_2021_2025_millions,
    ROUND(
        (COALESCE(later_damage, 0) -
         COALESCE(earlier_damage, 0)) / 1000000, 2
    ) AS damage_increase_millions
FROM period_totals
ORDER BY damage_increase_millions DESC
LIMIT 10;
/*
Which states saw the biggest rise.
North Carolina, Illinois, Florida, New Mexico, and New York had the largest nominal dollar increases.
Aggregating several years helps us compare two broader periods without relying on just two endpoints
*/



-- Annual changes
WITH flood_data AS (
    SELECT
        state,
        year,
        LEFT(damage_property, LENGTH(damage_property) - 1)::NUMERIC *
            CASE RIGHT(damage_property, 1)
                WHEN 'K' THEN 1000
                WHEN 'M' THEN 1000000
                WHEN 'B' THEN 1000000000
            END AS damage_usd
    FROM comet.storm_details_10yr
    WHERE event_type IN ('Flood', 'Flash Flood')
      AND year BETWEEN 2016 AND 2025
),
annual AS (
    SELECT
        state,
        year,
        COUNT(*) AS flood_events,
        SUM(damage_usd) AS total_damage_usd
    FROM flood_data
    GROUP BY state, year
),
yearly_changes AS (
    SELECT
        *,
        LAG(year) OVER (
            PARTITION BY state ORDER BY year
        ) AS previous_year,
        LAG(total_damage_usd) OVER (
            PARTITION BY state ORDER BY year
        ) AS previous_damage
    FROM annual
)
SELECT
    state,
    year,
    flood_events,
    ROUND(total_damage_usd / 1000000, 2)
        AS damage_millions,
    ROUND(total_damage_usd / flood_events, 2)
        AS avg_damage_per_event,
    CASE
        WHEN previous_year = year - 1
        THEN ROUND(
            (total_damage_usd - previous_damage) / 1000000, 2
        )
    END AS yoy_change_millions
FROM yearly_changes
ORDER BY year;


-- different geographic impacts associated with same larger storm event (episode)
SELECT
    event_id,
    episode_id,
    state,
    cz_name,
    cz_type,
    damage_property,
    LEFT(event_narrative, 300) AS event_description
FROM comet.storm_details_10yr
WHERE episode_id = 119753
  AND state = 'TEXAS'
  AND damage_property LIKE '%B'
ORDER BY event_id;
/*
Did damage increase consistently, or were the differences driven by a few unusually expensive years?
There was no simple, consistently rising pattern across our five leading states.
North Carolina's 2024 loss was exceptionally large. Florida had a major spike in 2022. New York's 2021 loss was unusually high. Illinois had two very costly recent years, in 2023 and 2025.
*/



-- Annual flood damage and episode concentration
WITH flood_data AS (
    SELECT
        state,
        year,
        event_id,
        episode_id,
        LEFT(damage_property, LENGTH(damage_property) - 1)::NUMERIC *
            CASE RIGHT(damage_property, 1)
                WHEN 'K' THEN 1000
                WHEN 'M' THEN 1000000
                WHEN 'B' THEN 1000000000
            END AS damage_usd
    FROM comet.storm_details_10yr
    WHERE event_type IN ('Flood', 'Flash Flood')
      AND year BETWEEN 2016 AND 2025
),

annual_totals AS (
    SELECT
        state,
        year,
        COUNT(*) AS flood_events,
        COUNT(DISTINCT episode_id) AS flood_episodes,
        SUM(damage_usd) AS total_damage_usd
    FROM flood_data
    GROUP BY state, year
),

episode_totals AS (
    SELECT
        state,
        year,
        episode_id,
        SUM(damage_usd) AS episode_damage_usd
    FROM flood_data
    GROUP BY state, year, episode_id
),

largest_episode AS (
    SELECT
        state,
        year,
        MAX(episode_damage_usd) AS largest_damage_usd
    FROM episode_totals
    GROUP BY state, year
)

SELECT
    a.state,
    a.year,
    a.flood_events,
    a.flood_episodes,
    ROUND(a.total_damage_usd / 1000000, 2)
        AS total_damage_millions,
    ROUND(a.total_damage_usd / a.flood_events, 2)
        AS avg_damage_per_event,
    ROUND(l.largest_damage_usd / 1000000, 2)
        AS largest_episode_millions,
    ROUND(
        100.0 * l.largest_damage_usd /
        NULLIF(a.total_damage_usd, 0), 2
    ) AS largest_episode_pct
FROM annual_totals a
JOIN largest_episode l
    ON a.state = l.state
    AND a.year = l.year
WHERE a.state IN (
    'NORTH CAROLINA',
    'ILLINOIS',
    'FLORIDA',
    'NEW MEXICO',
    'NEW YORK'
)
ORDER BY a.state, a.year;
/*
four CTEs: flood_data, annual_totals, episode_totals, largest_episode
largest episode share = largest episode damage / total damage for that year
Florida 2022, New Mexico 2024, New York 2021, Illinois 2023, NC 2024
catastrophic episodes could be an important explanation for unusually high average financial damage.
*/

-- frequency vs severity
-- REPORT_Q01_STATES_START
WITH flood_data AS (
    SELECT
        state,
        year,
        LEFT(damage_property, LENGTH(damage_property) - 1)::NUMERIC *
            CASE RIGHT(damage_property, 1)
                WHEN 'K' THEN 1000
                WHEN 'M' THEN 1000000
                WHEN 'B' THEN 1000000000
            END AS damage_usd
    FROM comet.storm_details_10yr
    WHERE event_type IN ('Flood', 'Flash Flood')
      AND year BETWEEN 2016 AND 2025
      AND state NOT IN (
          'PUERTO RICO', 'GUAM', 'AMERICAN SAMOA',
          'VIRGIN ISLANDS', 'DISTRICT OF COLUMBIA'
      )
),

period_comparison AS (
    SELECT
        state,

        COUNT(*) FILTER (
            WHERE year BETWEEN 2016 AND 2020
        ) AS earlier_events,

        COUNT(*) FILTER (
            WHERE year BETWEEN 2021 AND 2025
        ) AS later_events,

        SUM(damage_usd) FILTER (
            WHERE year BETWEEN 2016 AND 2020
        ) AS earlier_damage,

        SUM(damage_usd) FILTER (
            WHERE year BETWEEN 2021 AND 2025
        ) AS later_damage,

        AVG(damage_usd) FILTER (
            WHERE year BETWEEN 2016 AND 2020
        ) AS earlier_severity,

        AVG(damage_usd) FILTER (
            WHERE year BETWEEN 2021 AND 2025
        ) AS later_severity

    FROM flood_data
    GROUP BY state
)

SELECT
    state,

    ROUND((later_damage - earlier_damage) / 1000000, 2)
        AS damage_increase_millions,

    earlier_events,
    later_events,

    ROUND(
        100.0 * (later_events - earlier_events)
        / NULLIF(earlier_events, 0), 2
    ) AS frequency_change_pct,

    ROUND(earlier_severity, 2) AS earlier_avg_damage,
    ROUND(later_severity, 2) AS later_avg_damage,

    ROUND(
        100.0 * (later_severity - earlier_severity)
        / NULLIF(earlier_severity, 0), 2
    ) AS severity_change_pct

FROM period_comparison
ORDER BY damage_increase_millions DESC
LIMIT 10;
-- REPORT_Q01_STATES_END
/*
total damage = event frequency * average financial severity (average damage per event)
ex: 
Illinois reported 536 fewer flood events in the later period.
Despite that, its total reported damage increased by approximately $988 million.
its average financial damage per event increased from about $80,000 to $1.42 million.
the financial-loss increase in Illinois was not driven by an increase in reported event frequency.
*/

-- inflation adjustment
-- Compare flood property damage adjusted to 2025 dollars

WITH cpi (year, cpi_value) AS (
    VALUES
        (2016, 240.007),
        (2017, 245.120),
        (2018, 251.107),
        (2019, 255.657),
        (2020, 258.811),
        (2021, 270.970),
        (2022, 292.655),
        (2023, 304.702),
        (2024, 313.689),
        (2025, 321.943)
),

flood_data AS (
    SELECT
        d.state,
        d.year,
        LEFT(d.damage_property, LENGTH(d.damage_property) - 1)::NUMERIC *
            CASE RIGHT(d.damage_property, 1)
                WHEN 'K' THEN 1000
                WHEN 'M' THEN 1000000
                WHEN 'B' THEN 1000000000
            END AS damage_usd,
        c.cpi_value
    FROM comet.storm_details_10yr d
    JOIN cpi c ON d.year = c.year
    WHERE d.event_type IN ('Flood', 'Flash Flood')
      AND d.year BETWEEN 2016 AND 2025
      AND d.state NOT IN (
          'PUERTO RICO', 'GUAM', 'AMERICAN SAMOA',
          'VIRGIN ISLANDS', 'DISTRICT OF COLUMBIA'
      )
),

adjusted_data AS (
    SELECT
        state,
        year,
        damage_usd,
        damage_usd * 321.943 / cpi_value AS adjusted_damage
    FROM flood_data
),

period_totals AS (
    SELECT
        state,
        SUM(damage_usd) FILTER (
            WHERE year BETWEEN 2016 AND 2020
        ) AS earlier_nominal,
        SUM(damage_usd) FILTER (
            WHERE year BETWEEN 2021 AND 2025
        ) AS later_nominal,
        SUM(adjusted_damage) FILTER (
            WHERE year BETWEEN 2016 AND 2020
        ) AS earlier_adjusted,
        SUM(adjusted_damage) FILTER (
            WHERE year BETWEEN 2021 AND 2025
        ) AS later_adjusted
    FROM adjusted_data
    GROUP BY state
)

SELECT
    state,
    ROUND((later_nominal - earlier_nominal) / 1000000, 2)
        AS nominal_increase_millions,
    ROUND(earlier_adjusted / 1000000, 2)
        AS earlier_adjusted_millions,
    ROUND(later_adjusted / 1000000, 2)
        AS later_adjusted_millions,
    ROUND((later_adjusted - earlier_adjusted) / 1000000, 2)
        AS adjusted_increase_millions
FROM period_totals
ORDER BY adjusted_increase_millions DESC
LIMIT 10;
/*
the same five states still have the largest increases in reported flood property damage, even after accounting for inflation.
*/


-- sensitivity check
WITH cpi (year, cpi_value) AS (
    VALUES
        (2016, 240.007),
        (2017, 245.120),
        (2018, 251.107),
        (2019, 255.657),
        (2020, 258.811),
        (2021, 270.970),
        (2022, 292.655),
        (2023, 304.702),
        (2024, 313.689),
        (2025, 321.943)
),

annual_damage AS (
    SELECT
        d.state,
        d.year,
        CASE
            WHEN d.year <= 2020 THEN 'earlier'
            ELSE 'later'
        END AS period,
        SUM(
            LEFT(d.damage_property,
                 LENGTH(d.damage_property) - 1)::NUMERIC
            *
            CASE RIGHT(d.damage_property, 1)
                WHEN 'K' THEN 1000
                WHEN 'M' THEN 1000000
                WHEN 'B' THEN 1000000000
            END
            * 321.943 / c.cpi_value
        ) AS adjusted_damage
    FROM comet.storm_details_10yr d
    JOIN cpi c ON d.year = c.year
    WHERE d.event_type IN ('Flood', 'Flash Flood')
      AND d.state IN (
          'NORTH CAROLINA', 'ILLINOIS', 'FLORIDA',
          'NEW YORK', 'NEW MEXICO'
      )
    GROUP BY d.state, d.year
),

ranked_years AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY state, period
            ORDER BY adjusted_damage DESC
        ) AS damage_rank
    FROM annual_damage
)

SELECT
    state,
    MAX(year) FILTER (
        WHERE period = 'earlier' AND damage_rank = 1
    ) AS excluded_earlier_year,
    MAX(year) FILTER (
        WHERE period = 'later' AND damage_rank = 1
    ) AS excluded_later_year,
    ROUND(
        SUM(adjusted_damage) FILTER (
            WHERE period = 'later' AND damage_rank > 1
        ) / 1000000, 2
    ) AS later_damage_millions,
    ROUND(
        SUM(adjusted_damage) FILTER (
            WHERE period = 'earlier' AND damage_rank > 1
        ) / 1000000, 2
    ) AS earlier_damage_millions,
    ROUND(
        (
            SUM(adjusted_damage) FILTER (
                WHERE period = 'later' AND damage_rank > 1
            )
            -
            SUM(adjusted_damage) FILTER (
                WHERE period = 'earlier' AND damage_rank > 1
            )
        ) / 1000000, 2
    ) AS adjusted_increase_millions
FROM ranked_years
GROUP BY state
ORDER BY adjusted_increase_millions DESC;
/*
Would our conclusions change substantially if we excluded exceptionally expensive years?
We removed the most expensive year from each five-year period, leaving four years in each period for comparison. All figures are adjusted to 2025 dollars. 
North Carolina ranked first in our original analysis, but after excluding 2016 and 2024, its adjusted damage actually decreased by $24.01 million.
New Mexico and New York show similar patterns.
Illinois and Florida are different, but still deserve caution.
*/

-- REPORT_Q01_EPISODES_START
-- Concentration of 2016–2025 NOAA flood and hurricane-related property damage.
-- Each returned row is one NOAA episode ID across states and event types.
-- If episode_id is missing, the event is kept as its own one-event group.
-- This is a separate scope from the flood-only state comparison above.
WITH selected_events AS (
    SELECT
        d.event_id,
        d.episode_id,
        d.state,
        d.year,
        d.event_type,
        CASE
            WHEN BTRIM(d.damage_property) ~ '^[0-9]+(\.[0-9]+)?[KMB]$'
            THEN
                LEFT(BTRIM(d.damage_property),
                     LENGTH(BTRIM(d.damage_property)) - 1)::NUMERIC
                * CASE RIGHT(BTRIM(d.damage_property), 1)
                    WHEN 'K' THEN 1000
                    WHEN 'M' THEN 1000000
                    WHEN 'B' THEN 1000000000
                  END
            WHEN BTRIM(d.damage_property) ~ '^[0-9]+(\.[0-9]+)?$'
            THEN BTRIM(d.damage_property)::NUMERIC
            ELSE NULL
        END AS damage_usd
    FROM comet.storm_details_10yr AS d
    WHERE d.year BETWEEN 2016 AND 2025
      AND d.event_type IN (
          'Flood', 'Flash Flood',
          'Hurricane (Typhoon)', 'Tropical Storm', 'Storm Surge/Tide'
      )
      AND d.state NOT IN (
          'PUERTO RICO', 'GUAM', 'AMERICAN SAMOA',
          'VIRGIN ISLANDS', 'DISTRICT OF COLUMBIA'
      )
)
SELECT
    COALESCE('EP-' || episode_id::TEXT,
             'EVENT-' || event_id::TEXT) AS episode_key,
    MIN(year) AS first_year,
    MAX(year) AS last_year,
    COUNT(*) AS event_records,
    COUNT(DISTINCT state) AS state_count,
    STRING_AGG(DISTINCT state, ', ' ORDER BY state) AS states,
    BOOL_OR(event_type IN (
        'Hurricane (Typhoon)', 'Tropical Storm', 'Storm Surge/Tide'
    )) AS has_tropical_record,
    COUNT(*) FILTER (WHERE damage_usd IS NULL) AS
        events_without_damage_estimate,
    COALESCE(SUM(damage_usd), 0) AS damage_usd
FROM selected_events
GROUP BY COALESCE('EP-' || episode_id::TEXT,
                  'EVENT-' || event_id::TEXT)
ORDER BY damage_usd DESC, episode_key;
-- REPORT_Q01_EPISODES_END
