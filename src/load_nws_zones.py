"""Load the NWS zone-county correlation files into nws_zone_county.

NOAA Storm Events records many events by NWS forecast zone (cz_type = 'Z') rather than by
county: heat, cold, rip currents, winter storms, wildfires, tropical storms, storm surge.
This table maps each zone to the counties it covers, so those events can be joined to
county population.

Zones are renumbered from time to time (Oregon, Washington, and California all changed
after 2021), so one file is not enough: the table keeps every version (vintage) still
online, and queries match each event to the version in force on its date.

Source: NWS GIS, "Zone-County Correlation File", https://www.weather.gov/gis/ZoneCounty
Each file name gives its effective date: bp16ap26.dbx is 16 April 2026. When NWS posts a
new one, add it to FILES and rerun. Files older than March 2022 are no longer online, so
events before then use the March 2022 version.

    python src/load_nws_zones.py

Each run replaces the whole table in one transaction.
"""

from __future__ import annotations

import csv
from collections import Counter, defaultdict
from datetime import date
from pathlib import Path

import requests

from course_db import connect

TEAM = "comet"
FILES = ["bp22mr22", "bp13se22", "bp08mr23", "bp19se23", "bp05mr24", "bp18mr25", "bp16ap26"]
URL = "https://www.weather.gov/source/gis/Shapefiles/County/{name}.dbx"
RAW_DIR = Path("data/raw/NWS")
MONTHS = {"ja": 1, "fe": 2, "mr": 3, "ap": 4, "my": 5, "jn": 6,
          "jl": 7, "au": 8, "se": 9, "oc": 10, "no": 11, "de": 12}


def vintage(name: str) -> date:
    """bp16ap26 -> 2026-04-16"""
    return date(2000 + int(name[6:8]), MONTHS[name[4:6]], int(name[2:4]))


def read(name: str) -> list[tuple]:
    path = RAW_DIR / f"{name}.dbx"
    if not path.exists():
        RAW_DIR.mkdir(parents=True, exist_ok=True)
        print(f"Downloading {path.name}...")
        res = requests.get(URL.format(name=name), timeout=120)
        res.raise_for_status()
        path.write_bytes(res.content)

    # Columns: STATE|ZONE|CWA|NAME|STATE_ZONE|COUNTY|FIPS|TIME_ZONE|FE_AREA|LAT|LON
    with open(path, encoding="latin-1", newline="") as f:
        recs = [r for r in csv.reader(f, delimiter="|")
                if len(r) >= 7 and r[1].strip().isdigit() and r[6].strip().isdigit()]

    # A zone belongs to the state in its STATE column, but a few cover counties across
    # the border (some Wyoming zones include counties in Idaho and Montana). Storm Events
    # identifies a zone by the zone's own state, so take each state's FIPS code from the
    # counties most of its zones cover.
    votes: dict[str, Counter] = defaultdict(Counter)
    for r in recs:
        votes[r[0].strip()][r[6].strip().zfill(5)[:2]] += 1
    state_fips = {abbr: c.most_common(1)[0][0] for abbr, c in votes.items()}

    v = vintage(name)
    rows = {}  # keyed on the primary key, so a repeated pair is loaded once
    for r in recs:
        abbr, fips, zone = r[0].strip(), r[6].strip().zfill(5), int(r[1])
        rows.setdefault((state_fips[abbr], zone, fips),
                        (v, abbr, state_fips[abbr], zone, r[3].strip(),
                         r[2].strip() or None, fips, r[5].strip()))
    print(f"{name}: {len(rows):,} zone-county pairs, effective {v}")
    return [row for _, row in sorted(rows.items())]


def main() -> None:
    rows = [row for name in FILES for row in read(name)]
    with connect(team=TEAM) as conn:
        with conn.cursor() as cur:
            cur.execute("TRUNCATE TABLE nws_zone_county")
            with cur.copy("COPY nws_zone_county (vintage, state_abbr, state_fips, zone, "
                          "zone_name, cwa, fips, county_name) FROM STDIN") as copy:
                for row in rows:
                    copy.write_row(row)
            (n,) = cur.execute("SELECT count(*) FROM nws_zone_county").fetchone()
            print(f"Loaded {n:,} rows into nws_zone_county ({len(FILES)} versions)")


if __name__ == "__main__":
    main()
