-- Question: Is there a detectable trend in billion-dollar storm events per decade?
-- Client use: a P&C insurance firm can use this to adjust its pricing for storm insurance in response to trends
-- Row unit:   one decade (1960s through 2020s), including decades with no qualifying events.
-- Excludes:   events whose combined property and crop damage is under $1 billion.
--             Blank or unparseable damage values count as $0.
-- Test:       sql/tests/t03-billion-dollar-events-match.sql
--
-- Reading the result:
--   * Compare events_per_year, not raw counts. The table covers 1965-2025, so the 1960s
--     have 5 years of data and the 2020s have 6.
--   * NOAA recorded only tornado, wind, and hail events before 1996. A rise after that
--     date partly reflects wider event coverage, not only more severe weather.
--   * Damage is in nominal dollars, not adjusted for inflation, so older events are less
--     likely to reach the threshold.
--   * One storm can produce many events, because NOAA records damage by county or zone.
--     billion_dollar_episodes is a less inflated count, although a large storm can still
--     span several episodes. Episode IDs are missing before 1996, so each of those events
--     counts as its own episode.

WITH event_damage AS (
  SELECT
    e.event_id,
    e.episode_id,
    e.year,
    e.year / 10 * 10 AS decade,
    d.total_damage
  FROM comet.storm_details_60yr AS e
  -- Damage is text such as '1.60B', '25.00K', or '0'. Parse both columns the same way.
  CROSS JOIN LATERAL (
    SELECT coalesce(sum(
      substring(v.raw FROM '^[0-9]*\.?[0-9]+')::numeric
      * CASE upper(right(v.raw, 1))
          WHEN 'H' THEN 1e2
          WHEN 'K' THEN 1e3
          WHEN 'M' THEN 1e6
          WHEN 'B' THEN 1e9
          ELSE 1
        END
    ), 0) AS total_damage
    FROM (VALUES (e.damage_property), (e.damage_crops)) AS v(raw)
  ) AS d
),

by_decade AS (
  SELECT
    decade,
    count(DISTINCT year) AS years_covered,
    count(*) FILTER (WHERE total_damage >= 1e9) AS billion_dollar_events,
    count(DISTINCT coalesce(episode_id, -event_id))
      FILTER (WHERE total_damage >= 1e9) AS billion_dollar_episodes,
    coalesce(sum(total_damage) FILTER (WHERE total_damage >= 1e9), 0) AS damage_dollars
  FROM event_damage
  GROUP BY decade
),

rates AS (
  SELECT
    *,
    billion_dollar_events::numeric / years_covered AS events_per_year
  FROM by_decade
)

SELECT
  decade,
  years_covered,
  billion_dollar_events,
  billion_dollar_episodes,
  round(events_per_year, 2) AS events_per_year,
  round(events_per_year - lag(events_per_year) OVER (ORDER BY decade), 2)
    AS change_in_events_per_year,
  round(damage_dollars / 1e9, 2) AS total_damage_billions
FROM rates
ORDER BY decade;
