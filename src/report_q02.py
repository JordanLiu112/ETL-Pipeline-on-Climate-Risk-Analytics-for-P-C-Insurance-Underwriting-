"""Report: How does exposure to severe weather such as hail vary by season across target regions, and
what does that mean for seasonal pricing?

Before running this, make sure to use src/refresh_ghcn_daily to refresh the daily meteorological data,
then run sql/queries/q02-extreme-weather-variance/02_production_script.sql fully so that this
report program can work off the latest data. 

First command lists all types of severe weather exposure to people and property in each state in a season in a year
You can add arguments to filter for specific states, weather types, seasons, and years. 

    python src/report_q02.py --team comet
    python src/report_q02.py --team comet --state TX --weather hail
    python src/report_q02.py --team comet --start-year 2023 --end-year 2025 --weather hail
    python src/report_q02.py --team comet --year 2024 --season spring --weather hail
"""

from __future__ import annotations

import argparse
from collections import defaultdict

from course_db import connect

VALID_YEARS = range(2021, 2026)

# Allow command line argument for state to accept both full name "Texas" and two-letter abbreviation "TX"
STATE_ABBREV_TO_NAME = {
    "AL": "Alabama", "AK": "Alaska", "AZ": "Arizona", "AR": "Arkansas",
    "CA": "California", "CO": "Colorado", "CT": "Connecticut", "DE": "Delaware",
    "DC": "District of Columbia", "FL": "Florida", "GA": "Georgia", "HI": "Hawaii",
    "ID": "Idaho", "IL": "Illinois", "IN": "Indiana", "IA": "Iowa",
    "KS": "Kansas", "KY": "Kentucky", "LA": "Louisiana", "ME": "Maine",
    "MD": "Maryland", "MA": "Massachusetts", "MI": "Michigan", "MN": "Minnesota",
    "MS": "Mississippi", "MO": "Missouri", "MT": "Montana", "NE": "Nebraska",
    "NV": "Nevada", "NH": "New Hampshire", "NJ": "New Jersey", "NM": "New Mexico",
    "NY": "New York", "NC": "North Carolina", "ND": "North Dakota", "OH": "Ohio",
    "OK": "Oklahoma", "OR": "Oregon", "PA": "Pennsylvania", "RI": "Rhode Island",
    "SC": "South Carolina", "SD": "South Dakota", "TN": "Tennessee", "TX": "Texas",
    "UT": "Utah", "VT": "Vermont", "VA": "Virginia", "WA": "Washington",
    "WV": "West Virginia", "WI": "Wisconsin", "WY": "Wyoming",
}

# Accept "fall", "winter", "autumn" as seasons in command line
SEASON_ALIASES = {
    "winter": "1_Winter",
    "1_winter": "1_Winter",
    "spring": "2_Spring",
    "2_spring": "2_Spring",
    "summer": "3_Summer",
    "3_summer": "3_Summer",
    "fall": "4_Fall",
    "autumn": "4_Fall",
    "4_fall": "4_Fall",
}

WEATHER_CHOICES = ("total", "hail", "thunder", "wind", "rain", "snow")

