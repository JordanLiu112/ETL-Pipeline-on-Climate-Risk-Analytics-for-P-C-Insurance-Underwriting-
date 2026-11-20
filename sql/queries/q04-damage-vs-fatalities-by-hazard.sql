-- q04: deaths against recorded property damage, by NOAA event type
--
-- Question:   Which storm types are systematically under-counted in physical property
--             damage relative to human fatalities?
-- Client use: a P&C insurance company can use this to adjust its pricing for property insurance and casualty insurance
-- Row unit:   one NOAA Storm Events event type, 2021-2025, with at least 10 deaths.
-- Excludes:   events before 2021 or after 2025, so that every event has an ACS
--             population; crop damage (the question is about physical property); and
--             event types with fewer than 10 deaths, whose ratios are too noisy.
-- Needs:      storm_details_10yr, acs_county (src/load_acs.py),
--             nws_zone_county (src/load_nws_zones.py)
-- Test:       sql/tests/t04-q04-hazard-inputs.sql
-- Out of scope: validating NOAA's dollar figures against xView2 (xBD) satellite
--             building-damage labels. The download needs an account and about 50 GB,
--             and covers only 10 U.S. disasters (2011-2018), so we left it out. This
--             query therefore gives strong evidence of under-counting, not proof.
--
-- How to read the result:
--   * fatality_damage_ratio = (share of all deaths) / (share of all property damage).
--     Above 1, the type kills more people than its recorded damage would predict. NULL
--     with many deaths means the type has no recorded damage at all.
--   * A high ratio alone does not prove under-counting: heat, rip currents, and cold
--     kill people without damaging buildings. Under-counting shows up as a high ratio,
--     or a high pct_fatal_events_no_damage, in a type with structural_hazard = TRUE
--     (one that normally damages buildings). The rows are sorted that way.
--   * pct_fatal_events_no_damage: the share of fatal events whose property damage is
--     blank (NOAA made no estimate) or '0'. The two are also counted separately.
--   * Per-capita columns divide by exposed person-years: the ACS population of every
--     county where an event of that type happened, counted once per county per year.
--     Events recorded by NWS zone are placed in counties through nws_zone_county,
--     using the zone file in force on the event's date (the March 2022 file for earlier
--     events). Marine events (NOAA state codes 81-95) have no county;
--     pct_deaths_with_county shows how much of each row the per-capita columns cover.
--   * ACS 5-year estimates are matched by year; 2025 events use the newest release
--     (2020-2024) until the 2021-2025 release comes out in December 2026.
--   * Damage is in nominal dollars.

WITH events AS (
  SELECT
    e.event_id,
    e.event_type,
    e.year,
    e.cz_type,
    -- NOAA's own codes for territories -> Census FIPS (81-95 are bodies of water: no county)
    CASE lpad(trim(e.state_fips), 2, '0')
      WHEN '99' THEN '72' WHEN '98' THEN '66' WHEN '97' THEN '60' WHEN '96' THEN '78'
      ELSE lpad(trim(e.state_fips), 2, '0')
    END                                                                  AS state_fips,
    make_date(e.begin_yearmonth / 100, e.begin_yearmonth % 100, e.begin_day) AS begin_date,
    CASE WHEN trim(e.cz_fips) ~ '^[0-9]+$' THEN trim(e.cz_fips)::int END AS cz_num,
    coalesce(e.deaths_direct, 0) + coalesce(e.deaths_indirect, 0)        AS deaths,
    coalesce(e.injuries_direct, 0) + coalesce(e.injuries_indirect, 0)    AS injuries,
    nullif(trim(e.damage_property), '')                                  AS damage_raw,
    -- Damage is text such as '1.60B', '25.00K', or '0'; parse it as q03 does.
    coalesce(
      substring(trim(e.damage_property) FROM '^[0-9]*\.?[0-9]+')::numeric
      * CASE upper(right(trim(e.damage_property), 1))
          WHEN 'H' THEN 1e2
          WHEN 'K' THEN 1e3
          WHEN 'M' THEN 1e6
          WHEN 'B' THEN 1e9
          ELSE 1
        END,
      0)                                                                 AS property_damage
  FROM comet.storm_details_10yr AS e
  WHERE e.year BETWEEN 2021 AND 2025
),

zone_vintages AS (
  -- Each zone-county file version applies from its date until the next one; the oldest
  -- also applies to everything before it.
  SELECT vintage,
         CASE WHEN vintage = min(vintage) OVER () THEN DATE '1900-01-01' ELSE vintage END AS valid_from,
         coalesce(lead(vintage) OVER (ORDER BY vintage), DATE '9999-12-31')               AS valid_to
  FROM (SELECT DISTINCT vintage FROM comet.nws_zone_county) AS v
),

