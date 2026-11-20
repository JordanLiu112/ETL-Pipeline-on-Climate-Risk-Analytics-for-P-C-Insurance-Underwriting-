# Climate Risk Analytics · Comet

## What this system is for

The Comet Climate Risk system is a PostgreSQL database built for a property and casualty insurance company's underwriting and exposure team. It combines weather and storm data to help analysts identify geographic and seasonal patterns in severe weather risk, examine changes in property damage, and distinguish between the frequency and severity of storm events. The system supports regional risk assessment and decisions but does not predict losses for individual properties or calculated insurance premiums.

## Start here

Run the following commands from the respository's root directory:
1. Set up the python environment by creating a virtual environment, activating it, and installing required packages.
  `python3.13 -m venv .venv`
  `source .venv/bin/activate`
  `python -m pip install -r requirements.txt`
2. Connect to the course database (replace placeholder with your CMU Andrew ID).
  `export PGUSER="andrewid@andrew.cmu.edu"`
  `python -m course_db`
  If printed `Connected to mads_f26` along with your account information, it was successful. 
3. Check the database tables.
   In the PostgreSQL SQL editor in VS Code, run:
   `SELECT tablename`
    `FROM pg_tables`
    `WHERE schemaname = 'comet'`
    `ORDER BY tablename;`
  The schema contains NOAA storm event tables, GHCN weather tables, county population estimates tables, Zillow home values tables, US Census Bureau ACS summary tables, NWS zone-county tables, an ingestion log, and more. For a fresh database, `sql/schema.sql` creates all permanent tables.
4. Refresh the data.
  Given the large size of some data, the system uses separate refresh scripts for its data sources. Use the following commands to show available workflow:
    NOAA Storm Events (2025)
      `python src/refresh_NOAA.py --team comet --start-year 2025 --end-year 2025 --dry-run`
    GHCN station metadata and inventory
      `python src/refresh_stations_and_inventory.py --team comet --dry-run`
    GHCN-Daily observations (2026)
      `python src/refresh_ghcn_daily.py --team comet --dry-run`
    US Census county population estimates (2021–2026)
      `python src/refresh_census.py --team comet --dry-run`
    Zillow county home values
      `python src/refresh_zillow.py --dry-run`
    US Census Bureau ACS 5-year Summary (2021-2024)
      `python src/refresh_acs.py --team comet --dry-run`
    NWS Zone-County Correlation Files
      `python src/refresh_nws.py --team comet --dry-run`
  Each refresh stages and validates its data before merging new data into the database. A dry-run rolls back any changes. Each refresh script is designed to download the data from a URL by default. One can choose to skip the automatic download and visit the source website, download the source file manually, and move it to the correct data/raw/ directory. For raw initial loads, the load scripts for the GHCN-Daily, stations, inventory, Census, and Zillow data require source files to be downloaded manually in their respective data/raw/ directories. Also, the GHCN-Daily table needs to be converted into a wide-format table via sql/queries/q02-extreme-weather-variance/01_transform_ghcn_wide.sql before running its refresh. 
  Refer to docs/runbook.md for a comprehensive overview of the refresh scripts, including expected results, tests, and recovery instructions.
  5. Geenerate the client reports.
    Run the report scripts to generate results for the core business questions. E.g.
      `python src/report_q01.py --team comet --limit 10`
      `python src/report_q02.py --team comet`
      `python src/report_q03.py --team comet`
      `python src/report_q04.py --team comet`
    The report scripts should return relevant results from the client queries, including changes in flood property damage, seasonal severe weather exposure, billion-dollar storm trends, and storm-related fatalities. 
    The final HTML report with visualizations is not part of the handoff pack. That said, visualizations for the first two client queries have been prepared in the `reports` folder.

## What's in the handoff pack

| Piece | Where |
|---|---|
| **README:** where to start | This file |
| **Technical specification:** overview and scope, process-flow and ER diagrams, sources, every table, program, and query, design decisions, known issues | `docs/technical-spec.md` |
| **Runbook:** connect, refresh, check, recover, and use and maintain the reports | `docs/runbook.md` |
| **The code:** schema, refresh, client queries and their tests, Python command, report, Python packages | `sql/schema.sql`, `src/refresh.py`, `sql/queries/`, `sql/tests/`, `src/report.py`, `reports/report.qmd`, `requirements.txt` |
| **AI log** documentation of AI-assisted work, modifications, and verification tests | `ai/AI-LOG.md` |
| **Knowledge transfer plan:** topics, required or not, priority, complexity, prerequisites, estimated times | `docs/kt-log.md` |

The refresh scripts in `src/` handle the different weather and enrichment datasets, including NOAA Storm Events, GHCN-Daily, Census population, and Zillow home values. The client queries in `sql/queries/` support the insurance risk analyses, while `reports/report.qmd` combines their findings into a final HTML report.

`docs/kt-log.md` should contain the knowledge transfer plan by the November 20 `handoff` tag. It will be updated during the November 23 knowledge transfer session with the topics covered, questions asked, and any follow-up items.

The `course_db` package, installed through requirements.txt, connects to the course PostgreSQL server using CMU authentication. The `receiver/` directory is reserved for the receiving team's work after the handoff.

## Rules for this repository

- **No credentials, ever:** no passwords, tokens, or connection strings with secrets,
  including in old commits. `course_db` signs in with your CMU account, so you never
  need one.
- Raw downloads go in `data/raw/`, which Git ignores. The refresh step must be able to
  fetch them again.
- **Work as your team.** Before you create anything, switch to the Comet team role and schema. Tables
  created without it belong to you personally and won't transfer at the handoff.

  ```sql
  SET ROLE comet_write;
  SET search_path = comet, course, public;
  ```

  In Python, `course_db.connect(team="comet")` does both.
- **Name everything in lowercase snake_case** Tables and columns should follow consistent naming conventions, such as `storm_details_10yr`, `county_population`, and `begin_yearmonth`. PostgreSQL converts unquoted identifiers to lowercase, so avoiding spaces and mixed-case names makes queries easier to maintain. Define column names explicitly in `sql/schema.sql` rather than relying on the original source file headers.
