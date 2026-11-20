-- Test for q04 (q04-damage-vs-fatalities-by-hazard.sql): checks the inputs the
-- query depends on. Passes when it returns zero rows; each row returned names a failed
-- check and what was found.

WITH ev AS (
  SELECT *,
         CASE lpad(trim(state_fips), 2, '0')        -- NOAA territory codes -> Census FIPS
           WHEN '99' THEN '72' WHEN '98' THEN '66' WHEN '97' THEN '60' WHEN '96' THEN '78'
           ELSE lpad(trim(state_fips), 2, '0')
         END                                                                AS st,
         trim(state_fips)::int BETWEEN 81 AND 95                            AS is_water,
         make_date(begin_yearmonth / 100, begin_yearmonth % 100, begin_day) AS begin_date,
         CASE WHEN trim(cz_fips) ~ '^[0-9]+$' THEN trim(cz_fips)::int END   AS cz_num,
         coalesce(deaths_direct, 0) + coalesce(deaths_indirect, 0)          AS deaths
  FROM comet.storm_details_10yr
  WHERE year BETWEEN 2021 AND 2025
),
acs_newest AS (SELECT max(acs_year) AS y FROM comet.acs_county),
zone_vintages AS (
  SELECT vintage,
         CASE WHEN vintage = min(vintage) OVER () THEN DATE '1900-01-01' ELSE vintage END AS valid_from,
         coalesce(lead(vintage) OVER (ORDER BY vintage), DATE '9999-12-31')               AS valid_to
  FROM (SELECT DISTINCT vintage FROM comet.nws_zone_county) AS v
)

-- 1. Every damage value the query parses must look like '25.00K', '1.6B', or '0'.
--    Anything else would be read as a wrong number or as 0.
SELECT 'unparseable damage_property' AS failed_check,
       count(*) || ' events, e.g. ' || min(damage_property) AS detail
FROM ev
WHERE nullif(trim(damage_property), '') IS NOT NULL
  AND trim(damage_property) !~ '^[0-9]*\.?[0-9]+[HhKkMmBb]?$'
HAVING count(*) > 0

UNION ALL
-- 2. ACS must have every county for 2021 through its newest year.
SELECT 'ACS year missing or incomplete', y::text || ': ' || coalesce(n, 0) || ' counties'
FROM generate_series(2021, (SELECT y FROM acs_newest)) AS y
LEFT JOIN (SELECT acs_year, count(*) AS n FROM comet.acs_county GROUP BY acs_year) a
  ON a.acs_year = y
WHERE coalesce(n, 0) < 3000

UNION ALL
-- 3. At least 95% of deaths in land zone events must map to a county through
--    nws_zone_county, using the zone file in force on the event's date. Events over
--    water (NOAA state codes 81-95) have no county and are left out.
SELECT 'zone events not mapped to counties',
       round(100.0 * sum(deaths) FILTER (WHERE NOT mapped) / nullif(sum(deaths), 0), 1)
         || '% of land zone-event deaths unmapped'
FROM (
  SELECT e.deaths, EXISTS (
           SELECT 1
           FROM zone_vintages v
           JOIN comet.nws_zone_county z ON z.vintage = v.vintage
           WHERE e.begin_date >= v.valid_from AND e.begin_date < v.valid_to
             AND z.state_fips = e.st AND z.zone = e.cz_num) AS mapped
  FROM ev e WHERE e.cz_type = 'Z' AND NOT e.is_water
) AS z
HAVING sum(deaths) FILTER (WHERE NOT mapped) > 0.05 * nullif(sum(deaths), 0)

UNION ALL
-- 4. At least 98% of county events must find their county in ACS.
SELECT 'county events with no ACS county',
       round(100.0 * count(*) FILTER (WHERE a.fips IS NULL) / count(*), 1) || '% of county events'
FROM ev e
CROSS JOIN acs_newest
LEFT JOIN comet.acs_county a
  ON a.fips = e.st || lpad(e.cz_num::text, 3, '0') AND a.acs_year = least(e.year, acs_newest.y)
WHERE e.cz_type = 'C'
HAVING count(*) FILTER (WHERE a.fips IS NULL) > 0.02 * count(*)

UNION ALL
-- 5. Direct deaths in the details table must agree with the fatalities table for at
--    least 98% of fatal events (a second, independent count of the same deaths).
SELECT 'deaths disagree with storm_fatalities_10yr',
       count(*) FILTER (WHERE e.deaths_direct IS DISTINCT FROM coalesce(f.n, 0))
         || ' of ' || count(*) || ' fatal events'
FROM ev e
LEFT JOIN (SELECT event_id, count(*) AS n FROM comet.storm_fatalities_10yr
           WHERE fatality_type = 'D' GROUP BY event_id) f USING (event_id)
WHERE e.deaths_direct > 0
HAVING count(*) FILTER (WHERE e.deaths_direct IS DISTINCT FROM coalesce(f.n, 0)) > 0.02 * count(*);