-- Every county each event touched: county events directly, zone events through the
-- zone-county file. One zone event can touch several counties.
event_counties AS (
  SELECT event_id, year, state_fips || lpad(cz_num::text, 3, '0') AS fips
  FROM events
  WHERE cz_type = 'C' AND cz_num IS NOT NULL
  UNION
  SELECT e.event_id, e.year, z.fips
  FROM events AS e
  JOIN zone_vintages AS v
    ON e.begin_date >= v.valid_from AND e.begin_date < v.valid_to
  JOIN comet.nws_zone_county AS z
    ON z.vintage = v.vintage AND z.state_fips = e.state_fips AND z.zone = e.cz_num
  WHERE e.cz_type = 'Z'
),

acs AS (
  SELECT a.*, max(a.acs_year) OVER () AS newest_year
  FROM comet.acs_county AS a
),

-- Counties with an ACS population, by event
event_counties_acs AS (
  SELECT ec.event_id, ec.year, ec.fips, a.population
  FROM event_counties AS ec
  JOIN acs AS a
    ON a.fips = ec.fips AND a.acs_year = least(ec.year, a.newest_year)
),

-- Exposed person-years: each county counted once per year for each event type
exposure AS (
  SELECT event_type, sum(population)::numeric AS exposed_person_years
  FROM (
    SELECT DISTINCT e.event_type, x.fips, x.year, x.population
    FROM event_counties_acs AS x
    JOIN events AS e USING (event_id)
  ) AS d
  GROUP BY event_type
),

mapped AS (
  SELECT DISTINCT event_id FROM event_counties_acs
),

-- Hazard types that normally damage buildings and other physical property
structural (event_type) AS (
  VALUES
    ('Tornado'), ('Thunderstorm Wind'), ('High Wind'), ('Strong Wind'), ('Hail'),
    ('Flood'), ('Flash Flood'), ('Coastal Flood'), ('Lakeshore Flood'),
    ('Storm Surge/Tide'), ('Hurricane'), ('Hurricane (Typhoon)'), ('Tropical Storm'),
    ('Tropical Depression'), ('Tsunami'), ('Seiche'), ('Wildfire'), ('Debris Flow'),
    ('Ice Storm'), ('Winter Storm'), ('Blizzard'), ('Heavy Snow'), ('Lightning')
),

by_type AS (
  SELECT
    e.event_type,
    count(*)                                                        AS events,
    count(*) FILTER (WHERE e.deaths > 0)                            AS fatal_events,
    sum(e.deaths)                                                   AS deaths,
    sum(e.injuries)                                                 AS injuries,
    sum(e.property_damage)                                          AS property_damage_usd,
    count(*) FILTER (WHERE e.deaths > 0 AND e.damage_raw IS NULL)   AS fatal_events_damage_blank,
    count(*) FILTER (WHERE e.deaths > 0 AND e.damage_raw IS NOT NULL
                       AND e.property_damage = 0)                   AS fatal_events_damage_zero,
    sum(e.deaths) FILTER (WHERE m.event_id IS NOT NULL)             AS deaths_with_county,
    sum(e.property_damage) FILTER (WHERE m.event_id IS NOT NULL)    AS damage_with_county
  FROM events AS e
  LEFT JOIN mapped AS m USING (event_id)
  GROUP BY e.event_type
),

totals AS (
  SELECT sum(deaths) AS all_deaths, sum(property_damage_usd) AS all_damage
  FROM by_type
)

SELECT
  b.event_type,
  (s.event_type IS NOT NULL)                                          AS structural_hazard,
  b.events,
  b.fatal_events,
  b.deaths,
  b.injuries,
  round(b.property_damage_usd / 1e6, 1)                               AS property_damage_musd,
  round(100.0 * b.deaths / t.all_deaths, 2)                           AS pct_of_all_deaths,
  round(100.0 * b.property_damage_usd / t.all_damage, 2)              AS pct_of_all_damage,
  round((b.deaths / t.all_deaths)
        / nullif(b.property_damage_usd / t.all_damage, 0), 2)         AS fatality_damage_ratio,
  round(b.property_damage_usd / nullif(b.deaths, 0) / 1e6, 2)         AS damage_musd_per_death,
  b.fatal_events_damage_blank,
  b.fatal_events_damage_zero,
  round(100.0 * (b.fatal_events_damage_blank + b.fatal_events_damage_zero)
        / nullif(b.fatal_events, 0), 1)                               AS pct_fatal_events_no_damage,
  round(100.0 * b.deaths_with_county / nullif(b.deaths, 0), 1)        AS pct_deaths_with_county,
  round(x.exposed_person_years / 5)                                   AS avg_exposed_population,
  round(1e5 * b.deaths_with_county / nullif(x.exposed_person_years, 0), 3)
                                                                      AS deaths_per_100k_exposed_person_years,
  round(b.damage_with_county / nullif(x.exposed_person_years, 0), 2)  AS damage_usd_per_exposed_person_year
FROM by_type AS b
CROSS JOIN totals AS t
LEFT JOIN exposure AS x USING (event_type)
LEFT JOIN structural AS s USING (event_type)
WHERE b.deaths >= 10
ORDER BY structural_hazard DESC, fatality_damage_ratio DESC NULLS FIRST, b.deaths DESC;
