"""Generate Markdown tables of schema size, row counts, newest dates, and sample rows."""

from __future__ import annotations

from pathlib import Path
import pandas as pd

from course_db import connect

QUERIES = {
    "Schema Size vs. 8 GB Budget": """
        SELECT
            pg_size_pretty(sum(pg_total_relation_size(c.oid))) AS total_schema_size,
            round(sum(pg_total_relation_size(c.oid)) / (1024.0 * 1024.0), 1) AS size_mb,
            round(100.0 * sum(pg_total_relation_size(c.oid)) / (8.0 * 1024 * 1024 * 1024), 1) AS pct_of_8gb_budget
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'comet'
          AND c.relkind IN ('r', 'p')
    """,
    "Table Row Counts, Newest Dates & Sizes": """
        SELECT 'stations' AS table_name, count(*) AS row_count,
               NULL::text AS newest_loaded,
               pg_size_pretty(pg_total_relation_size('comet.stations')) AS table_size
        FROM stations
        UNION ALL
        SELECT 'ghcn_inventory', count(*), max(last_year)::text,
               pg_size_pretty(pg_total_relation_size('comet.ghcn_inventory'))
        FROM ghcn_inventory
        UNION ALL
        SELECT 'ghcn_daily_wide', count(*), max(obs_date)::text,
               pg_size_pretty(pg_total_relation_size('comet.ghcn_daily_wide'))
        FROM ghcn_daily_wide
        UNION ALL
        SELECT 'storm_details_10yr', count(*),
               max(make_date(begin_yearmonth / 100, begin_yearmonth % 100, GREATEST(begin_day, 1)))::text,
               pg_size_pretty(pg_total_relation_size('comet.storm_details_10yr'))
        FROM storm_details_10yr
        UNION ALL
        SELECT 'storm_fatalities_10yr', count(*),
               max(make_date(fat_yearmonth / 100, fat_yearmonth % 100, GREATEST(fat_day, 1)))::text,
               pg_size_pretty(pg_total_relation_size('comet.storm_fatalities_10yr'))
        FROM storm_fatalities_10yr
        UNION ALL
        SELECT 'storm_locations_10yr', count(*), NULL::text,
               pg_size_pretty(pg_total_relation_size('comet.storm_locations_10yr'))
        FROM storm_locations_10yr
        UNION ALL
        SELECT 'storm_details_60yr', count(*),
               max(make_date(begin_yearmonth / 100, begin_yearmonth % 100, GREATEST(begin_day, 1)))::text,
               pg_size_pretty(pg_total_relation_size('comet.storm_details_60yr'))
        FROM storm_details_60yr
        UNION ALL
        SELECT 'zillow_county_monthly', count(*), max(obs_date)::text,
               pg_size_pretty(pg_total_relation_size('comet.zillow_county_monthly'))
        FROM zillow_county_monthly
        UNION ALL
        SELECT 'county_population', count(*), max(obs_year)::text,
               pg_size_pretty(pg_total_relation_size('comet.county_population'))
        FROM county_population
        UNION ALL
        SELECT 'acs_county', count(*), max(acs_year)::text,
               pg_size_pretty(pg_total_relation_size('comet.acs_county'))
        FROM acs_county
        UNION ALL
        SELECT 'nws_zone_county', count(*), max(vintage)::text,
               pg_size_pretty(pg_total_relation_size('comet.nws_zone_county'))
        FROM nws_zone_county
        UNION ALL
        SELECT 'state_seasonal_weather_exposure', count(*), max(obs_year)::text,
               pg_size_pretty(pg_total_relation_size('comet.state_seasonal_weather_exposure'))
        FROM state_seasonal_weather_exposure
        ORDER BY table_name
    """,
    "Recent Ingestion Runs": """
        SELECT run_id, source, started_at, rows_staged, rows_inserted, rows_updated
        FROM ingestion_runs
        ORDER BY run_id DESC
        LIMIT 10
    """,
    "Sample: stations": "SELECT * FROM stations LIMIT 3",
    "Sample: ghcn_inventory": "SELECT * FROM ghcn_inventory LIMIT 3",
    "Sample: ghcn_daily_wide": "SELECT * FROM ghcn_daily_wide WHERE obs_date >= '2026-01-01' LIMIT 3",
    "Sample: storm_details_10yr": "SELECT begin_yearmonth, begin_day, begin_time, end_yearmonth, end_day, end_time, episode_id, event_id, state, state_fips, event_type FROM storm_details_10yr LIMIT 3",
    "Sample: storm_fatalities_10yr": "SELECT * FROM storm_fatalities_10yr LIMIT 3",
    "Sample: storm_locations_10yr": "SELECT * FROM storm_locations_10yr LIMIT 3",
    "Sample: storm_details_60yr": "SELECT * FROM storm_details_60yr LIMIT 3",
    "Sample: zillow_county_monthly": "SELECT * FROM zillow_county_monthly LIMIT 3",
    "Sample: county_population": "SELECT * FROM county_population LIMIT 3",
    "Sample: acs_county": "SELECT * FROM acs_county LIMIT 3",
    "Sample: nws_zone_county": "SELECT * FROM nws_zone_county LIMIT 3",
    "Sample: state_seasonal_weather_exposure": "SELECT * FROM state_seasonal_weather_exposure LIMIT 3",
}


def df_to_markdown(df: pd.DataFrame) -> str:
    """Convert a DataFrame to a GitHub-flavored Markdown table without extra dependencies."""
    cols = [str(c) for c in df.columns]
    header = "| " + " | ".join(cols) + " |"
    sep = "| " + " | ".join(["---"] * len(cols)) + " |"
    rows = [
        "| " + " | ".join("" if pd.isna(v) else str(v).replace("|", "\\|") for v in row) + " |"
        for row in df.itertuples(index=False)
    ]
    return "\n".join([header, sep] + rows)


def main() -> None:
    sections = []
    with connect(team="comet") as conn:
        for title, sql in QUERIES.items():
            cur = conn.execute(sql)
            cols = [desc[0] for desc in cur.description]
            df = pd.DataFrame(cur.fetchall(), columns=cols)
            sections.append(f"### {title}\n\n{df_to_markdown(df)}")

    out_path = Path("output_check.md")
    out_path.write_text("\n\n".join(sections) + "\n", encoding="utf-8")
    print(f"Wrote Markdown tables to {out_path}")


if __name__ == "__main__":
    main()