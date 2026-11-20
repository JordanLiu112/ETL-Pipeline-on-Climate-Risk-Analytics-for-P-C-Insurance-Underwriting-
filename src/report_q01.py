"""Client report: changes in flood property damage, frequency, and severity.

Examples:
    python src/report_q01.py --team comet --limit 10
    python src/report_q01.py --team comet --state "ILLINOIS"

Compares 2016–2020 with 2021–2025 using NOAA Storm Events data.
Dollar amounts are nominal (not inflation-adjusted).
"""

from __future__ import annotations

import argparse

from course_db import connect


QUERY = """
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
      AND (%(state)s::text IS NULL OR state = %(state)s::text)
),
period_comparison AS (
    SELECT
        state,
        COUNT(*) FILTER (WHERE year BETWEEN 2016 AND 2020) AS earlier_events,
        COUNT(*) FILTER (WHERE year BETWEEN 2021 AND 2025) AS later_events,
        SUM(damage_usd) FILTER (WHERE year BETWEEN 2016 AND 2020) AS earlier_damage,
        SUM(damage_usd) FILTER (WHERE year BETWEEN 2021 AND 2025) AS later_damage,
        AVG(damage_usd) FILTER (WHERE year BETWEEN 2016 AND 2020) AS earlier_severity,
        AVG(damage_usd) FILTER (WHERE year BETWEEN 2021 AND 2025) AS later_severity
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
        100.0 * (later_events - earlier_events) / NULLIF(earlier_events, 0), 2
    ) AS frequency_change_pct,
    ROUND(earlier_severity, 2) AS earlier_avg_damage,
    ROUND(later_severity, 2) AS later_avg_damage,
    ROUND(
        100.0 * (later_severity - earlier_severity)
        / NULLIF(earlier_severity, 0), 2
    ) AS severity_change_pct
FROM period_comparison
WHERE earlier_events > 0 AND later_events > 0
ORDER BY damage_increase_millions DESC NULLS LAST, state
LIMIT %(limit)s
"""


def format_number(value) -> str:
    """Show SQL NULL values as N/A and numbers with two decimals."""
    return "N/A" if value is None else f"{value:,.2f}"


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Compare flood property damage, frequency, and severity by state."
    )
    parser.add_argument("--team", default="comet", help="database team (default: comet)")
    parser.add_argument(
        "--state", help='optional full NOAA state name, e.g. "NORTH CAROLINA"'
    )
    parser.add_argument(
        "--limit", type=int, default=10, help="maximum states to display (default: 10)"
    )
    args = parser.parse_args()

    if args.limit < 1:
        parser.error("--limit must be a positive integer")

    params = {
        "state": args.state.strip().upper() if args.state else None,
        "limit": args.limit,
    }

    with connect(team=args.team) as conn:
        rows = conn.execute(QUERY, params).fetchall()

    if not rows:
        print("No matching states with flood events in both periods.")
        return

    print("Flood property damage: 2016–2020 vs. 2021–2025")
    print("Damage amounts are nominal US dollars; frequency counts NOAA event records.")
    for (
        state,
        damage_change,
        earlier_events,
        later_events,
        frequency_change,
        earlier_avg,
        later_avg,
        severity_change,
    ) in rows:
        print(f"\n{state}")
        print(f"  Change in total property damage: ${format_number(damage_change)} million")
        print(
            f"  Flood events: {earlier_events:,} -> {later_events:,} "
            f"({format_number(frequency_change)}%)"
        )
        print(
            f"  Average damage per event: ${format_number(earlier_avg)} -> "
            f"${format_number(later_avg)} ({format_number(severity_change)}%)"
        )


if __name__ == "__main__":
    main()
