# NOAA Storm Events Runbook

## Purpose
This is an operational guide for Team Comet's NOAA Storm Event data, explaining how to connect, load and maintain records, inspect the data, run analyses, verify outputs, and recover from errors. For the *design decisions and complete column definitions*, see the technical specification.

## Set up

From the repository's main folder, activate the Python environment and test your database connection:

```bash
source .venv/bin/activate
python -m course_db
```

If the environment hasn't been set up, follow the repository's README first. For a new database, run `sql/schema.sql` in the PostgreSQL SQL editor using the team role and search path:

```sql
SET ROLE comet_write;
SET search_path = comet, course, public;
```

`schema.sql` creates the empty tables. **Do not run `load_csv.py` first**; the refresh can populate them. It also downloads NOAA CSVs, so no manual download is needed when online.

## Refresh NOAA data

Start with a dry run (validates everything but doesn't make any saved changes to database):

```bash
python src/refresh_noaa.py --team comet --start-year 2016 --end-year 2025 --include-60yr --dry-run
```

If it passes, remove `--dry-run` to save changes:

```bash
python src/refresh_noaa.py --team comet --start-year 2016 --end-year 2025 --include-60yr
```

Run this when NOAA updates files and before rebuilding reports. Change the year range as the project moves forward; `--include-60yr` also refreshes the 60-year Details table. Add `--offline` only when the needed CSVs are already in `data/raw/` (just an alternative option).

**Successful output:** One line per year and dataset showing *staged, inserted, updated*, followed by `Refresh committed successfully.` A dry run ends with `DRY RUN: all database changes rolled back.` Repeating a refresh with unchanged files should report **0 inserted, 0 updated**. The full historical refresh is larger than a single-year run, so allow time for downloads and loading.

## Verify the refresh

Check the latest NOAA log entries:

```sql
SELECT started_at, source, rows_staged, rows_inserted, rows_updated
FROM comet.ingestion_runs
WHERE source LIKE 'NOAA Storm Events%'
ORDER BY run_id DESC
LIMIT 10;
```

Check that the 60-year table covers the expected years, and that the schema remains under the **2 GB** course limit:

```sql
SELECT MIN(year), MAX(year), COUNT(*) FROM comet.storm_details_60yr;

SELECT pg_size_pretty(SUM(pg_total_relation_size(c.oid))) AS schema_size
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'comet' AND c.relkind = 'r';
```

Run the relevant checks in `sql/tests/`; passing tests return **zero rows**. Review the SQL analyses in `sql/queries/` and rebuild any NOAA-based report after a refresh (see the main runbook for the final report command). Use explicit year filters in analyses: some 2015 records are still present in the 10-year tables.

## If something goes wrong

- **Connection error:** Check that `.venv` is active and run `python -m course_db`.
- **Missing file/download error:** Check internet access and the [NOAA CSV directory](https://www.ncei.noaa.gov/pub/data/swdi/stormevents/csvfiles/). `--offline` only works with local files.
- **CSV column mismatch or validation error:** Read the error's file/year and compare the CSV header or problematic records with `sql/schema.sql`. Don't bypass a check just to make the run pass.

A failed refresh **rolls back database changes**. Fix the cause, rerun with `--dry-run`, then run normally and check `ingestion_runs`. If incorrect data was already committed, investigate before correcting it because rerunning does not restore previous values. The refresh inserts and updates records but **does not remove records deleted by NOAA**.
