"""Refresh NOAA Storm Events details, fatalities, and locations (Team Comet).

Run from the repository root, after sql/schema.sql has created the tables:

    python src/refresh_noaa.py --team comet --start-year 2025 --end-year 2025
    python src/refresh_noaa.py --team comet --start-year 2025 --end-year 2025 --dry-run
    python src/refresh_noaa.py --team comet --start-year 2025 --end-year 2025 --offline

Online mode finds NOAA's latest yearly CSV.gz revisions and caches them in
 data/raw/Details, data/raw/Fatalities, and data/raw/Locations.
Offline mode uses the latest matching files already present in those folders.

All selected years and all three tables are loaded, checked, merged, and logged
within ONE database transaction. A failed check or database error rolls back
all database changes. A dry run rolls them back intentionally.

Assumes these tables exist in the team's schema:
    storm_details_10yr       primary/unique key: event_id
    storm_fatalities_10yr    primary/unique key: fatality_id
    storm_locations_10yr     primary/unique key: (event_id, location_index)
    ingestion_runs           source, rows_staged, rows_inserted, rows_updated

The NOAA CSV headers must match the destination table's column names (ignoring
case); this is checked before importing anything. The script upserts revised
records, but does NOT delete rows removed from later NOAA snapshots.
"""

from __future__ import annotations

import argparse
import csv
import gzip
from html.parser import HTMLParser
import os
from pathlib import Path
import re
import shutil
import tempfile
from urllib.parse import urljoin
from urllib.request import Request, urlopen

import psycopg
from psycopg import sql

from course_db import connect

NOAA_URL = "https://www.ncei.noaa.gov/pub/data/swdi/stormevents/csvfiles/"
RAW_DIR = Path(__file__).resolve().parents[1] / "data" / "raw"

# Keep these names consistent with your team's sql/schema.sql.
TABLES = {
    "details": "storm_details_10yr",
    "fatalities": "storm_fatalities_10yr",
    "locations": "storm_locations_10yr",
}
FOLDERS = {"details": "Details", "fatalities": "Fatalities", "locations": "Locations"}
KEYS = {
    "details": ("event_id",),
    "fatalities": ("fatality_id",),
    "locations": ("event_id", "location_index"),
}
FILE_RE = re.compile(
    r"^StormEvents_(details|fatalities|locations)-ftp_v1\.0_"
    r"d(\d{4})_c(\d{8})\.csv(\.gz)?$"
)


class DirectoryLinks(HTMLParser):
    """Extract filenames from NOAA's public directory listing."""

    def __init__(self) -> None:
        super().__init__()
        self.links: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if tag == "a":
            href = dict(attrs).get("href")
            if href:
                self.links.append(href)


def newest_files(names: list[str]) -> dict[tuple[str, int], str]:
    """For each (kind, year), choose the latest NOAA creation-date revision."""
    result: dict[tuple[str, int], str] = {}
    for name in names:
        # Only use direct filenames, not paths or arbitrary links.
        if "/" in name or "\\" in name:
            continue
        match = FILE_RE.fullmatch(name)
        if not match:
            continue
        kind, year, created, compressed = match.groups()
        key = (kind, int(year))
        previous = result.get(key)
        ranking = (created, bool(compressed))
        if previous is None:
            result[key] = name
        else:
            old = FILE_RE.fullmatch(previous)
            assert old is not None
            if ranking > (old.group(3), bool(old.group(4))):
                result[key] = name
    return result


def online_manifest() -> dict[tuple[str, int], str]:
    request = Request(NOAA_URL, headers={"User-Agent": "comet-noaa-refresh/1.0"})
    with urlopen(request, timeout=45) as response:
        parser = DirectoryLinks()
        parser.feed(response.read().decode("utf-8", errors="replace"))
    manifest = newest_files(parser.links)
    if not manifest:
        raise RuntimeError("No recognizable NOAA CSV files found in directory listing")
    return manifest