# Query selects the weather types requested, then filters for states, seasons, and years requested
# Also calculates seasonal severe weather exposure to property relative to the average yearly exposure for a state
QUERY = """
    WITH selected_metrics AS (
        SELECT
            state_name,
            obs_year,
            season,
            total_state_population,
            CASE %(weather)s::text
                WHEN 'hail'    THEN hail_person_days
                WHEN 'thunder' THEN thunder_person_days
                WHEN 'wind'    THEN wind_person_days
                WHEN 'rain'    THEN rain_person_days
                WHEN 'snow'    THEN snow_person_days
                ELSE total_person_days
            END AS person_days,
            CASE %(weather)s::text
                WHEN 'hail'    THEN hail_dollar_days
                WHEN 'thunder' THEN thunder_dollar_days
                WHEN 'wind'    THEN wind_dollar_days
                WHEN 'rain'    THEN rain_dollar_days
                WHEN 'snow'    THEN snow_dollar_days
                ELSE total_dollar_days
            END AS dollar_days
        FROM comet.state_seasonal_weather_exposure
    ),
    scored_exposure AS (
        SELECT
            state_name,
            obs_year,
            season,
            total_state_population,
            person_days,
            dollar_days,
            AVG(dollar_days) OVER (PARTITION BY state_name, obs_year) AS annual_baseline,
            CASE
                WHEN AVG(dollar_days) OVER (PARTITION BY state_name, obs_year) > 0
                THEN dollar_days / AVG(dollar_days) OVER (PARTITION BY state_name, obs_year)
                ELSE 0
            END AS seasonal_risk_index
        FROM selected_metrics
    )
    SELECT
        state_name,
        obs_year,
        season,
        total_state_population,
        person_days,
        dollar_days,
        annual_baseline,
        seasonal_risk_index
    FROM scored_exposure
    WHERE (%(state)s::text IS NULL OR UPPER(state_name) = %(state)s::text)
      AND (%(year)s::int IS NULL OR obs_year = %(year)s::int)
      AND (%(start_year)s::int IS NULL OR obs_year >= %(start_year)s::int)
      AND (%(end_year)s::int IS NULL OR obs_year <= %(end_year)s::int)
      AND (%(season)s::text IS NULL OR season = %(season)s::text)
    ORDER BY state_name, obs_year, season
    LIMIT %(limit)s::bigint
"""


# Converts --state inputs (e.g., "tx" or "Texas") to uppercase "TEXAS"
def normalize_state(value: str | None) -> str | None:
    if not value:
        return None
    cleaned = value.strip().upper()
    if cleaned in STATE_ABBREV_TO_NAME:
        return STATE_ABBREV_TO_NAME[cleaned].upper()
    return cleaned


# Converts --season inputs (e.g. "fall", "autumn") to '4_Fall" for SQL query
def parse_season(value: str) -> str:
    normalized = SEASON_ALIASES.get(value.strip().lower())
    if not normalized:
        raise argparse.ArgumentTypeError(
            f"Invalid season '{value}'. Choose from: winter, spring, summer, fall."
        )
    return normalized


# Calculates seasonal weather exposure to property relative to the annual exposure in a state
def pricing_guidance(risk_index: float, dollar_days: float) -> str:
    if dollar_days <= 0 or risk_index <= 0:
        return "No Exposure (0.00x)"
    pct_delta = (risk_index - 1.0) * 100
    if risk_index >= 1.50:
        return f"High Risk ({pct_delta:+.0f}%)"
    if risk_index >= 1.00:
        return f"Semi-High Risk ({pct_delta:+.0f}%)"
    if risk_index >= 0.70:
        return f"Semi-Low Risk ({pct_delta:+.0f}%)"
    return f"Low Risk ({pct_delta:+.0f}%)"


# Prints column names at the top of the output
def print_table_header(person_col: str, dollar_col: str) -> None:
    p_w = max(len(person_col), 10)
    d_w = max(len(dollar_col), 10)
    header = (
        f"{'state':<14} {'year':>4} {'season':<8} {'population':>10} "
        f"{person_col:>{p_w}} {dollar_col:>{d_w}} {'risk_idx':>8} {'risk_tier'}"
    )
    print(header)
    print("-" * len(header))


