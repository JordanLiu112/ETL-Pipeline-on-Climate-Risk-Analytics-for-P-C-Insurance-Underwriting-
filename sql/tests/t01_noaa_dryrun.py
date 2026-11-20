"""Non-destructive integration test of NOAA refresh dry-run and rollback.

Run at project root with the correct .venv / CMU credentials:
    python ai/Tests/t07_noaa_dryrun.py

Runs the real NOAA refresh for 2025 with --dry-run, compares row counts before
and after, and checks that ingestion_runs did not gain committed records.
No user data is deleted. ChatGPT-authored; not yet executed here.
"""
from __future__ import annotations

import subprocess
import sys
from pathlib import Path
from course_db import connect

TABLES = ("storm_details_10yr", "storm_fatalities_10yr", "storm_locations_10yr",
          "storm_details_60yr", "ingestion_runs")


def snapshot():
    with connect(team="comet") as conn:
        return {
            table: conn.execute(f"SELECT count(*) FROM comet.{table}").fetchone()[0]
            for table in TABLES
        }


if not (Path.cwd() / "src/refresh_noaa.py").is_file():
    raise SystemExit("Run from project root with src/refresh_noaa.py")

before = snapshot()
command = [sys.executable, "src/refresh_noaa.py", "--team", "comet",
           "--start-year", "2025", "--end-year", "2025", "--dry-run"]
print("BEFORE:", before)
print("COMMAND:", " ".join(command))
completed = subprocess.run(command, capture_output=True, text=True, timeout=1800)
print("EXIT CODE:", completed.returncode)
print("STDOUT:\n", completed.stdout[-16000:])
print("STDERR:\n", completed.stderr[-16000:])
after = snapshot()
print("AFTER:", after)
if completed.returncode != 0:
    raise SystemExit("FAIL: refresh dry-run returned nonzero status")
if after != before:
    raise SystemExit("FAIL: table counts changed after dry-run; investigate")
print("PASS: dry-run completed and table counts were unchanged")
print("LIMITATION: unchanged counts do not prove unchanged row values; inspect "
      "checksums or individual rows to test updates more thoroughly.")