def local_manifest(raw_dir: Path) -> dict[tuple[str, int], str]:
    """Find existing .csv or .csv.gz files in the same folders as load_csv.py."""
    manifest: dict[tuple[str, int], str] = {}
    for kind, folder in FOLDERS.items():
        directory = raw_dir / folder
        if not directory.exists():
            continue
        found = newest_files([p.name for p in directory.iterdir() if p.is_file()])
        for (found_kind, year), name in found.items():
            if found_kind == kind:
                manifest[(kind, year)] = name
    return manifest


def download(filename: str, destination: Path) -> None:
    """Cache complete downloads only; a partial download never replaces a good file."""
    if destination.is_file():
        return
    destination.parent.mkdir(parents=True, exist_ok=True)
    temp_path: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="wb", prefix=".noaa-", suffix=".part",
            dir=destination.parent, delete=False
        ) as temp:
            temp_path = Path(temp.name)
            request = Request(
                urljoin(NOAA_URL, filename),
                headers={"User-Agent": "comet-noaa-refresh/1.0"},
            )
            with urlopen(request, timeout=120) as response:
                shutil.copyfileobj(response, temp)
        os.replace(temp_path, destination)
    finally:
        if temp_path is not None:
            temp_path.unlink(missing_ok=True)


def prepare_files(
    years: range, 
    raw_dir: Path, 
    offline: bool,
    kinds: tuple[str, ...] | None = None,
) -> dict[tuple[str, int], Path]:
    manifest = local_manifest(raw_dir) if offline else online_manifest()
    selected: dict[tuple[str, int], Path] = {}
    # Resolve/download everything BEFORE opening the database transaction.
    for year in years:
        for kind in (kinds if kinds is not None else TABLES):
            key = (kind, year)
            filename = manifest.get(key)
            if filename is None:
                raise FileNotFoundError(
                    f"No {kind} file for {year} "
                    f"({'locally' if offline else 'on NOAA'})."
                )
            path = raw_dir / FOLDERS[kind] / filename
            if not offline:
                download(filename, path)
            if not path.is_file():
                raise FileNotFoundError(path)
            selected[key] = path
    return selected


def table_columns(conn: psycopg.Connection, team: str, table: str) -> list[str]:
    rows = conn.execute(
        """SELECT column_name FROM information_schema.columns
           WHERE table_schema = %s AND table_name = %s
           ORDER BY ordinal_position""",
        (team, table),
    ).fetchall()
    if not rows:
        raise RuntimeError(f"Missing table {team}.{table}; run sql/schema.sql first")
    return [row[0] for row in rows]


def create_stages(conn: psycopg.Connection, team: str) -> None:
    for kind, table in TABLES.items():
        # CTAS preserves column names/types but not permanent-table NOT NULL
        # constraints, letting validate() report missing keys before the merge.
        conn.execute(
            sql.SQL(
                "CREATE TEMP TABLE {} ON COMMIT DROP AS "
                "SELECT * FROM {}.{} WITH NO DATA"
            ).format(
                sql.Identifier(f"stage_noaa_{kind}"),
                sql.Identifier(team), sql.Identifier(table),
            )
        )


def load_stage(
    conn: psycopg.Connection, kind: str, path: Path, columns: list[str]
) -> int:
    """Stream a CSV into a temporary staging table; no full CSV held in memory."""
    stage = sql.Identifier(f"stage_noaa_{kind}")
    conn.execute(sql.SQL("TRUNCATE {}").format(stage))
    opener = gzip.open if path.name.endswith(".gz") else open
    with opener(path, mode="rt", encoding="utf-8-sig", newline="") as file:
        reader = csv.reader(file)
        header = next(reader, None)
        if not header:
            raise ValueError(f"Missing CSV header: {path}")
        headers = [col.strip().lower() for col in header]
        csv_only = set(headers) - set(columns)
        database_only = set(columns) - set(headers)

        allowed_extra = {"event_yearmonth"} if kind == "fatalities" else set()

        if len(headers) != len(set(headers)) or csv_only or database_only - allowed_extra:
            raise ValueError(
                f"CSV/database columns differ in {path.name}. "
                f"CSV-only: {sorted(csv_only)}; "
                f"database-only: {sorted(database_only)}"
            )
        statement = sql.SQL(
            "COPY {} ({}) FROM STDIN WITH (FORMAT CSV, HEADER TRUE)"
        ).format(
            stage, sql.SQL(", ").join(map(sql.Identifier, headers))
        )

        with conn.cursor() as cur:
            with cur.copy(statement) as copy:
                with opener(path, "rb") as source:
                    while chunk := source.read(1024 * 1024):
                        copy.write(chunk)

        return scalar(
            conn,
            sql.SQL("SELECT COUNT(*) FROM {}").format(stage)
        )
    return count


