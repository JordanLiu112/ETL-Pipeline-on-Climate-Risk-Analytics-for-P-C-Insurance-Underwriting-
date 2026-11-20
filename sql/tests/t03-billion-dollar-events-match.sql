-- Test for q03 (q03-billion-dollar-events-by-decade.sql): count billion-dollar events
-- per decade a second, independent way and compare.
-- Passes when it returns zero rows. Any row returned is a decade where the two counts
-- (or the damage totals) disagree.
--
-- by_lateral repeats q03's method: parse property and crop damage together in a lateral
-- subquery. by_unpivot parses each damage column as its own row with a strict pattern
-- (number, then an optional H, K, M, or B), adds them per event, and fills in every
-- decade from 1960 to 2020. A mismatch means q03's parsing, threshold, episode count, or
-- decade grouping has gone wrong, or the raw damage text holds a format q03 misreads.

WITH by_lateral AS (
  SELECT
    decade,
    count(*) FILTER (WHERE total_damage >= 1e9)                        AS events,
    count(DISTINCT coalesce(episode_id, -event_id))
      FILTER (WHERE total_damage >= 1e9)                               AS episodes,
    coalesce(sum(total_damage) FILTER (WHERE total_damage >= 1e9), 0) AS damage
  FROM (
    SELECT e.event_id, e.episode_id, e.year / 10 * 10 AS decade, d.total_damage
    FROM comet.storm_details_60yr AS e
    CROSS JOIN LATERAL (
      SELECT coalesce(sum(
        substring(v.raw FROM '^[0-9]*\.?[0-9]+')::numeric
        * CASE upper(right(v.raw, 1))
            WHEN 'H' THEN 1e2 WHEN 'K' THEN 1e3 WHEN 'M' THEN 1e6 WHEN 'B' THEN 1e9
            ELSE 1
          END
      ), 0) AS total_damage
      FROM (VALUES (e.damage_property), (e.damage_crops)) AS v(raw)
    ) AS d
  ) AS x
  GROUP BY decade
),

damage_values AS (
  SELECT event_id, regexp_match(upper(trim(damage_property)), '^([0-9]*\.?[0-9]+)([HKMB]?)$') AS m
  FROM comet.storm_details_60yr
  UNION ALL
  SELECT event_id, regexp_match(upper(trim(damage_crops)), '^([0-9]*\.?[0-9]+)([HKMB]?)$')
  FROM comet.storm_details_60yr
),
event_totals AS (
  SELECT
    event_id,
    sum(coalesce(m[1]::numeric * CASE m[2] WHEN 'H' THEN 100 WHEN 'K' THEN 1000
                                           WHEN 'M' THEN 1000000 WHEN 'B' THEN 1000000000
                                           ELSE 1 END, 0)) AS total_damage
  FROM damage_values
  GROUP BY event_id
),
billion AS (
  SELECT
    (floor(e.year / 10.0) * 10)::int AS decade,
    CASE WHEN e.episode_id IS NULL THEN 'event ' || e.event_id
         ELSE 'episode ' || e.episode_id END AS episode_key,
    t.total_damage
  FROM comet.storm_details_60yr AS e
  JOIN event_totals AS t USING (event_id)
  WHERE t.total_damage >= 1000000000
),
by_unpivot AS (
  SELECT
    d.decade,
    count(b.decade)                    AS events,
    count(DISTINCT b.episode_key)      AS episodes,
    coalesce(sum(b.total_damage), 0)   AS damage
  FROM generate_series(1960, 2020, 10) AS d(decade)
  LEFT JOIN billion AS b USING (decade)
  GROUP BY d.decade
)

SELECT
  decade,
  l.events   AS events_by_lateral,   u.events   AS events_by_unpivot,
  l.episodes AS episodes_by_lateral, u.episodes AS episodes_by_unpivot,
  l.damage   AS damage_by_lateral,   u.damage   AS damage_by_unpivot
FROM by_lateral AS l
FULL JOIN by_unpivot AS u USING (decade)
WHERE l.events   IS DISTINCT FROM u.events
   OR l.episodes IS DISTINCT FROM u.episodes
   OR round(l.damage, 2) IS DISTINCT FROM round(u.damage, 2);