# Summarize seasonal severe weather exposure risk across returned rows, weighted by state population
def print_seasonal_summary(rows: list[tuple], weather: str) -> None:
    by_season: dict[str, list[tuple]] = defaultdict(list)
    for row in rows:
        by_season[row[2]].append(row)

    print("\n" + "=" * 98)
    print(f"SUMMARY — Pop-Weighted (Hazard: {weather.upper()})")
    print("=" * 98)
    print(
        f"{'season':<10}  {'rows':>5}  {'wtd_person_days':>16}  "
        f"{'wtd_dollar_days':>16}  {'risk_idx':>8}  {'risk_tier'}"
    )
    print("-" * 98)

    for season in sorted(by_season.keys()):
        group = by_season[season]
        n = len(group)
        total_pop = sum(float(r[3] or 0) for r in group)

        if total_pop > 0:
            w_person = sum(float(r[4] or 0) * float(r[3] or 0) for r in group) / total_pop
            w_dollar = sum(float(r[5] or 0) * float(r[3] or 0) for r in group) / total_pop
            w_baseline = sum(float(r[6] or 0) * float(r[3] or 0) for r in group) / total_pop
        else:
            w_person = sum(float(r[4] or 0) for r in group) / n
            w_dollar = sum(float(r[5] or 0) for r in group) / n
            w_baseline = sum(float(r[6] or 0) for r in group) / n

        risk_idx = (w_dollar / w_baseline) if w_baseline > 0 else 0.0
        tier = pricing_guidance(risk_idx, w_dollar)
        print(
            f"{season:<10}  {n:>5}  {w_person:>16.4f}  "
            f"{w_dollar:>16.4f}  {risk_idx:>7.2f}x  {tier}"
        )


# Parse command-line arguments, execute query, print results
def main() -> None:
    parser = argparse.ArgumentParser(
        description="Seasonal severe weather exposure and pricing implications by state."
    )
    parser.add_argument("--team", help="your team, e.g. comet")
    parser.add_argument("--state", help="state code or name, e.g. TX or Texas (default: all)")
    parser.add_argument(
        "--year",
        type=int,
        choices=VALID_YEARS,
        help="single observation year, 2021-2025 (default: all)",
    )
    parser.add_argument(
        "--start-year",
        type=int,
        choices=VALID_YEARS,
        help="first observation year (inclusive), 2021-2025",
    )
    parser.add_argument(
        "--end-year",
        type=int,
        choices=VALID_YEARS,
        help="last observation year (inclusive), 2021-2025",
    )
    parser.add_argument(
        "--season",
        type=parse_season,
        help="season: winter, spring, summer, fall (default: all)",
    )
    parser.add_argument(
        "--weather",
        default="total",
        choices=WEATHER_CHOICES,
        type=str.lower,
        help="hazard metric: total, hail, thunder, wind, rain, snow (default: total)",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=None,
        help="max rows to show (default: all rows)",
    )
    args = parser.parse_args()

    # Guard against conflicting year flags or inverted year ranges
    if args.year is not None and (args.start_year is not None or args.end_year is not None):
        parser.error("--year cannot be combined with --start-year or --end-year.")

    if (
        args.start_year is not None
        and args.end_year is not None
        and args.start_year > args.end_year
    ):
        parser.error("--start-year must be less than or equal to --end-year.")

    # Sanitize query parameters
    params = {
        "state": normalize_state(args.state),
        "year": args.year,
        "start_year": args.start_year,
        "end_year": args.end_year,
        "season": args.season,
        "weather": args.weather,
        "limit": args.limit,
    }

    with connect(team=args.team) as conn:
        rows = conn.execute(QUERY, params).fetchall()

    if not rows:
        print("No records matched.")
        return

    # Print the state-by-season table and repeat headers every 25 rows
    person_col = f"{args.weather}_person_days"
    dollar_col = f"{args.weather}_dollar_days"
    p_w = max(len(person_col), 10)
    d_w = max(len(dollar_col), 10)

    print_table_header(person_col, dollar_col)

    for i, (
        state_name,
        obs_year,
        season,
        population,
        person_days,
        dollar_days,
        _annual_baseline,
        risk_index,
    ) in enumerate(rows):
        if i > 0 and i % 25 == 0:
            print()
            print_table_header(person_col, dollar_col)

        p_days = float(person_days or 0)
        d_days = float(dollar_days or 0)
        r_idx = float(risk_index or 0)
        tier = pricing_guidance(r_idx, d_days)
        print(
            f"{state_name:<14.14} {obs_year:>4} {season:<8} {population:>10,} "
            f"{p_days:>{p_w}.4f} {d_days:>{d_w}.4f} {r_idx:>7.2f}x {tier}"
        )

    # Print the population-weighted seasonal summary at the bottom
    print_seasonal_summary(rows, args.weather)


if __name__ == "__main__":
    main()