def scalar(conn: psycopg.Connection, statement: sql.Composable | str, params=()) -> int:
    result = conn.execute(statement, params).fetchone()
    assert result is not None
    return int(result[0])


def check_stage(conn: psycopg.Connection, kind: str, year: int) -> list[str]:
    """Return problems found in staged records; no permanent data changes."""
    stage = sql.Identifier(f"stage_noaa_{kind}")
    keys = KEYS[kind]
    key_list = sql.SQL(", ").join(map(sql.Identifier, keys))
    null_test = sql.SQL(" OR ").join(
        sql.SQL("{} IS NULL").format(sql.Identifier(col)) for col in keys
    )
    problems: list[str] = []

    duplicates = scalar(
        conn,
        sql.SQL("SELECT count(*) FROM (SELECT {} FROM {} "
                "GROUP BY {} HAVING count(*) > 1) AS duplicates").format(
            key_list, stage, key_list
        ),
    )
    missing = scalar(
        conn, sql.SQL("SELECT count(*) FROM {} WHERE {}").format(stage, null_test)
    )
    if duplicates:
        problems.append(f"{kind}: {duplicates} duplicated keys")
    if missing:
        problems.append(f"{kind}: {missing} missing keys")

    if kind == "details":
        mismatched_years = scalar(
            conn,
            sql.SQL("SELECT count(*) FROM {} WHERE year IS NULL OR year <> %s").format(stage),
            (year,),
        )
        negative_counts = scalar(
            conn,
            sql.SQL("SELECT count(*) FROM {} WHERE ").format(stage)
            + sql.SQL(" OR ").join(
                sql.SQL("{} < 0").format(sql.Identifier(col))
                for col in ("injuries_direct", "injuries_indirect", "deaths_direct", "deaths_indirect")
            ),
        )
        if mismatched_years:
            problems.append(f"details: {mismatched_years} rows outside data year {year}")
        if negative_counts:
            problems.append(f"details: {negative_counts} rows with negative casualty counts")
    elif kind == "locations":
        invalid_coordinates = scalar(
            conn,
            sql.SQL("SELECT count(*) FROM {} WHERE "
                    "latitude NOT BETWEEN -90 AND 90 OR "
                    "longitude NOT BETWEEN -180 AND 180").format(stage),
        )
        if invalid_coordinates:
            problems.append(f"locations: {invalid_coordinates} invalid coordinates")
    return problems    


def check_references(conn: psycopg.Connection, team: str) -> list[str]:
    """Children must reference an event being loaded or already in details."""
    problems: list[str] = []
    existing = sql.SQL("{}.{}").format(
        sql.Identifier(team), sql.Identifier(TABLES["details"])
    )
    for kind in ("fatalities", "locations"):
        stage = sql.Identifier(f"stage_noaa_{kind}")
        count = scalar(
            conn,
            sql.SQL(
                "SELECT count(*) FROM {} AS c "
                "WHERE NOT EXISTS (SELECT 1 FROM stage_noaa_details AS d "
                "                  WHERE d.event_id = c.event_id) "
                "AND NOT EXISTS (SELECT 1 FROM {} AS d "
                "                WHERE d.event_id = c.event_id)"
            ).format(stage, existing),
        )
        if count:
            problems.append(f"{kind}: {count} event_ids absent from details")
    return problems


