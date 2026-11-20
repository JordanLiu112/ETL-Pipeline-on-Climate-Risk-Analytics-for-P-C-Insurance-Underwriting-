"""Billion-dollar storm events by decade.

Run: python src/report_q03.py --team comet
"""

from __future__ import annotations

import argparse

from course_db import connect

QUERY = r"""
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
  WHERE (%(start_year)s::integer IS NULL OR e.year >= %(start_year)s)
    AND (%(end_year)s::integer IS NULL OR e.year <= %(end_year)s)
),

by_decade AS (
  SELECT
    decade,
    count(DISTINCT year) AS years_covered,
    count(*) FILTER (WHERE total_damage >= %(min_damage_usd)s) AS billion_dollar_events,
    count(DISTINCT coalesce(episode_id, -event_id))
      FILTER (WHERE total_damage >= %(min_damage_usd)s) AS billion_dollar_episodes,
    coalesce(sum(total_damage) FILTER (WHERE total_damage >= %(min_damage_usd)s), 0) AS damage_dollars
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
ORDER BY decade
LIMIT %(limit)s
"""


def main() -> None:
    parser = argparse.ArgumentParser(description="Billion-dollar storm events by decade")
    parser.add_argument("--team", default="comet")
    parser.add_argument("--start-year", type=int)
    parser.add_argument("--end-year", type=int)
    parser.add_argument("--min-damage-billions", type=int, default=1)
    parser.add_argument("--limit", type=int, default=None)
    args = parser.parse_args()

    if (args.start_year is not None and args.end_year is not None
            and args.start_year > args.end_year):
        parser.error("start year must be before or equal to end year")
    if args.min_damage_billions <= 0:
        parser.error("minimum damage must be positive")
    if args.limit is not None and args.limit <= 0:
        parser.error("limit must be positive")

    params = {
        "start_year": args.start_year,
        "end_year": args.end_year,
        "min_damage_usd": args.min_damage_billions * 1_000_000_000,
        "limit": args.limit,
    }

    with connect(team=args.team) as conn:
        cursor = conn.execute(QUERY, params)
        rows = cursor.fetchall()

    if not rows:
        print("No decades found.")
        return

    print(f"{'Decade':<8} {'Years':>5} {'Events':>8} {'Episodes':>9} "
          f"{'Events/year':>12} {'Change/year':>12} {'Damage ($B)':>13}")
    for decade, years, events, episodes, rate, change, damage in rows:
        change_text = "-" if change is None else str(change)
        print(f"{decade:<8} {years:>5} {events:>8} {episodes:>9} "
              f"{rate:>12} {change_text:>12} {damage:>13}")


if __name__ == "__main__":
    main()
