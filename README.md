# Climate Risk Analytics · Comet

> **Starter repository for the 36-614 project.** Every requirement is in the
> [project brief](https://stat.cmu.edu/~sgallagh/courses/mads-fall-2026/computing-36614/final-project-framework.html); these files only show where each piece goes, with short
> examples from the shared course weather data. Replace the examples, and delete these
> notes before you tag `handoff`.

## What this system is for

*Two or three sentences: who the client is, what decision the system supports, and what
it does not cover.*

The Comet Climate Risk system is a PostgreSQL database built for a property and casualty insurance comapny's underwiting and exposure team. It combines weather and storm data to help analysts identify geographic and seasonal patterns in severe weather risk, examine changes in property damage, and distinguish between the frequency and severity of storm events. The system supports regional risk assessment and decisions but does not predict losses for individual properties or calculated insurance premiums.

## Start here

*The first commands a receiving team should run, in order, with what each one should
print. Example:*

1. `python3.13 -m venv .venv` and `.venv/bin/python -m pip install -r requirements.txt`,
   then select the `.venv` interpreter in VS Code. The install should end with
   "Successfully installed …".
2. `export PGUSER="andrewid@andrew.cmu.edu"` and `python -m course_db`. It should
   print "Connected to mads_f26 as …".
3. `python src/refresh.py --team dasher --start 2025-09-01 --end 2025-10-01 --dry-run`.
   It should report how many rows it would insert and update, then undo everything.
4. `python src/report.py --team dasher --state PA --start 2025-09-01 --end 2025-10-01`.
   It should print a table of stations.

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
  The schema contains NOAA storm event tables, GHCN weather tables, county population estimates, Zillow home values, and an ingestion log. For a fresh database, `sql/schema.sql` creates the base tables and GHCN transformations are currently maintained sepparately.
4. Refresh the data.
  The system currently uses separate refresh scripts for its data sources. Use the following commands to show available workflow:
    NOAA Storm Events (2025)
      `python src/refresh_NOAA.py --team comet --start-year 2025 --end-year 2025 --dry-run`
    GHCN station metadata and inventory
      `python src/refresh_stations_and_inventory.py --team comet --dry-run`
    GHCN-Daily observations (2026)
      `python src/refresh_ghcn_daily.py --team comet --dry-run`
    Census county population (2021–2025)
      `python src/refresh_census.py --team comet --start-year 2021 --end-year 2025 --dry-run`
    Zillow county home values
      `python src/refresh_zillow.py --team comet --start 2025-01-01 --end 2026-01-01 --dry-run`
  Each refresh stages and validates its selected data before merging records into the database. A dry-run rolls back database changes. The GHCN station/inventory, Census, and Zillow commands require source files in their respective data/raw/ directories and the GHCN-Daily refresh also requires the wide-format table to exist.
  Refer to docs/runbook.md for the complete refresh order, required input files, validation checks, and recovery instructions once those are finalized.
  5. Geenerate the client reports.
    Run the reporting script to generate results for the Climate Risk business questions.
      `python src/report.py --team comet`
    The script should return results from the client queries, including changes in flood property damage, seasonal severe weather exposure, billion-dollar storm trends, and storm-related fatalities. 
    To generate the final HTML report with visualizations, run the following command:
      `quarto render reports/report.qmd`
    This produces the  `reports/report.html` which summarizes the findings and visualizations for the insurance client's underwriting and exposure team.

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