def merge_stage(
    conn: psycopg.Connection,
    team: str,
    kind: str,
    columns: list[str],
    target_table: str | None = None,
) -> tuple[int, int]:
    """Upsert changed rows only; return (inserted, updated)."""
    destination = target_table if target_table is not None else TABLES[kind]

    target = sql.SQL("{}.{}").format(
        sql.Identifier(team),
        sql.Identifier(destination)
    )
    stage = sql.Identifier(f"stage_noaa_{kind}")
    keys = KEYS[kind]
    value_cols = [col for col in columns if col not in keys]
    if not value_cols:
        raise RuntimeError(f"No non-key columns for {kind}")
    join_on = sql.SQL(" AND ").join(
        sql.SQL("t.{} = s.{}").format(sql.Identifier(col), sql.Identifier(col))
        for col in keys
    )
    inserted = scalar(
        conn,
        sql.SQL("SELECT count(*) FROM {} AS s WHERE NOT EXISTS "
                "(SELECT 1 FROM {} AS t WHERE {})").format(stage, target, join_on),
    )
    names = sql.SQL(", ").join(map(sql.Identifier, columns))
    assignments = sql.SQL(", ").join(
        sql.SQL("{} = EXCLUDED.{}").format(sql.Identifier(col), sql.Identifier(col))
        for col in value_cols
    )
    old_values = sql.SQL(", ").join(
        sql.SQL("tgt.{}").format(sql.Identifier(col)) for col in value_cols
    )
    new_values = sql.SQL(", ").join(
        sql.SQL("EXCLUDED.{}").format(sql.Identifier(col)) for col in value_cols
    )
    statement = sql.SQL(
        "INSERT INTO {} AS tgt ({}) SELECT {} FROM {} WHERE TRUE "
        "ON CONFLICT ({}) DO UPDATE SET {} "
        "WHERE ({}) IS DISTINCT FROM ({})"
    ).format(
        target, names, names, stage,
        sql.SQL(", ").join(map(sql.Identifier, keys)),
        assignments, old_values, new_values,
    )
    affected = conn.execute(statement).rowcount
    assert affected is not None and affected >= inserted
    return inserted, affected - inserted


def log_run(
    conn: psycopg.Connection, team: str, source: str,
    staged: int, inserted: int, updated: int
) -> None:
    conn.execute(
        sql.SQL("INSERT INTO {}.ingestion_runs "
                "(source, rows_staged, rows_inserted, rows_updated) "
                "VALUES (%s, %s, %s, %s)").format(sql.Identifier(team)),
        (source, staged, inserted, updated),
    )


def refresh_noaa(
    conn: psycopg.Connection,
    team: str,
    years: range,
    files: dict[tuple[str, int], Path],
) -> list[tuple[int, str, int, int, int]]:
    """Refresh in the CALLER'S transaction; do not commit from this function."""
    columns = {kind: table_columns(conn, team, table) for kind, table in TABLES.items()}
    create_stages(conn, team)
    results: list[tuple[int, str, int, int, int]] = []
    for year in years:
        staged_counts: dict[str, int] = {}
        problems: list[str] = []
        # Stage all 3 sources before merging any of them.
        for kind in TABLES:
            count = load_stage(conn, kind, files[(kind, year)], columns[kind])
            staged_counts[kind] = count
            if kind == "details" and count == 0:
                problems.append(f"details: empty file for {year}")
            problems.extend(check_stage(conn, kind, year))
        problems.extend(check_references(conn, team))

        if not problems and "event_yearmonth" in columns["fatalities"]:
            # Get event_yearmonth from the corresponding storm Details record.
            conn.execute("""
                UPDATE stage_noaa_fatalities AS f
                SET event_yearmonth = d.begin_yearmonth
                FROM stage_noaa_details AS d
                WHERE f.event_id = d.event_id
                  AND f.event_yearmonth IS NULL
            """)

            # Also handle events already stored in the permanent Details table.
            conn.execute(
                sql.SQL("""
                    UPDATE stage_noaa_fatalities AS f
                    SET event_yearmonth = d.begin_yearmonth
                    FROM {}.{} AS d
                    WHERE f.event_id = d.event_id
                    AND f.event_yearmonth IS NULL
                """).format(sql.Identifier(team), sql.Identifier(TABLES["details"]))
            )

            missing = scalar(
                conn,
                "SELECT COUNT(*) FROM stage_noaa_fatalities "
                "WHERE event_yearmonth IS NULL"
            )
            if missing:
                problems.append(
                    f"fatalities: {missing} records missing event_yearmonth"
                )

        if problems:
            raise ValueError(f"Validation failed for {year}:\n  " + "\n  ".join(problems))

        # Parent events before child fatality/location records.
        for kind in TABLES:
            inserted, updated = merge_stage(conn, team, kind, columns[kind])
            count = staged_counts[kind]
            source = f"NOAA Storm Events {kind}, {year}: {files[(kind, year)].name}"
            log_run(conn, team, source, count, inserted, updated)
    return results


def refresh_details_60yr(conn, team, years, files):
    """Refresh the 60-year NOAA Details table."""

    short_columns = table_columns(
        conn, team, "storm_details_10yr"
    )
    long_columns = table_columns(
        conn, team, "storm_details_60yr"
    )

    if set(short_columns) != set(long_columns):
        raise ValueError(
            "10-year and 60-year Details columns differ"
        )

    results = []

    for year in years:
        path = files[("details", year)]

        count = load_stage(
            conn, "details", path, short_columns
        )

        problems = check_stage(conn, "details", year)

        if count == 0:
            problems.append(f"No Details rows for {year}")

        if problems:
            raise ValueError(
                f"Validation failed for {year}: "
                + "; ".join(problems)
            )

        inserted, updated = merge_stage(
            conn,
            team,
            "details",
            short_columns,
            target_table="storm_details_60yr",
        )

        source = (
            f"NOAA Storm Events details_60yr, "
            f"{year}: {path.name}"
        )

        log_run(
            conn, team, source, count, inserted, updated
        )

        results.append(
            (year, "details_60yr", count, inserted, updated)
        )

    return results


def main() -> None:
    parser = argparse.ArgumentParser(description="Safely refresh NOAA Storm Events files")
    parser.add_argument("--team", default="comet", help="Postgres team schema (default: comet)")
    parser.add_argument("--start-year", type=int, required=True, help="First data year (inclusive)")
    parser.add_argument("--end-year", type=int, required=True, help="Last data year (inclusive)")
    parser.add_argument("--include-60yr", action="store_true", help="Also refresh 60 years of NOAA Details",)
    parser.add_argument("--offline", action="store_true", help="Use existing data/raw CSV files")
    parser.add_argument("--dry-run", action="store_true", help="Validate/merge, then roll back")
    args = parser.parse_args()
    if not re.fullmatch(r"[a-z][a-z0-9_]*", args.team):
        parser.error("--team must be a lowercase PostgreSQL schema name")
    if not 1950 <= args.start_year <= args.end_year <= 2100:
        parser.error("expected 1950 <= --start-year <= --end-year <= 2100")

    years = range(args.start_year, args.end_year + 1)
    files = prepare_files(years, RAW_DIR, args.offline)
    if args.include_60yr:
        sixty_years = range(
            args.end_year - 59,
            args.end_year + 1,
        )

        if sixty_years.start < 1950:
            parser.error("60-year window begins before NOAA records")

        sixty_files = prepare_files(
            sixty_years,
            RAW_DIR,
            args.offline,
            kinds=("details",),
        )
    with connect(team=args.team) as conn:
        with conn.transaction():
            results = refresh_noaa(conn, args.team, years, files)
            if args.include_60yr:
                results.extend(
                    refresh_details_60yr(
                        conn,
                        args.team,
                        sixty_years,
                        sixty_files,
                    )
                )
            if args.dry_run:
                raise psycopg.Rollback()

    for year, kind, staged, inserted, updated in results:
        print(f"{year} {kind}: {staged:,} staged, {inserted:,} inserted, {updated:,} updated")
    print("DRY RUN: all database changes rolled back." if args.dry_run else "Refresh committed successfully.")


if __name__ == "__main__":
    main()
